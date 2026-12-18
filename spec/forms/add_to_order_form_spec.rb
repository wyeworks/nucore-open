# frozen_string_literal: true

require "rails_helper"

RSpec.describe AddToOrderForm do
  let(:order) { create(:complete_order, product:, ordered_at: 1.week.ago) }
  let(:product) { create(:setup_item, :with_facility_account) }
  subject(:form) { described_class.new(order) }

  describe "default values" do
    describe "when the order has had nothing added to it" do
      it "has order_status_id of New" do
        expect(form.order_status_id).to eq(OrderStatus.new_status.id)
      end

      it "has has the original order's account" do
        expect(form.account_id).to eq(order.account_id)
      end

      it "has other default attributes" do
        expect(form).to have_attributes(
          quantity: 1,
          fulfilled_at: be_blank,
          note: be_blank,
          reference_id: be_blank,
          product_id: be_blank,
        )
      end
    end

    describe "when there were multiple items in the original cart" do
      let(:second_order_detail) do
        create(:order_detail, :purchased, order:, ordered_at: order.order_details.first.ordered_at, product:)
      end
      before do
        order.reload
        second_order_detail.backdate_to_complete!(10.minutes.ago)
      end

      it "has no previously ordered" do
        expect(form.previously_added_order_detail).to be_blank
      end

      it "has an order status of New" do
        expect(form.order_status_id).to eq(OrderStatus.new_status.id)
      end

      it "does not have a fulfilled_at" do
        expect(form.fulfilled_at).to be_blank
      end
    end

    describe "when the order has something else added to it already" do
      let(:other_account) { create(:nufs_account, :with_account_owner, owner: order.user, description: "Other Account") }
      let(:other_product) { create(:setup_item, facility: product.facility) }
      let!(:second_order_detail) do
        create(:order_detail, :purchased, order:, account: other_account, product:, note: "somenote", ordered_at: 1.day.ago, created_at: 5.minutes.from_now)
      end
      # Oracle can have out of sequence IDs due to its caching of allocated values in the sequence.
      let!(:out_of_order_order_detail) do
        create(:order_detail, :purchased, order:, product:, created_at: 1.minute.from_now)
      end

      before { order.reload }

      it "has the right ordering - i.e. the test is set up correctly" do
        expect(order.order_details.order(:created_at)).to match([anything, out_of_order_order_detail, second_order_detail])
        expect(order.order_details.order(:id)).to match([anything, second_order_detail, out_of_order_order_detail])
      end

      it "gets the right order detail" do
        expect(form.previously_added_order_detail).to eq(second_order_detail)
      end

      describe "and it is still New" do
        it "has a status of new" do
          expect(form.order_status_id).to eq(OrderStatus.new_status.id)
        end

        it "has the second order's fulfilled_at to the matching date" do
          expect(form.fulfilled_at).to be_blank
        end

        it "still has the original order's account" do
          expect(form.account_id).to eq(order.account_id)
        end

        it "has other default attributes" do
          expect(form).to have_attributes(
            quantity: 1,
            note: be_blank,
            reference_id: be_blank,
            product_id: be_blank,
          )
        end
      end

      describe "and it is Complete" do
        before { second_order_detail.backdate_to_complete!(1.day.ago) }
        it "has a status of complete" do
          expect(form.order_status_id).to eq(OrderStatus.complete.id)
        end

        it "pre-populates fulfilled_at as an ISO date string" do
          expect(form.fulfilled_at).to eq(second_order_detail.fulfilled_at.to_date.iso8601)
        end
      end
    end
  end

  describe "adding a product from another facility" do
    let(:facility2) { create(:setup_facility) }
    let(:cross_core_product) { create(:setup_item, facility: facility2, user_notes_field_mode:) }
    let(:user_notes_field_mode) { "optional" }
    let(:note) { nil }
    let(:account) { create(:nufs_account, :with_account_owner, owner: order.user) }
    let(:cross_core_order) { order.reload.cross_core_project.orders.find_by(facility: facility2) }

    before do
      create(:account_price_group_member, account:, price_group: facility2.price_groups.last)

      form.assign_attributes(
        facility_id: facility2.id,
        product_id: cross_core_product.id,
        account_id: account.id,
        created_by: create(:user, :administrator),
        note:,
      )
    end

    it "purchases the cross-core order" do
      expect(form.save).to be(true)
      expect(cross_core_order).to be_purchased
      expect(facility2.orders).to include(cross_core_order)
    end

    context "when the product requires a note" do
      let(:user_notes_field_mode) { "required" }

      it "reports the error and does not add anything" do
        expect { expect(form.save).to be(false) }
          .not_to(change { [Order.count, OrderDetail.count, Project.count] })

        expect(form.error_message).to eq("Some products require a note")
        expect(order.cross_core_project).to be_nil
        expect(order.reload.cross_core_project).to be_nil
      end

      context "and a note is given" do
        let(:note) { "A note" }

        it "purchases the cross-core order" do
          expect(form.save).to be(true)
          expect(cross_core_order).to be_purchased
        end
      end
    end

    context "when the order cannot be validated" do
      before { allow_any_instance_of(Order).to receive(:cart_valid?).and_return(false) }

      it "reports a generic error" do
        expect(form.save).to be(false)
        expect(form.error_message).to eq("An error was encountered while adding the product #{cross_core_product.name}.")
        expect(order.reload.cross_core_project).to be_nil
      end
    end
  end
end
