# frozen_string_literal: true

require "rails_helper"

RSpec.describe OrderImports::BulkCanceler do
  subject(:canceler) { described_class.new(order_import, admin) }

  let(:facility) { create(:setup_facility) }
  let(:product) { create(:setup_item, facility:) }
  let(:admin) { create(:user, :administrator) }
  let(:order_import) { create(:order_import, facility:) }
  let(:orders) { create_list(:complete_order, 2, product:) }
  let(:order_details) { orders.map { |order| order.order_details.first } }
  let!(:other_order_detail) { create(:complete_order, product:).order_details.first }

  before do
    order_details.each { |order_detail| order_detail.update!(order_import:) }
  end

  describe "#cancel_all" do
    context "when every transaction can be canceled" do
      it "cancels all transactions from the import" do
        expect(canceler.cancel_all).to be(true)
        expect(canceler.canceled_count).to eq(2)

        order_details.each do |order_detail|
          order_detail.reload
          expect(order_detail).to be_canceled
          expect(order_detail.order_status).to eq(OrderStatus.canceled)
          expect(order_detail.canceled_by_user).to eq(admin)
          expect(order_detail.canceled_at).to be_present
          expect(order_detail.canceled_reason).to eq("Canceled as part of bulk import ##{order_import.id} cancellation")
        end
      end

      it "does not touch transactions from other orders" do
        canceler.cancel_all

        expect(other_order_detail.reload).to be_complete
      end

      it "records the cancellation on the import" do
        canceler.cancel_all

        expect(order_import.reload.canceled_at).to be_within(1.minute).of(Time.current)
        expect(order_import.canceled_by).to eq(admin)
      end

      it "logs the bulk cancel" do
        expect { canceler.cancel_all }.to change { LogEvent.where(loggable: order_import, event_type: "bulk_canceled").count }.by(1)
        expect(LogEvent.last.user).to eq(admin)
      end

      it "does not notify purchasers" do
        product.update!(email_purchasers_on_order_status_changes: true)

        expect { canceler.cancel_all }.not_to have_enqueued_mail
      end
    end

    context "when a transaction is already canceled" do
      before { order_details.first.update!(state: "canceled", order_status: OrderStatus.canceled) }

      it "skips it" do
        expect(canceler.cancel_all).to be(true)
        expect(canceler.canceled_count).to eq(1)
        expect(order_details.first.reload.canceled_reason).to be_nil
        expect(order_details.last.reload).to be_canceled
      end
    end

    context "when every transaction is already canceled" do
      before { order_details.each { |order_detail| order_detail.update_columns(state: "canceled", order_status_id: OrderStatus.canceled.id) } }

      it "does nothing" do
        expect(canceler.cancel_all).to be(false)
        expect(canceler.errors).to contain_exactly("Every transaction from this bulk import is already canceled.")
        expect(order_import.reload).not_to be_canceled
        expect(LogEvent.where(loggable: order_import, event_type: "bulk_canceled")).to be_empty
      end
    end

    context "when a transaction is reconciled" do
      before { order_details.first.update_columns(state: "reconciled") }

      it "does not cancel anything" do
        expect(canceler.cancel_all).to be(false)
        expect(canceler.errors).to contain_exactly("1 transaction from this bulk import is reconciled. Unreconcile it before canceling the import.")
        expect(order_details.last.reload).to be_complete
        expect(order_import.reload).not_to be_canceled
      end
    end

    context "when a transaction is in a journal" do
      let(:journal) { create(:journal, facility:, updated_by: 1, reference: "xyz") }
      let(:order_detail) { order_details.first }

      before do
        create(:journal_row, journal:, order_detail:)
        order_detail.update!(journal:)
      end

      it "does not cancel anything" do
        expect(canceler.cancel_all).to be(false)
        expect(canceler.errors).to contain_exactly("1 transaction from this bulk import is in a journal. Remove it from the journal before canceling the import.")
        expect(order_detail.reload).to be_complete
        expect(order_detail.journal).to eq(journal)
        expect(order_details.last.reload).to be_complete
        expect(order_import.reload).not_to be_canceled
      end
    end

    context "when a transaction fails to cancel" do
      before do
        failing_id = order_details.last.id
        allow_any_instance_of(OrderDetail).to receive(:update_order_status!).and_wrap_original do |original, *args, **kwargs|
          raise ActiveRecord::RecordNotSaved, "Failed to save" if original.receiver.id == failing_id

          original.call(*args, **kwargs)
        end
      end

      it "rolls back every transaction" do
        expect(canceler.cancel_all).to be(false)
        expect(canceler.canceled_count).to eq(0)
        expect(canceler.errors.first).to start_with("The bulk import could not be canceled. No transactions were changed. #{order_details.last}:")
        expect(order_details.map { |order_detail| order_detail.reload.state }).to all(eq("complete"))
        expect(order_import.reload).not_to be_canceled
      end
    end

    context "when the import was already canceled" do
      before { order_import.update!(canceled_at: 1.day.ago, canceled_by: admin) }

      it "does nothing" do
        expect(canceler.cancel_all).to be(false)
        expect(canceler.errors).to contain_exactly("This bulk import has already been canceled.")
        expect(order_details.first.reload).to be_complete
      end
    end

    context "when the import has no tracked transactions" do
      before { order_details.each { |order_detail| order_detail.update!(order_import: nil) } }

      it "does nothing" do
        expect(canceler.cancel_all).to be(false)
        expect(canceler.errors).to contain_exactly("This bulk import has no transactions to cancel.")
      end
    end
  end
end
