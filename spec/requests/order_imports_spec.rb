# frozen_string_literal: true

require "rails_helper"

RSpec.describe "order imports" do
  let(:facility) { create(:setup_facility) }

  describe "new" do
    describe "history" do
      let!(:order_import) { create(:order_import, facility:) }

      before { login_as create(:user, :administrator) }

      it "shows uploaded file url" do
        get new_facility_order_import_path(facility)

        expect(page).to have_text("Import History")
        expect(page).to have_link(order_import.upload_file.name)
      end

      context "when bulk cancel is enabled", feature_setting: { "orders.bulk_cancel_order_imports" => true } do
        it "links to the import detail" do
          get new_facility_order_import_path(facility)

          expect(page).to have_link("View", href: facility_order_import_path(facility, order_import))
        end
      end

      context "when bulk cancel is disabled", feature_setting: { "orders.bulk_cancel_order_imports" => false } do
        it "does not link to the import detail" do
          get new_facility_order_import_path(facility)

          expect(page).not_to have_link("View")
        end
      end
    end
  end

  describe "bulk cancel" do
    let(:product) { create(:setup_item, facility:) }
    let(:order_import) { create(:order_import, facility:) }
    let(:order_detail) { create(:complete_order, product:).order_details.first }

    before { order_detail.update!(order_import:) }

    context "when the feature is enabled", feature_setting: { "orders.bulk_cancel_order_imports" => true } do
      context "as a global admin" do
        before { login_as create(:user, :administrator) }

        it "shows a warning instead of the cancel button when a transaction is reconciled" do
          order_detail.update_columns(state: "reconciled")

          get facility_order_import_path(facility, order_import)

          expect(page).to have_content("1 transaction from this bulk import is reconciled.")
          expect(page).not_to have_button("Cancel All Transactions")
        end

        it "does not cancel an import from another facility" do
          other_import = create(:order_import, facility: create(:setup_facility))

          post bulk_cancel_facility_order_import_path(facility, other_import)

          expect(response).to have_http_status(:not_found)
        end
      end

      context "as a facility director" do
        before { login_as create(:user, :facility_director, facility:) }

        it "shows the transactions without the cancel button" do
          get facility_order_import_path(facility, order_import)

          expect(response).to have_http_status(:ok)
          expect(page).to have_link(order_detail.to_s)
          expect(page).not_to have_button("Cancel All Transactions")
        end

        it "is forbidden to cancel" do
          post bulk_cancel_facility_order_import_path(facility, order_import)

          expect(response).to have_http_status(:forbidden)
          expect(order_detail.reload).to be_complete
        end
      end
    end

    context "when the feature is disabled", feature_setting: { "orders.bulk_cancel_order_imports" => false } do
      before { login_as create(:user, :administrator) }

      it "responds not found for the detail page" do
        get facility_order_import_path(facility, order_import)

        expect(response).to have_http_status(:not_found)
      end

      it "responds not found for the cancel" do
        post bulk_cancel_facility_order_import_path(facility, order_import)

        expect(response).to have_http_status(:not_found)
        expect(order_detail.reload).to be_complete
      end
    end
  end
end
