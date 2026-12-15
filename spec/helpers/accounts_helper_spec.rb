# frozen_string_literal: true

require "rails_helper"

RSpec.describe AccountsHelper do
  describe "#payment_source_link_or_text" do
    subject { payment_source_link_or_text(account) }
    let(:account) { build_stubbed(:nufs_account) }
    let(:current_ability) { create(:ability, facility: current_facility) }
    let(:current_facility) { build_stubbed(:facility) }

    before(:each) do
      allow(current_ability)
        .to receive(:can?)
        .with(:edit, account)
        .and_return(allowed?)
    end

    context "when allowed to edit the account and the members flag is off", feature_setting: { "accounts.default_to_members_tab" => false } do
      let(:allowed?) { true }
      let(:expected_path) do
        facility_account_path(current_facility, account)
      end

      it { is_expected.to include(expected_path).and include(account.to_s) }
    end

    context "when allowed to edit the account and the members flag is on", feature_setting: { "accounts.default_to_members_tab" => true } do
      let(:allowed?) { true }
      let(:expected_path) do
        facility_account_members_path(current_facility, account)
      end

      before { allow(current_ability).to receive(:can?).with(:members, account).and_return(true) }

      it { is_expected.to include(expected_path).and include(account.to_s) }
    end

    context "when not allowed to edit the account" do
      let(:allowed?) { false }

      it { is_expected.to eq(account.to_s) }
    end
  end

  describe "#facility_account_default_path" do
    subject { facility_account_default_path(current_facility, account) }
    let(:account) { create(:nufs_account, :with_account_owner) }
    let(:current_facility) { Facility.cross_facility }
    let(:current_ability) { Ability.new(user, current_facility) }
    let(:details_path) { facility_account_path(current_facility, account) }
    let(:members_path) { facility_account_members_path(current_facility, account) }

    context "when the flag is off", feature_setting: { "accounts.default_to_members_tab" => false } do
      let(:user) { create(:user, :administrator) }

      it { is_expected.to eq(details_path) }
    end

    context "when the flag is on", feature_setting: { "accounts.default_to_members_tab" => true } do
      context "and the user can view members" do
        let(:user) { create(:user, :administrator) }

        it { is_expected.to eq(members_path) }
      end

      context "and the user cannot view members" do
        let(:user) { create(:user, :account_manager) }

        it { is_expected.to eq(details_path) }
      end
    end
  end
end
