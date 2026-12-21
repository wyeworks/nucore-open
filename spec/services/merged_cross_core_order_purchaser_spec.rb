# frozen_string_literal: true

require "rails_helper"

RSpec.describe MergedCrossCoreOrderPurchaser do
  subject(:purchaser) { described_class.new(order) }

  let(:product) { create(:setup_item, user_notes_field_mode:) }
  let(:user_notes_field_mode) { "optional" }
  let(:cross_core_project) { create(:project) }
  let(:order) { create(:setup_order, product:, cross_core_project:) }

  it "purchases a cross-core order" do
    expect { purchaser.purchase! }.to change { order.reload.state }.from("new").to("purchased")
  end

  context "when the order has more than one line" do
    before { order.add(create(:setup_item, facility: product.facility)) }

    it "purchases the order" do
      expect { purchaser.purchase! }.to change { order.reload.state }.from("new").to("purchased")
    end
  end

  context "when the order is already purchased" do
    let(:order) { create(:purchased_order, product:, cross_core_project:) }

    before { order.add(create(:setup_item, facility: product.facility)) }

    it "does nothing" do
      expect(OrderPurchaser).not_to receive(:new)

      purchaser.purchase!
    end
  end

  context "when the order is not cross-core" do
    let(:cross_core_project) { nil }

    it "does nothing" do
      expect { purchaser.purchase! }.not_to(change { order.reload.state })
    end
  end

  context "when the product requires a note and there is none" do
    let(:user_notes_field_mode) { "required" }

    it "raises with the validation error" do
      expect { purchaser.purchase! }.to raise_error(NUCore::PurchaseException, "Some products require a note")
    end
  end

  context "when an order detail cannot be purchased" do
    before { product.price_policies.destroy_all }

    it "raises with the reason" do
      expect { purchaser.purchase! }
        .to raise_error(NUCore::PurchaseException, "No assigned price groups allow purchase of this product")
    end
  end

  context "when the user can no longer use the payment source" do
    before { AccountUser.where(account: order.account, user: order.user).update_all(deleted_at: Time.current) }

    it "raises with a payment source error" do
      expect { purchaser.purchase! }
        .to raise_error(NUCore::PurchaseException, "The payment source cannot be used for this order.")
    end
  end
end
