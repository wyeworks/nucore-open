# frozen_string_literal: true

require "rails_helper"

RSpec.describe Reports::AccountMembershipReport do
  subject(:report) { described_class.new }

  def header(key)
    report.column_headers[report.default_report_hash.keys.index(key)]
  end

  def url_helpers
    Rails.application.routes.url_helpers
  end

  def rows
    CSV.parse(report.to_csv, headers: true)
  end

  def row_for(user, account)
    rows.find { |row| row[header(:username)] == user.username && row[header(:account_number)] == account.account_number }
  end

  it "names the file" do
    expect(report.filename).to eq("account_member_data.csv")
  end

  it "labels the account columns like the account model does" do
    expect(header(:account_number)).to eq(Account.human_attribute_name(:account_number))
    expect(header(:type)).to eq("#{Account.model_name.human} Type")
  end

  context "with no account users" do
    it "only renders the headers in order" do
      expect(CSV.parse(report.to_csv)).to eq(
        [
          %i[username account_number account_url description type expiration
             suspended deleted account_role facilities full_name email].map { |key| header(key) },
        ],
      )
    end
  end

  context "with account users" do
    let(:owner) { create(:user) }
    let(:purchaser) { create(:user) }
    let(:account) { create(:nufs_account, :with_account_owner, owner:) }
    let!(:purchaser_account_user) { create(:account_user, :purchaser, user: purchaser, account:) }

    it "renders one row per account user" do
      expect(rows.size).to eq(2)
    end

    it "renders the account and user details" do
      row = row_for(owner, account)

      expect(row.to_h).to include(
        header(:account_url) => url_helpers.facility_account_url(Facility.cross_facility, account),
        header(:description) => account.description,
        header(:type) => account.type_string,
        header(:expiration) => account.expires_at.strftime("%B %e, %Y"),
        header(:suspended) => "",
        header(:deleted) => "",
        header(:account_role) => AccountUser::ACCOUNT_OWNER,
        header(:full_name) => owner.full_name,
        header(:email) => owner.email,
      )
    end

    it "renders the role of each member" do
      expect(row_for(purchaser, account)[header(:account_role)]).to eq(AccountUser::ACCOUNT_PURCHASER)
    end

    it "includes suspended accounts with their suspension date" do
      account.update!(suspended_at: 2.days.ago)

      expect(row_for(owner, account)[header(:suspended)]).to eq(account.suspended_at.strftime("%B %e, %Y"))
    end

    it "includes revoked memberships with their revocation date" do
      purchaser_account_user.update!(deleted_at: 1.day.ago, deleted_by: owner.id)

      expect(row_for(purchaser, account)[header(:deleted)]).to eq(purchaser_account_user.deleted_at.strftime("%B %e, %Y"))
    end
  end

  context "with a per-facility account", if: Account.config.facility_account_types.include?("PurchaseOrderAccount") do
    let(:owner) { create(:user) }
    let(:facility) { create(:facility) }
    let(:other_facility) { create(:facility) }
    let(:account) { create(:purchase_order_account, :with_account_owner, owner:, facility:) }

    it "links to the account under its facility" do
      expect(row_for(owner, account)[header(:account_url)]).to eq(url_helpers.facility_account_url(facility, account))
    end

    it "lists every facility" do
      account.facilities << other_facility

      expect(row_for(owner, account)[header(:facilities)].split(";")).to contain_exactly(facility.name, other_facility.name)
    end
  end
end
