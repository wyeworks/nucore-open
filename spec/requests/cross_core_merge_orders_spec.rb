# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Cross-core orders that need more information before being purchased" do
  let(:admin) { create(:user, :administrator) }
  let(:facility) { create(:setup_facility) }
  let(:facility2) { create(:setup_facility) }
  let(:original_order) { create(:purchased_order, product: create(:setup_item, facility:)) }
  let(:account) { create(:nufs_account, :with_account_owner, owner: original_order.user) }
  let(:user_notes_field_mode) { "optional" }
  let(:project_orders) { original_order.reload.cross_core_project.orders.where(facility: facility2) }
  let(:cross_core_order) { project_orders.find_by(merge_with_order_id: nil) }
  let(:merge_order) { project_orders.where.not(merge_with_order_id: nil).first }
  let(:order_detail) { merge_order.order_details.first }

  before do
    create(:account_price_group_member, account:, price_group: facility2.price_groups.last)
    login_as admin
  end

  def add_to_order(product)
    patch facility_order_path(facility, original_order), params: {
      add_to_order_form: {
        facility_id: facility2.id,
        product_id: product.id,
        account_id: account.id,
        order_status_id: OrderStatus.new_status.id,
        quantity: 1,
      },
    }
  end

  shared_examples "purchases the cross-core order" do
    it "purchases the cross-core order" do
      expect(cross_core_order).not_to be_purchased

      complete_order_detail

      expect(order_detail.reload.order).to eq(cross_core_order)
      expect(cross_core_order.reload).to be_purchased
      expect(facility2.orders).to include(cross_core_order)
      expect(Order).not_to exist(merge_order.id)
    end
  end

  shared_examples "rolls back when the purchase fails" do
    context "when the product requires a note and there is none" do
      let(:user_notes_field_mode) { "required" }

      it "shows the error and leaves the order detail on the merge order" do
        complete_order_detail
        follow_redirect! if response.redirect?

        expect(response.body).to include("Unable to place order. Some products require a note")
        expect(response.body).not_to include("successfully")
        expect(order_detail.reload.order).to eq(merge_order)
        expect(order_detail).to be_missing_form
        expect(cross_core_order.reload).to be_new
      end
    end
  end

  describe "a service with an order form" do
    let(:service) { create(:setup_service, :with_order_form, facility: facility2, user_notes_field_mode:) }

    before do
      create(:service_price_policy, product: service, price_group: facility2.price_groups.last)
      add_to_order(service)
      follow_redirect!
    end

    describe "uploading the order form" do
      def complete_order_detail
        file = Rack::Test::UploadedFile.new(Rails.root.join("spec", "files", "template1.txt"))
        post order_order_detail_upload_order_file_path(merge_order, order_detail, original_order_id: original_order.id),
             params: { stored_file: { file: } }
      end

      include_examples "purchases the cross-core order"
      include_examples "rolls back when the purchase fails"
    end

    describe "skipping the missing form" do
      def complete_order_detail
        put add_missing_form_order_order_detail_path(merge_order, order_detail),
            headers: { "HTTP_REFERER" => facility_order_path(facility, original_order) }
      end

      include_examples "purchases the cross-core order"
      include_examples "rolls back when the purchase fails"
    end
  end

  describe "a bundle of an item and a service with an order form" do
    let(:service) { create(:setup_service, :with_order_form, facility: facility2) }
    let(:bundle) { create(:bundle, facility: facility2, bundle_products: [create(:setup_item, facility: facility2), service]) }

    before do
      create(:service_price_policy, product: service, price_group: facility2.price_groups.last)
      add_to_order(bundle)
      follow_redirect!
    end

    def complete_order_detail
      file = Rack::Test::UploadedFile.new(Rails.root.join("spec", "files", "template1.txt"))
      post order_order_detail_upload_order_file_path(merge_order, order_detail, original_order_id: original_order.id),
           params: { stored_file: { file: } }
    end

    include_examples "purchases the cross-core order"

    it "keeps both lines on the purchased order" do
      complete_order_detail

      expect(cross_core_order.reload.order_details.count).to eq(2)
    end
  end

  describe "a service with an online order form" do
    let(:service) { create(:setup_service, :with_survey, facility: facility2, user_notes_field_mode:) }

    before do
      create(:service_price_policy, product: service, price_group: facility2.price_groups.last)
      add_to_order(service)
      follow_redirect!
    end

    def complete_order_detail
      get complete_survey_path(
        facility_id: facility2.url_name,
        service_id: service.url_name,
        external_service_id: service.active_survey.id,
        receiver_id: order_detail.id,
        survey_url: "http://survey.local/show",
        referer: facility_order_path(facility, original_order),
      )
    end

    include_examples "purchases the cross-core order"
    include_examples "rolls back when the purchase fails"

    it "can be completed again after the purchase" do
      complete_order_detail

      expect { complete_order_detail }.not_to(change { cross_core_order.reload.attributes })
      expect(flash[:error]).to be_blank
    end
  end

  describe "an item that requires a note" do
    let(:item) { create(:setup_item, facility: facility2, user_notes_field_mode: "required") }

    it "shows the error on the original order" do
      add_to_order(item)

      expect(response).to have_http_status(:ok)
      expect(response.body).to include("Some products require a note")
      expect(original_order.reload.cross_core_project).to be_nil
    end
  end
end
