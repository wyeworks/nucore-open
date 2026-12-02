# frozen_string_literal: true

require "rails_helper"

RSpec.describe ReservationWindow do
  describe "max_window when the feature is off", feature_setting: { "pricing.reservation_window_only_price_groups" => false } do
    let(:instrument) { create(:setup_instrument) }
    let(:reservation) { create(:setup_reservation, product: instrument) }
    let(:instance) do
      described_class.new(reservation, create(:user))
    end

    it "takes price groups from product and not order detail" do
      expect(reservation.order_detail).not_to receive(:price_groups)
      expect(instrument).to receive(:price_groups)

      instance.max_window
    end

    it "does not give per account dates" do
      expect(instance.max_dates_by_account).to be_nil
    end
  end

  describe "max_window", feature_setting: { "pricing.reservation_window_only_price_groups" => true } do
    let(:instrument) { create(:setup_instrument) }
    let!(:reservation) { create(:setup_reservation, product: instrument) }
    let(:order_detail) { reservation.order_detail }
    let!(:account) { order_detail.account }
    let(:user) { order_detail.user }
    let(:instance) { described_class.new(reservation, create(:user)) }
    let!(:window_only_group) { create(:price_group, :reservation_window_only, facility: instrument.facility) }
    let(:pricing_group) { instrument.price_policies.first.price_group }

    before do
      # Includes the global groups the account owner belongs to
      instrument.price_group_products.update_all(reservation_window: 7)
      create(:price_group_product, price_group: window_only_group, product: instrument, reservation_window: 90)
    end

    it "uses the order detail's account" do
      expect(instance.max_window).to eq(7)
    end

    it "does not offer windows of groups the account is not in" do
      expect(instance.max_date).to eq(7.days.from_now.to_date)
    end

    context "when the account is in a reservation window only group" do
      before do
        create(:account_price_group_member, account:, price_group: window_only_group)
        account.reload
      end

      it "uses the group's window" do
        expect(instance.max_window).to eq(90)
      end
    end

    context "when the order detail has no account yet" do
      let(:other_account) { create(:setup_account, owner: user) }
      let(:instance) { described_class.new(reservation, create(:user), accounts: [account, other_account]) }

      before do
        order_detail.update_column(:account_id, nil)
        create(:account_price_group_member, account: other_account, price_group: pricing_group)
        create(:account_price_group_member, account: other_account, price_group: window_only_group)
        reservation.reload
      end

      it "uses the longest window among the user's accounts" do
        expect(instance.max_window).to eq(90)
      end

      it "returns each account's last date" do
        expect(instance.max_dates_by_account).to eq(
          account.id => 7.days.from_now.to_date.iso8601,
          other_account.id => 90.days.from_now.to_date.iso8601,
        )
      end

      it "looks up the user's accounts only once" do
        instance = described_class.new(reservation, create(:user))
        expect_any_instance_of(User).to receive(:accounts_for_product).once.and_call_original

        3.times { instance.max_date }
        instance.max_dates_by_account
        expect(instance.accounts).to include(account, other_account)
      end

      context "when the user is an operator" do
        let(:instance) { described_class.new(reservation, create(:user, :staff, facility: instrument.facility), accounts: [account, other_account]) }

        it "returns the operator's last date for every account" do
          expect(instance.max_dates_by_account).to eq(
            account.id => 365.days.from_now.to_date.iso8601,
            other_account.id => 365.days.from_now.to_date.iso8601,
          )
        end
      end

      context "when the instrument is nonbillable" do
        before { instrument.update!(billing_mode: "Nonbillable") }

        it "uses the nonbillable group's window for every account" do
          expect(instance.max_dates_by_account).to eq(
            account.id => 7.days.from_now.to_date.iso8601,
            other_account.id => 7.days.from_now.to_date.iso8601,
          )
        end
      end
    end
  end

  describe "operator window" do
    let(:instrument) { create(:setup_instrument) }
    let(:reservation) { create(:reservation, product: instrument) }
    let(:instance) { described_class.new(reservation, user) }

    context "when user is facility staff" do
      let(:user) { create(:user, :staff, facility: instrument.facility) }

      it "gets the operator window" do
        expect(instance.max_window).to eq(365)
        expect(instance.max_days_ago).to eq(-365)
      end
    end

    context "when user has order management granular permission", feature_setting: { granular_permissions: true } do
      let(:user) { create(:user) }

      before do
        create(:facility_user_permission, user:, facility: instrument.facility, order_management: true)
      end

      it "gets the operator window" do
        expect(instance.max_window).to eq(365)
        expect(instance.max_days_ago).to eq(-365)
      end
    end

    context "when user has no roles or permissions" do
      let(:user) { create(:user) }

      it "gets the end user window" do
        expect(instance.max_days_ago).to eq(0)
      end
    end
  end

  describe "reserve date bounds" do
    let(:instrument) { create(:setup_instrument) }
    let(:reservation) { create(:reservation, product: instrument) }
    let(:instance) { described_class.new(reservation, user) }

    context "when user is facility staff" do
      let(:user) { create(:user, :staff, facility: instrument.facility) }

      it "returns dates spanning the operator window" do
        expect(instance.min_date).to eq(365.days.ago.to_date)
        expect(instance.max_date).to eq(365.days.from_now.to_date)
      end
    end

    context "when user has no roles or permissions" do
      let(:user) { create(:user) }

      it "starts the window today" do
        expect(instance.min_date).to eq(Date.current)
      end
    end
  end
end
