# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Product sidebar counts" do
  let(:facility) { create(:setup_facility) }
  let(:director) { create(:user, :facility_director, facility:) }

  before do
    create(:setup_item, facility:)
    create(:setup_item, facility:, is_hidden: true)
    create(:setup_item, facility:, is_archived: true)
    create(:setup_service, facility:, is_archived: true)

    login_as director
    visit facility_items_path(facility)
  end

  context "when the flag is on", feature_setting: { "products.sidebar_active_products_count" => true } do
    it "leaves archived products out of the counts" do
      within(".sidebar-nav") do
        expect(page).to have_link("Items (2)", exact: true)
        expect(page).to have_link("Services (0)", exact: true)
      end
    end

    it "matches the count in the active products tab" do
      create(:setup_instrument, facility:)
      create(:setup_instrument, facility:, is_hidden: true)
      create(:setup_instrument, facility:, is_archived: true)

      visit facility_instruments_path(facility)

      expect(page).to have_link("Active Instruments (2)", exact: true)
      within(".sidebar-nav") do
        expect(page).to have_link("Instruments (2)", exact: true)
      end
    end
  end

  context "when the flag is off", feature_setting: { "products.sidebar_active_products_count" => false } do
    it "includes archived products in the counts" do
      within(".sidebar-nav") do
        expect(page).to have_link("Items (3)", exact: true)
        expect(page).to have_link("Services (1)", exact: true)
      end
    end
  end
end
