# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Bulk canceling an order import", :js, feature_setting: { "orders.bulk_cancel_order_imports" => true } do
  let(:facility) { create(:setup_facility) }
  let(:product) { create(:setup_item, facility:) }
  let(:admin) { create(:user, :administrator) }
  let(:order_import) { create(:order_import, facility:) }
  let(:order_details) { create_list(:complete_order, 2, product:).map { |order| order.order_details.first } }

  before do
    order_details.each { |order_detail| order_detail.update!(order_import:) }
    login_as admin
  end

  it "cancels every transaction from the import and marks them" do
    visit new_facility_order_import_path(facility)
    click_link "View"

    expect(page).to have_content("Bulk Import: #{order_import.upload_file.name}")
    order_details.each { |order_detail| expect(page).to have_link(order_detail.to_s) }

    message = accept_confirm { click_button "Cancel All Transactions" }
    expect(message).to eq("Do you really want to cancel 2 transactions from this bulk import? This cannot be undone.")

    expect(page).to have_content("2 transactions from this bulk import were canceled.")
    expect(page).to have_content("This bulk import was canceled by #{admin.full_name}")
    expect(page).not_to have_button("Cancel All Transactions")
    within("#order-import-transactions") do
      expect(page).to have_content("Canceled as part of bulk import ##{order_import.id} cancellation", count: 2)
    end

    visit new_facility_order_import_path(facility)
    expect(page).to have_content("by #{admin.full_name}")
  end
end
