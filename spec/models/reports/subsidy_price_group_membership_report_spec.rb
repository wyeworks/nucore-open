# frozen_string_literal: true

require "rails_helper"

RSpec.describe Reports::SubsidyPriceGroupMembershipReport do
  subject(:report) { described_class.new }

  let(:facility) { create(:facility) }
  let(:price_group) { create(:price_group, facility:) }

  def header(key)
    report.column_headers[report.default_report_hash.keys.index(key)]
  end

  def rows
    CSV.parse(report.to_csv, headers: true)
  end

  def rows_for(price_group)
    rows.select { |row| row[header(:price_group)] == price_group.name }
  end

  it "names the file" do
    expect(report.filename).to eq("subsidy_price_group_members.csv")
  end

  it "renders the headers in order" do
    expect(CSV.parse(report.to_csv).first).to eq(
      %i[price_group facility member_type full_name username email account_number account_description account_owner]
        .map { |key| header(key) },
    )
  end

  it "labels the username column like the user model does" do
    expect(header(:username)).to eq(User.human_attribute_name(:username))
  end

  it "labels the account number column like the account model does" do
    expect(header(:account_number)).to eq(Account.human_attribute_name(:account_number))
  end

  context "with a user member" do
    let(:user) { create(:user) }

    before { create(:user_price_group_member, price_group:, user:) }

    it "renders the user details" do
      expect(rows_for(price_group).map(&:to_h)).to eq(
        [
          {
            header(:price_group) => price_group.name,
            header(:facility) => facility.name,
            header(:member_type) => User.model_name.human,
            header(:full_name) => user.full_name,
            header(:username) => user.username,
            header(:email) => user.email,
            header(:account_number) => nil,
            header(:account_description) => nil,
            header(:account_owner) => nil,
          },
        ],
      )
    end

    it "excludes deleted memberships" do
      UserPriceGroupMember.find_by(user:, price_group:).destroy

      expect(rows_for(price_group)).to be_empty
    end
  end

  context "with an account member" do
    let(:owner) { create(:user) }
    let(:account) { create(:nufs_account, :with_account_owner, owner:) }

    before { create(:account_price_group_member, price_group:, account:) }

    it "renders the account details" do
      expect(rows_for(price_group).map(&:to_h)).to eq(
        [
          {
            header(:price_group) => price_group.name,
            header(:facility) => facility.name,
            header(:member_type) => Account.model_name.human,
            header(:full_name) => nil,
            header(:username) => nil,
            header(:email) => nil,
            header(:account_number) => account.account_number,
            header(:account_description) => account.description,
            header(:account_owner) => owner.name,
          },
        ],
      )
    end
  end

  context "with several price groups" do
    let(:global_group) { create(:price_group, :cancer_center) }
    let(:hidden_group) { create(:price_group, :hidden, facility:) }
    let(:non_subsidy_group) { create(:price_group, :global_external) }

    before do
      [price_group, global_group, hidden_group, non_subsidy_group].each do |group|
        create(:user_price_group_member, price_group: group, user: create(:user))
      end
    end

    it "lists global subsidy groups as global" do
      expect(rows_for(global_group).first[header(:facility)]).to eq("Global")
    end

    it "skips hidden and non-subsidy groups" do
      expect(rows_for(hidden_group)).to be_empty
      expect(rows_for(non_subsidy_group)).to be_empty
    end
  end

  describe "external subsidy groups" do
    let(:external_base) { create(:price_group, :global_external) }
    let(:external_subsidy) { create(:price_group, facility:, is_internal: false, parent_price_group: external_base) }

    before { create(:user_price_group_member, price_group: external_subsidy, user: create(:user)) }

    it "includes them when external subsidies are enabled", feature_setting: { "pricing.external_price_group_subsidies" => true } do
      expect(rows_for(external_subsidy).size).to eq(1)
    end

    it "excludes them when external subsidies are disabled", feature_setting: { "pricing.external_price_group_subsidies" => false } do
      expect(rows_for(external_subsidy)).to be_empty
    end
  end

  describe "reservation window only groups" do
    let(:window_only_group) { create(:price_group, :reservation_window_only, facility:, is_internal: true) }

    before { create(:user_price_group_member, price_group: window_only_group, user: create(:user)) }

    it "excludes them when the feature is enabled", feature_setting: { "pricing.reservation_window_only_price_groups" => true } do
      expect(rows_for(window_only_group)).to be_empty
    end

    it "includes them when the feature is disabled", feature_setting: { "pricing.reservation_window_only_price_groups" => false } do
      expect(rows_for(window_only_group).size).to eq(1)
    end
  end
end
