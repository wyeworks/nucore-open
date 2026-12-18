# frozen_string_literal: true

require "rails_helper"

RSpec.describe Ability do
  subject(:ability) { Ability.new(user, subject_resource, stub_controller) }
  let(:facility) { create(:setup_facility) }
  let(:instrument) { create(:instrument_requiring_approval, facility:) }
  let(:stub_controller) { OpenStruct.new }
  let(:subject_resource) { facility }

  shared_examples_for "it can not manage training requests" do
    let(:subject_resource) { create(:training_request, product: instrument) }

    %i[read update delete index].each do |action|
      it { is_expected.not_to be_allowed_to(action, TrainingRequest) }
    end
  end

  shared_examples_for "it can manage training requests" do
    let(:subject_resource) { create(:training_request, product: instrument) }

    it { is_expected.to be_allowed_to(:manage, TrainingRequest) }
  end

  shared_examples_for "it can destroy admistrative reservations" do
    let(:order) { build_stubbed(:order) }
    let(:order_detail) { build_stubbed(:order_detail, order:) }

    context "with a regular reservation" do
      let(:reservation) { Reservation.new(order_detail:) }

      it { is_expected.not_to be_allowed_to(:destroy, reservation) }
    end

    context "with an admin reservation" do
      let(:reservation) { Reservation.new(order_detail_id: nil) }

      it { is_expected.to be_allowed_to(:destroy, reservation) }
    end
  end

  shared_examples_for "it has estimate abilities" do
    it_is_allowed_to([:manage, :duplicate, :recalculate], Estimate)
  end

  shared_examples_for "it does not have estimate abilities" do
    it_is_not_allowed_to([:manage, :duplicate, :recalculate], Estimate)
  end

  shared_examples_for "it allows switch_to on active, but not deactivated users" do
    let(:stub_controller) { UsersController.new }
    let(:active_user) { FactoryBot.build(:user) }
    let(:suspended_user) { FactoryBot.build(:user, :suspended) }

    it { is_expected.to be_allowed_to(:switch_to, active_user) }
    it { is_expected.not_to be_allowed_to(:switch_to, suspended_user) }
  end

  describe "account manager" do
    let(:user) { create(:user, :account_manager) }
    let(:other_user) { User.new }

    it { is_expected.to be_allowed_to(:manage_users, Facility.cross_facility) }
    it { is_expected.not_to be_allowed_to(:read, Notification) }
    it { is_expected.not_to be_allowed_to(:show_problems, Reservation) }
    it { is_expected.not_to be_allowed_to(:manage_billing, facility) }
    it { is_expected.not_to be_allowed_to(:administer, User) }
    it { is_expected.not_to be_allowed_to(:batch_update, Order) }
    it_is_not_allowed_to([:batch_update, :cancel, :index], Reservation)
    it_is_not_allowed_to([:edit, :update]) { FactoryBot.create(:user) }

    context "in a single facility" do
      it { is_expected.not_to be_allowed_to(:manage_accounts, facility) }
      it { is_expected.not_to be_allowed_to(:manage, Account) }
      it { is_expected.not_to be_allowed_to(:manage, AccountUser) }
      it { is_expected.not_to be_allowed_to(:manage, User) }
      it { is_expected.not_to be_allowed_to(:switch_to, other_user) }
    end

    shared_examples_for "correct User permissions" do
      context "when create_users feature is on", feature_setting: { "users_authentication.create_users" => true } do
        it_is_allowed_to(%i[new create read index accounts search], User)
        it_is_not_allowed_to(%i[switch_to edit update suspend unsuspend orders], User)
      end

      context "when create_users feature is off", feature_setting: { "users_authentication.create_users" => false } do
        it_is_allowed_to([:read, :index, :accounts, :search], User)
        it_is_not_allowed_to(%i[new create edit update switch_to suspend unsuspend orders], User)
      end
    end

    context "in cross-facility" do
      let(:facility) { Facility.cross_facility }

      it { is_expected.to be_allowed_to(:manage_accounts, facility) }
      it_is_allowed_to(%i[new create read edit update suspend unsuspend], Account)
      it { is_expected.to be_allowed_to(:manage, AccountUser) }

      it_behaves_like "correct User permissions"
    end

    context "in no facility" do
      let(:facility) { nil }

      it { is_expected.to be_allowed_to(:manage, AccountUser) }

      it_behaves_like "correct User permissions"
    end
  end

  describe "administrator" do
    let(:user) { create(:user, :administrator) }

    it_behaves_like "it allows switch_to on active, but not deactivated users"

    context "managing price groups" do
      context "when the price group has a facility" do
        let(:subject_resource) { create(:price_group, facility:) }

        it { is_expected.to be_allowed_to(:manage, UserPriceGroupMember) }
      end

      context "when the price group is global" do
        let(:subject_resource) { create(:price_group, :global) }

        it { is_expected.not_to be_allowed_to(:manage, UserPriceGroupMember) }

        context "when it's the cancer center price group" do
          let(:subject_resource) { create(:price_group, :cancer_center) }

          it { is_expected.to be_allowed_to(:manage, UserPriceGroupMember) }
        end
      end
    end

    it { is_expected.to be_allowed_to(:read, Notification) }
    it { is_expected.to be_allowed_to(:manage, Schedule) }
    it { is_expected.to be_allowed_to(:create_duration_billing, Product) }

    describe StoredFile do
      describe "#download" do
        let(:subject_resource) { build_stubbed(:stored_file) }

        it { is_expected.to be_allowed_to(:download, StoredFile) }
      end
    end

    it { is_expected.to be_allowed_to(:manage, TrainingRequest) }
    it { is_expected.to be_allowed_to(:show_problems, Reservation) }
    it { is_expected.to be_allowed_to(:manage_users, Facility.cross_facility) }

    context "in a single facility" do
      let(:internal_user) { FactoryBot.create(:user) }
      let(:external_user) { FactoryBot.create(:user, :external) }
      it_is_allowed_to(%i[bring_online create edit new update], OfflineReservation)
      it { is_expected.to be_allowed_to(:manage, User) }
      it { is_expected.to be_allowed_to(:manage_accounts, facility) }
      it { is_expected.to be_allowed_to(:manage_billing, facility) }
      it { is_expected.to be_allowed_to(:batch_update, Order) }
      it { is_expected.to be_allowed_to(:batch_update, Reservation) }

      context "when create_users feature is on", feature_setting: { "users_authentication.create_users" => true } do
        context "when user is external" do
          it { is_expected.to be_allowed_to(:edit, external_user) }
          it { is_expected.to be_allowed_to(:update, external_user) }
        end

        context "when user is internal" do
          it { is_expected.to be_allowed_to(:edit, internal_user) }
          it { is_expected.to be_allowed_to(:update, internal_user) }
        end
      end

      context "when create_users feature is off", feature_setting: { "users_authentication.create_users" => false } do
        context "when user is external" do
          it { is_expected.not_to be_allowed_to(:edit, external_user) }
          it { is_expected.not_to be_allowed_to(:update, external_user) }
        end

        context "when user is internal" do
          it { is_expected.not_to be_allowed_to(:edit, internal_user) }
          it { is_expected.not_to be_allowed_to(:update, internal_user) }
        end
      end
    end

    context "in cross-facility" do
      let(:facility) { Facility.cross_facility }

      it { is_expected.to be_allowed_to(:manage, User) }
      it { is_expected.not_to be_allowed_to(:manage_accounts, facility) }
      it { is_expected.not_to be_allowed_to(:manage_billing, facility) }
    end

    context "in no facility" do
      let(:facility) { nil }

      it { is_expected.not_to be_allowed_to(:manage, User) }
    end
  end

  describe "global billing administrator", feature_setting: { "roles.global_billing_administrator" => true } do
    let(:user) { create(:user, :global_billing_administrator) }

    it { is_expected.to be_allowed_to(:manage, Account) }
    it { is_expected.to be_allowed_to(:manage, Journal) }
    it { is_expected.to be_allowed_to(:manage, OrderDetail) }
    it_is_not_allowed_to([:edit, :update]) { FactoryBot.create(:user) }

    context "in a single facility" do
      it { is_expected.not_to be_allowed_to(:manage_users, facility) }
      it_is_allowed_to([:send_receipt, :show], Order)
      it { is_expected.not_to be_allowed_to(:manage_billing, facility) }
      it { is_expected.not_to be_allowed_to(:transactions, facility) }
      it { is_expected.not_to be_allowed_to(:manage, Reservation) }

      context "when show_estimates_option is enabled", feature_setting: { show_estimates_option: true } do
        it_behaves_like "it has estimate abilities"
      end

      context "when show_estimates_option is disabled", feature_setting: { show_estimates_option: false } do
        it_behaves_like "it does not have estimate abilities"
      end
    end

    context "in cross-facility" do
      let(:facility) { Facility.cross_facility }

      context "with the users tab active", feature_setting: { "roles.global_billing_administrator_users_tab" => true } do
        it { is_expected.to be_allowed_to(:manage_users, facility) }
      end

      context "with the users tab inactive", feature_setting: { "roles.global_billing_administrator_users_tab" => false } do
        it { is_expected.not_to be_allowed_to(:manage_users, facility) }
      end

      %i[disputed_orders manage_billing movable_transactions transactions reassign_chart_strings confirm_transactions move_transactions].each do |action|
        it { is_expected.to be_allowed_to(action, facility) }
      end
      it_is_allowed_to([:accounts, :index, :orders, :show], User)
      it_is_not_allowed_to([:create, :switch_to], User)
      it { is_expected.to be_allowed_to(:show, Order) }
      it_is_not_allowed_to([:edit, :update], Reservation)
      it { is_expected.not_to be_allowed_to(:administer, Product) }
      it_is_allowed_to(:manage, Statement)
    end

    context "in no facility" do
      let(:facility) { nil }

      context "with the users tab active", feature_setting: { "roles.global_billing_administrator_users_tab" => true } do
        it { is_expected.to be_allowed_to(:manage_users, Facility.cross_facility) }
      end

      context "with the users tab inactive", feature_setting: { "roles.global_billing_administrator_users_tab" => false } do
        it { is_expected.not_to be_allowed_to(:manage_users, Facility.cross_facility) }
      end

      it { is_expected.to be_allowed_to(:manage_billing, Facility.cross_facility) }
      it_is_not_allowed_to([:create, :switch_to], User)
      it_is_not_allowed_to(:manage, Statement)
    end
  end

  describe "facility administrator" do
    let(:user) { create(:user, :facility_administrator, facility:) }

    it_is_allowed_to(%i[bring_online create edit new update], OfflineReservation)
    it { is_expected.to be_allowed_to(:manage, Account) }
    it { is_expected.to be_allowed_to(:manage, FacilityAccount) }
    it { is_expected.to be_allowed_to(:read, Notification) }
    it { is_expected.to be_allowed_to(:manage, Schedule) }
    it { is_expected.to be_allowed_to(:manage, TrainingRequest) }
    it { is_expected.to be_allowed_to(:show_problems, Reservation) }
    it { is_expected.to be_allowed_to(:batch_update, Order) }
    it_is_allowed_to([:batch_update, :cancel, :index], Reservation)
    it { is_expected.to be_allowed_to(:administer, User) }
    it { is_expected.to be_allowed_to(:manage, PriceGroup) }
    it { is_expected.to be_allowed_to(:manage, PriceGroupDiscount) }
    it { is_expected.to be_allowed_to(:manage, ScheduleRule) }
    it { is_expected.to be_allowed_to(:manage, ProductAccessGroup) }
    it { is_expected.not_to be_allowed_to(:create_duration_billing, Product) }
    it_is_not_allowed_to([:edit, :update]) { FactoryBot.create(:user) }
    it { is_expected.to be_allowed_to(:manage, ProductNotification, facility_id: facility.id) }

    it_behaves_like "it can destroy admistrative reservations"
    it_behaves_like "it allows switch_to on active, but not deactivated users"

    context "when show_estimates_option is enabled", feature_setting: { show_estimates_option: true } do
      it_behaves_like "it has estimate abilities"
    end

    context "when show_estimates_option is disabled", feature_setting: { show_estimates_option: false } do
      it_behaves_like "it does not have estimate abilities"
    end
  end

  describe "facility director" do
    let(:user) { create(:user, :facility_director, facility:) }

    context "managing price groups" do
      context "when the price group has a facility" do
        let(:subject_resource) { create(:price_group, facility:) }

        it { is_expected.to be_allowed_to(:manage, UserPriceGroupMember) }
      end

      context "when the price group is global" do
        let(:subject_resource) { create(:price_group, :global) }

        it { is_expected.not_to be_allowed_to(:manage, UserPriceGroupMember) }

        context "when it's the cancer center price group" do
          let(:subject_resource) { create(:price_group, :cancer_center) }

          it { is_expected.not_to be_allowed_to(:manage, UserPriceGroupMember) }
        end
      end
    end

    it_is_allowed_to(%i[bring_online create edit new update], OfflineReservation)
    it { is_expected.to be_allowed_to(:manage, Account) }
    it { is_expected.to be_allowed_to(:manage, FacilityAccount) }
    it { is_expected.to be_allowed_to(:manage, TrainingRequest) }
    it { is_expected.to be_allowed_to(:read, Notification) }
    it { is_expected.to be_allowed_to(:manage, Schedule) }
    it { is_expected.to be_allowed_to(:show_problems, Reservation) }
    it { is_expected.to be_allowed_to(:batch_update, Order) }
    it_is_allowed_to([:batch_update, :cancel, :index], Reservation)
    it { is_expected.to be_allowed_to(:manage, ScheduleRule) }
    it { is_expected.to be_allowed_to(:manage, ProductAccessGroup) }
    it { is_expected.to be_allowed_to(:administer, User) }
    it { is_expected.not_to be_allowed_to(:manage_accounts, Facility.cross_facility) }
    it { is_expected.not_to be_allowed_to(:manage_billing, Facility.cross_facility) }
    it { is_expected.not_to be_allowed_to(:manage_users, Facility.cross_facility) }
    it_behaves_like "it can destroy admistrative reservations"
    it_behaves_like "it allows switch_to on active, but not deactivated users"
    it_behaves_like "it can manage training requests"

    context "when facility_directors_can_manage_price_groups enabled", feature_setting: { "pricing.facility_directors_can_manage_price_groups" => true } do
      it_is_allowed_to(:manage, PriceGroup)
      it_is_allowed_to(:manage, PricePolicy)
      it_is_allowed_to(:manage, InstrumentPricePolicy)
      it_is_allowed_to(:manage, ItemPricePolicy)
      it_is_allowed_to(:manage, ServicePricePolicy)
    end

    context "when facility_directors_can_manage_price_groups disabled", feature_setting: { "pricing.facility_directors_can_manage_price_groups" => false } do
      it_is_allowed_to([:show, :index], PriceGroup)
      it_is_not_allowed_to([:create, :edit, :update, :destroy], PriceGroup)
      it_is_allowed_to([:show, :index], PricePolicy)
      it_is_not_allowed_to([:create, :edit, :update, :destroy], PricePolicy)
      it_is_allowed_to([:show, :index], InstrumentPricePolicy)
      it_is_not_allowed_to([:create, :edit, :update, :destroy], InstrumentPricePolicy)
      it_is_allowed_to([:show, :index], ItemPricePolicy)
      it_is_not_allowed_to([:create, :edit, :update, :destroy], ItemPricePolicy)
      it_is_allowed_to([:show, :index], ServicePricePolicy)
      it_is_not_allowed_to([:create, :edit, :update, :destroy], ServicePricePolicy)
    end

    context "when show_estimates_option is enabled", feature_setting: { show_estimates_option: true } do
      it_behaves_like "it has estimate abilities"
    end

    context "when show_estimates_option is disabled", feature_setting: { show_estimates_option: false } do
      it_behaves_like "it does not have estimate abilities"
    end
  end

  describe "facility billing administrator" do
    let(:user) { create(:user, :facility_billing_administrator, facility:) }

    it_is_allowed_to(:manage, Journal)
    it_is_allowed_to(:manage, Statement)
    it_is_allowed_to(:manage, OrderDetail)
    it_is_allowed_to(:manage, Account)
    it_is_not_allowed_to(%i[create edit update suspend switch_to], User)
    it_is_allowed_to(%i[accounts index orders show administer], User)

    context "in a single facility" do
      let(:subject_resource) { facility }

      it_is_allowed_to([:list, :dashboard, :show], Facility)
      it_is_allowed_to([:index, :show, :timeline], Reservation)
      it_is_not_allowed_to([:edit, :update, :destroy], Reservation)
      it_is_allowed_to(%i[administer index view_details schedule show], Product)
      it_is_not_allowed_to([:edit, :update, :destroy], Product)
      it_is_allowed_to([:show, :index], PriceGroup)
      it_is_not_allowed_to([:create, :edit, :update, :destroy], PriceGroup)
      it_is_allowed_to([:show, :index], PricePolicy)
      it_is_not_allowed_to([:create, :edit, :update, :destroy], PricePolicy)

      it { is_expected.to be_allowed_to(:index, BundleProduct) }
      it { is_expected.to be_allowed_to(:index, ScheduleRule) }
      it { is_expected.to be_allowed_to(:index, ServicePricePolicy) }
      it { is_expected.to be_allowed_to(:index, ProductAccessory) }
      it { is_expected.to be_allowed_to(:index, ProductAccessGroup) }
      it { is_expected.to be_allowed_to(:edit, PriceGroupProduct) }
      it { is_expected.to be_allowed_to(:index, StoredFile) }

      it { is_expected.to be_allowed_to(:manage, AccountUser) }

      it { is_expected.to be_allowed_to(:manage_users, subject_resource) }
      it { is_expected.to be_allowed_to(:manage_billing, subject_resource) }
      it_is_allowed_to(%i[accounts index orders show administer], User)
      it_is_not_allowed_to([:create, :edit, :update, :switch_to], User)
      it_is_allowed_to([:send_receipt, :show], Order)
      it_is_not_allowed_to([:update, :edit, :new, :destroy], Order)

      %i[disputed_orders movable_transactions transactions reassign_chart_strings confirm_transactions move_transactions].each do |action|
        it { is_expected.to be_allowed_to(action, subject_resource) }
      end
    end

    context "in cross-facility" do
      let(:subject_resource) { Facility.cross_facility }

      it_is_not_allowed_to(:show, Reservation)
      it_is_not_allowed_to([:administer, :index, :show], Product)
      it_is_not_allowed_to([:show, :index], PriceGroup)

      it { is_expected.not_to be_allowed_to(:manage_users, subject_resource) }
      it { is_expected.not_to be_allowed_to(:manage_billing, subject_resource) }
      it_is_not_allowed_to(%i[accounts index orders show create switch_to], User)
      it_is_not_allowed_to([:send_receipt, :show], Order)

      %i[disputed_orders manage_billing movable_transactions transactions reassign_chart_strings confirm_transactions move_transactions].each do |action|
        it { is_expected.not_to be_allowed_to(action, facility) }
      end
    end

    context "when show_estimates_option is enabled", feature_setting: { show_estimates_option: true } do
      it_behaves_like "it does not have estimate abilities"
    end

    context "when show_estimates_option is disabled", feature_setting: { show_estimates_option: false } do
      it_behaves_like "it does not have estimate abilities"
    end
  end

  shared_examples_for "it has common staff abilities" do
    it { is_expected.not_to be_allowed_to(:disputed, Order) }
    it { is_expected.not_to be_allowed_to(:manage, Account) }
    it { is_expected.to be_allowed_to(:batch_update, Order) }
    it_is_allowed_to([:batch_update, :cancel, :index], Reservation)
    it { is_expected.to be_allowed_to(:read, Notification) }
    it { is_expected.to be_allowed_to(:read, Schedule) }
    it { is_expected.to be_allowed_to(:administer, User) }
    it { is_expected.to be_allowed_to(:read, UserPriceGroupMember) }
    it { is_expected.not_to be_allowed_to(:manage, PriceGroup) }
    it { is_expected.to be_allowed_to(:index, ScheduleRule) }
    it { is_expected.to be_allowed_to(:index, ProductAccessGroup) }

    it_behaves_like "it can destroy admistrative reservations"
    it_behaves_like "it allows switch_to on active, but not deactivated users"

    it { is_expected.not_to be_allowed_to(:manage, Reservation) }
    context "when managing reservations" do
      let(:instrument) { create(:instrument, facility:) }
      let(:subject_resource) { create(:reservation, product: instrument) }

      it { is_expected.to be_allowed_to(:read, ProductAccessory) }
      it { is_expected.to be_allowed_to(:manage, Reservation) }
    end

    context "when managing order details" do
      let(:order) { build_stubbed(:order, facility:) }
      let(:subject_resource) { build_stubbed(:order_detail, order:) }

      it { is_expected.to be_allowed_to(:manage, OrderDetail) }
    end
  end

  describe "senior staff" do
    let(:user) { create(:user, :senior_staff, facility:) }

    it_behaves_like "it has common staff abilities"
    it { is_expected.to be_allowed_to(:show_problems, Reservation) }
    it { is_expected.to be_allowed_to(:show_problems, Order) }
    it_is_allowed_to(%i[bring_online create edit new update], OfflineReservation)
    it { is_expected.to be_allowed_to(:manage, TrainingRequest) }
    it { is_expected.to be_allowed_to(:manage, ScheduleRule) }
    it { is_expected.to be_allowed_to(:manage, ProductAccessGroup) }
    it_behaves_like "it can manage training requests"

    context "when show_estimates_option is enabled", feature_setting: { show_estimates_option: true } do
      it_behaves_like "it does not have estimate abilities"
    end

    context "when show_estimates_option is disabled", feature_setting: { show_estimates_option: false } do
      it_behaves_like "it does not have estimate abilities"
    end
  end

  describe "staff" do
    let(:user) { create(:user, :staff, facility:) }

    it_behaves_like "it has common staff abilities"
    it { is_expected.not_to be_allowed_to(:show_problems, Reservation) }
    it_is_not_allowed_to(%i[bring_online create edit new update], OfflineReservation)
    it { is_expected.to be_allowed_to(:create, TrainingRequest) }
    it_behaves_like "it can not manage training requests"
    it_is_allowed_to([:index, :destroy], TrainingRequest)
    it_is_not_allowed_to([:update], TrainingRequest)
    it_is_not_allowed_to([:create, :update, :destroy], ScheduleRule)
    it_is_not_allowed_to([:create, :update, :destroy], ProductAccessGroup)

    context "when show_estimates_option is enabled", feature_setting: { show_estimates_option: true } do
      it_behaves_like "it does not have estimate abilities"
    end

    context "when show_estimates_option is disabled", feature_setting: { show_estimates_option: false } do
      it_behaves_like "it does not have estimate abilities"
    end
  end

  describe "unprivileged user" do
    let(:user) { create(:user) }

    it { is_expected.not_to be_allowed_to(:manage, Account) }
    it { is_expected.to be_allowed_to(:create, TrainingRequest) }
    it_behaves_like "it can not manage training requests"
    it { is_expected.not_to be_allowed_to(:switch_to, user) }
    it_is_not_allowed_to([:cancel, :index], Reservation)

    %i[sample_result template_result].each do |file_type|
      describe "downloading a #{file_type}" do
        let(:controller_method) { file_type.to_s.pluralize.to_sym }
        let(:subject_resource) { order_detail }

        let(:stored_file) do
          build(:stored_file,
                file_type:,
                order_detail:,
                product:)
        end
        let(:order_detail) { order.order_details.first }
        let(:order) { create(:purchased_order, product:) }
        let(:product) { create(:setup_instrument, facility:) }

        context "for an order belonging to the user" do
          let(:user) { order.user }

          it "is allowed to download" do
            is_expected.to be_allowed_to(controller_method, order_detail)
          end
        end

        context "for an order that does not belong to the user" do
          let(:user) { create(:user) }

          it "is not allowed to download" do
            is_expected.not_to be_allowed_to(controller_method, order_detail)
          end
        end
      end
    end

    context "when the user has notifications" do
      let(:order) { create(:purchased_order, product:) }
      let(:product) { create(:instrument_requiring_approval) }

      before(:each) do
        merge_to_order = order.dup
        merge_to_order.save!
        order.update_attribute(:merge_with_order_id, merge_to_order.id)
        MergeNotification.create_for!(user, order.order_details.first.reload)
      end

      it { is_expected.to be_allowed_to(:read, Notification) }
    end

    context "when the user has no notifications" do
      it { is_expected.not_to be_allowed_to(:read, Notification) }
    end

    it { is_expected.not_to be_allowed_to(:manage, Reservation) }
    it { is_expected.not_to be_allowed_to(:show_problems, Reservation) }
    it { is_expected.not_to be_allowed_to(:disputed, Order) }
    it { is_expected.not_to be_allowed_to(:manage, User) }

    context "when show_estimates_option is enabled", feature_setting: { show_estimates_option: true } do
      it_behaves_like "it does not have estimate abilities"
    end

    context "when show_estimates_option is disabled", feature_setting: { show_estimates_option: false } do
      it_behaves_like "it does not have estimate abilities"
    end
  end

  describe "user with granular permissions", feature_setting: { granular_permissions: true } do
    let(:user) { create(:user) }

    before do
      create(:facility_user_permission, user:, facility:, billing_send: true)
    end

    context "read-only facility access" do
      it_is_allowed_to([:list, :dashboard, :show], Facility)
      it_is_allowed_to([:administer, :index, :show], Order)
      it_is_allowed_to([:index, :show], OrderDetail)
      it_is_allowed_to([:administer, :index, :show, :timeline], Reservation)
      it_is_allowed_to(%i[administer index view_details schedule show], Product)
      it_is_allowed_to([:show, :index], PriceGroup)
      it_is_allowed_to([:index], StoredFile)
      it_is_allowed_to([:index, :cross_core_orders], Project)
      it { is_expected.to be_allowed_to(:administer, User) }
      it { is_expected.to be_allowed_to(:read, Schedule) }
      it { is_expected.to be_allowed_to(:read, ProductDisplayGroup) }
      it_is_not_allowed_to([:update], TrainingRequest)

      context "when accessing UsersController" do
        let(:stub_controller) { UsersController.new }

        it { is_expected.to be_allowed_to(:index, User) }
      end

      context "when accessing FacilityUsersController" do
        let(:stub_controller) { FacilityUsersController.new }

        it { is_expected.to be_allowed_to(:index, User) }
      end
    end

    context "write abilities are denied" do
      it_is_not_allowed_to([:create, :update, :batch_update], Order)
      it_is_not_allowed_to([:create, :update, :destroy], Reservation)
      it_is_not_allowed_to([:create, :update, :destroy], Product)
      it { is_expected.not_to be_allowed_to(:manage, OrderDetail) }
      it { is_expected.not_to be_allowed_to(:manage, FacilityUserPermission) }
      it { is_expected.not_to be_allowed_to(:edit, facility) }
      it { is_expected.not_to be_allowed_to(:act_as, facility) }
      it { is_expected.not_to be_allowed_to(:manage, FacilityAccount) }
      it { is_expected.not_to be_allowed_to(:manage, OrderStatus) }
      it { is_expected.not_to be_allowed_to(:create, PriceGroup) }
    end

    context "with billing_send" do
      it { is_expected.to be_allowed_to(:manage_billing, facility) }
    end

    context "with assign_permissions" do
      before do
        FacilityUserPermission.find_by(user:, facility:).update!(assign_permissions: true)
      end

      it { is_expected.to be_allowed_to(:manage, FacilityUserPermission) }
      it_is_allowed_to([:edit, :update], Facility)
      it { is_expected.to be_allowed_to(:manage, FacilityAccount) }
      it { is_expected.to be_allowed_to(:manage, PriceGroup) }
      it { is_expected.to be_allowed_to(:manage, PriceGroupProduct) }
      it { is_expected.to be_allowed_to(:manage, AccountPriceGroupMember) }
      it { is_expected.to be_allowed_to(:manage, UserPriceGroupMember) }
      it { is_expected.to be_allowed_to(:manage, OrderStatus) }

      # Should not grant broader facility abilities
      it { is_expected.not_to be_allowed_to(:act_as, facility) }
    end

    context "with only assign_permissions (no other flags)" do
      before do
        FacilityUserPermission.find_by(user:, facility:).update!(billing_send: false, assign_permissions: true)
      end

      it { is_expected.not_to be_allowed_to(:manage_billing, facility) }
      it { is_expected.not_to be_allowed_to(:manage, OrderDetail) }
    end

    context "with product_creation (implies product_edition)" do
      before do
        FacilityUserPermission.find_by(user:, facility:).update!(product_creation: true)
      end

      it_is_allowed_to(%i[new create update edit destroy], Product)
      it_is_allowed_to(%i[new create update edit destroy], BundleProduct)
      it { is_expected.to be_allowed_to(:manage, Schedule) }
      it { is_expected.to be_allowed_to(:manage, ScheduleRule) }
      it { is_expected.to be_allowed_to(:manage, StoredFile) }
      it { is_expected.to be_allowed_to(:manage, OfflineReservation) }
      it { is_expected.not_to be_allowed_to(:create_daily_booking, Product) }
      it { is_expected.to be_allowed_to(:update, TrainingRequest) }
    end

    context "with product_edition" do
      before do
        FacilityUserPermission.find_by(user:, facility:).update!(product_edition: true)
      end

      it_is_allowed_to([:update, :edit, :destroy], Product)
      it { is_expected.not_to be_allowed_to(:new, Product) }
      it { is_expected.not_to be_allowed_to(:create, Product) }
      it_is_allowed_to(%i[new create update edit destroy], BundleProduct)
      it { is_expected.to be_allowed_to(:manage, Schedule) }
      it { is_expected.to be_allowed_to(:manage, ScheduleRule) }
      it { is_expected.to be_allowed_to(:manage, StoredFile) }
      it { is_expected.to be_allowed_to(:manage, OfflineReservation) }
      it { is_expected.not_to be_allowed_to(:create_daily_booking, Product) }
      it { is_expected.to be_allowed_to(:update, TrainingRequest) }
    end

    context "with product_pricing" do
      before do
        FacilityUserPermission.find_by(user:, facility:).update!(product_pricing: true)
      end

      it { is_expected.to be_allowed_to(:manage, PriceGroup) }
      it { is_expected.to be_allowed_to(:manage, PriceGroupProduct) }
      it { is_expected.to be_allowed_to(:manage, PriceGroupDiscount) }
      it_is_allowed_to([:create, :update, :destroy], PricePolicy)
      it_is_allowed_to([:create, :update, :destroy], InstrumentPricePolicy)
      it_is_allowed_to([:create, :update, :destroy], ItemPricePolicy)
      it_is_allowed_to([:create, :update, :destroy], ServicePricePolicy)
    end

    context "with order_management" do
      before do
        FacilityUserPermission.find_by(user:, facility:).update!(order_management: true)
      end

      it_is_allowed_to([:update, :edit, :cancel, :mark_unrecoverable], OrderDetail)
      it_is_allowed_to(%i[administer assign_price_policies_to_problem_orders batch_update create index order_in_past send_receipt show tab_counts update], Order)
      it_is_allowed_to(%i[administer assign_price_policies_to_problem_orders batch_update cancel edit index show tab_counts timeline update], Reservation)
      it { is_expected.to be_allowed_to(:act_as, facility) }
      it { is_expected.to be_allowed_to(:read, Notification) }
      it { is_expected.to be_allowed_to(:transactions, facility) }
      it { is_expected.to be_allowed_to(:show_problems, Order) }
      it { is_expected.to be_allowed_to(:show_problems, Reservation) }
      it { is_expected.not_to be_allowed_to(:adjust_price, OrderDetail) }

      # Admin reservation actions belong to instrument_management, not order_management
      it_is_not_allowed_to([:create, :edit_admin, :update_admin], Reservation)
      it { is_expected.not_to be_allowed_to(:manage, OfflineReservation) }

      context "without billing_send" do
        before do
          FacilityUserPermission.find_by(user:, facility:).update!(billing_send: false, billing_journals: false)
        end

        it { is_expected.not_to be_allowed_to(:disputed_orders, facility) }
      end

      context "order form permissions" do
        let(:subject_resource) { build_stubbed(:order_detail, order: build_stubbed(:order, facility:)) }
        let(:other_order_detail) { build_stubbed(:order_detail, order: build_stubbed(:order, facility: create(:facility))) }

        [:order_file, :upload_order_file, :remove_order_file].each do |action|
          it "allows #{action} only within the facility" do
            expect(ability).to be_allowed_to(action, subject_resource)
            expect(ability).not_to be_allowed_to(action, other_order_detail)
          end
        end
      end

      context "cancellation permissions" do
        let(:subject_resource) { build_stubbed(:order_detail, order: build_stubbed(:order, facility:)) }
        let(:other_order_detail) { build_stubbed(:order_detail, order: build_stubbed(:order, facility: create(:facility))) }

        it "allows cancel only within the facility", :aggregate_failures do
          expect(ability).to be_allowed_to(:cancel, subject_resource)
          expect(ability).not_to be_allowed_to(:cancel, other_order_detail)
        end
      end

      context "cross-core order abilities" do
        let(:other_facility) { create(:setup_facility) }
        let(:other_facility_item) { create(:setup_item, facility: other_facility) }
        let(:cross_core_project) { create(:project, facility:) }
        let!(:cross_core_order) { create(:purchased_order, product: other_facility_item, account: create(:setup_account), cross_core_project:) }
        let(:cross_core_order_detail) { cross_core_order.order_details.first }

        context "when managing cross-core order details" do
          let(:subject_resource) { cross_core_order_detail }

          it_is_allowed_to(%i[add_accessories new show update cancel template_results], OrderDetail)

          %i[sample_results sample_results_zip template_results order_file upload_order_file remove_order_file].each do |action|
            it { is_expected.to be_allowed_to(action, cross_core_order_detail) }
          end

          it "does not allow cross-core actions outside the authorized project" do
            unrelated_detail = build_stubbed(:order_detail, order: build_stubbed(:order, facility: other_facility))

            %i[add_accessories new show update cancel sample_results sample_results_zip
               template_results order_file upload_order_file remove_order_file].each do |action|
              expect(ability).not_to be_allowed_to(action, unrelated_detail)
            end
          end
        end

        context "when managing cross-core reservations" do
          let(:other_facility_instrument) { create(:setup_instrument, facility: other_facility) }
          let!(:cross_core_instrument_order) { create(:purchased_order, product: other_facility_instrument, account: create(:setup_account), cross_core_project:) }
          let(:reservation) { create(:reservation, product: other_facility_instrument, order_detail: cross_core_instrument_order.order_details.first) }
          let(:subject_resource) { reservation }
          let(:stub_controller) { ReservationsController.new }

          it { is_expected.to be_allowed_to(:manage, Reservation) }
        end

        context "when destroying cross-core order details" do
          let(:stub_controller) { FacilityOrderDetailsController.new }
          let(:subject_resource) { facility }

          it "allows destroying the cross-core order detail" do
            expect(ability).to be_allowed_to(:destroy, cross_core_order_detail)
          end
        end

        context "when searching accounts for cross-core orders" do
          let(:stub_controller) { FacilityAccountsController.new }

          it { is_expected.to be_allowed_to(:accounts_available_for_order, Account) }
        end

        context "when browsing products for cross-core ordering" do
          let(:stub_controller) { ProductsController.new }

          it { is_expected.to be_allowed_to(:available_for_cross_core_ordering, Product) }
        end

        context "without order_management at the project facility" do
          let(:third_facility) { create(:setup_facility) }
          let(:third_facility_project) { create(:project, facility: third_facility) }
          let(:third_facility_item) { create(:setup_item, facility: third_facility) }
          let!(:unrelated_cross_core_order) { create(:purchased_order, product: third_facility_item, account: create(:setup_account), cross_core_project: third_facility_project) }
          let(:unrelated_order_detail) { unrelated_cross_core_order.order_details.first }
          let(:subject_resource) { unrelated_order_detail }

          # Must test against instances (not OrderDetail class) because all_role_abilities
          # grants conditional abilities (order: { user_id: user.id }) that CanCanCan
          # cannot evaluate against the class.
          it "does not allow cross-core actions on the order detail" do
            %i[add_accessories new update cancel template_results order_file upload_order_file remove_order_file].each do |action|
              expect(ability).not_to be_allowed_to(action, unrelated_order_detail)
            end
          end
        end
      end
    end

    context "with price_adjustment" do
      before do
        FacilityUserPermission.find_by(user:, facility:).update!(price_adjustment: true, billing_send: false)
      end

      it { is_expected.to be_allowed_to(:adjust_price, OrderDetail) }
      it { is_expected.to be_allowed_to(:transactions, facility) }
      it_is_allowed_to([:show, :orders], User)
      it { is_expected.not_to be_allowed_to(:update, OrderDetail) }
      it { is_expected.not_to be_allowed_to(:edit, OrderDetail) }
      it { is_expected.not_to be_allowed_to(:mark_unrecoverable, OrderDetail) }
      it { is_expected.not_to be_allowed_to(:act_as, facility) }
      it { is_expected.not_to be_allowed_to(:manage_billing, facility) }
      it_is_not_allowed_to([:create, :update, :batch_update], Order)
    end

    context "with both order_management and price_adjustment" do
      before do
        FacilityUserPermission.find_by(user:, facility:).update!(order_management: true, price_adjustment: true)
      end

      it_is_allowed_to([:update, :edit, :mark_unrecoverable, :adjust_price], OrderDetail)
      it { is_expected.to be_allowed_to(:act_as, facility) }
    end

    context "with billing_journals" do
      before do
        FacilityUserPermission.find_by(user:, facility:).update!(billing_journals: true)
      end

      it { is_expected.to be_allowed_to(:manage_billing, facility) }
      it_is_allowed_to(:manage, Journal)
      it_is_allowed_to(:manage, Statement)
      it_is_allowed_to(:manage, OrderDetail)
      it_is_allowed_to([:send_receipt, :show], Order)
      it_is_allowed_to(%i[accounts index orders show administer], User)
      it { is_expected.to be_allowed_to(:manage, AccountUser) }

      %i[disputed_orders movable_transactions transactions reassign_chart_strings confirm_transactions move_transactions].each do |action|
        it { is_expected.to be_allowed_to(action, facility) }
      end
    end

    context "without billing_journals" do
      it { is_expected.not_to be_allowed_to(:manage, Journal) }
      it { is_expected.not_to be_allowed_to(:manage, Statement) }
    end

    context "with instrument_management" do
      before do
        FacilityUserPermission.find_by(user:, facility:).update!(instrument_management: true)
      end

      it_is_allowed_to(%i[bring_online create edit new update], OfflineReservation)
      it { is_expected.to be_allowed_to(:switch, Instrument) }
      it_is_allowed_to(%i[create edit_admin update_admin timeline index show], Reservation)
      it { is_expected.to be_allowed_to(:read, ProductAccessory) }
      it { is_expected.to be_allowed_to(:manage, ProductNotification, facility_id: facility.id) }

      it_behaves_like "it can destroy admistrative reservations"

      it { is_expected.not_to be_allowed_to(:manage, OrderDetail) }
      it { is_expected.not_to be_allowed_to(:act_as, facility) }
      it { is_expected.not_to be_allowed_to(:adjust_price, OrderDetail) }

      context "when managing reservations" do
        let(:subject_resource) { create(:reservation, product: instrument) }

        it { is_expected.to be_allowed_to(:read, ProductAccessory) }
        it { is_expected.to be_allowed_to(:manage, Reservation) }
      end
    end

    context "with both order_management and instrument_management" do
      before do
        FacilityUserPermission.find_by(user:, facility:).update!(order_management: true, instrument_management: true)
      end

      it_is_allowed_to(%i[bring_online create edit new update], OfflineReservation)
      it_is_allowed_to([:update, :edit, :cancel, :mark_unrecoverable], OrderDetail)
      it { is_expected.to be_allowed_to(:act_as, facility) }
      it { is_expected.to be_allowed_to(:switch, Instrument) }
    end

    context "with account management" do
      before do
        user.facility_user_permissions.where(facility:).update_all(account_management: true)
      end

      it_is_allowed_to([:manage], Account)
      it_is_allowed_to([:manage], AccountUser)
    end

    context "with reporting access" do
      before do
        user.facility_user_permissions.where(facility:).update(reporting: true)
      end

      it_is_allowed_to([:manage], Reports::ReportsController)
    end

    context "with user_management" do
      before do
        FacilityUserPermission.find_by(user:, facility:).update!(user_management: true)
      end

      it { is_expected.to be_allowed_to(:manage_users, facility) }

      it "does not allow switch_to (that is order_management's responsibility)" do
        expect(ability).not_to be_allowed_to(:switch_to, create(:user))
      end

      context "when accessing FacilityUsersController" do
        let(:stub_controller) { FacilityUsersController.new }

        it { is_expected.to be_allowed_to(:manage, User) }
      end

      context "when accessing UsersController" do
        let(:stub_controller) { UsersController.new }

        it_is_allowed_to(%i[read create new new_external search
                            access_list access_list_approvals edit update
                            unexpire orders accounts], User)
      end

      [
        UserAccountsController,
        FacilityUserReservationsController,
        UserFileUploadsController,
        UserResearchSafetyCertificationsController,
      ].each do |controller_class|
        context "when accessing #{controller_class}" do
          let(:stub_controller) { controller_class.new }

          it { is_expected.to be_allowed_to(:access_list, User) }
          it { is_expected.not_to be_allowed_to(:access_list_approvals, User) }
        end
      end

      it { is_expected.not_to be_allowed_to(:manage, FacilityUserPermission) }
      it { is_expected.not_to be_allowed_to(:edit, facility) }
      it { is_expected.not_to be_allowed_to(:act_as, facility) }
      it_is_not_allowed_to([:manage], Product)
      it_is_not_allowed_to([:manage], OrderDetail)
    end

    context "with project_management" do
      before do
        user.facility_user_permissions.where(facility:).update!(project_management: true)
      end

      it_is_allowed_to([:create, :new, :cross_core_orders], Project)

      context "when authorizing against a Project instance" do
        let(:project) { create(:project, facility:) }
        let(:subject_resource) { project }

        it_is_allowed_to([:show, :edit, :update], Project)
      end
    end

    context "without project_management" do
      it { is_expected.not_to be_allowed_to(:create, Project) }
      it { is_expected.not_to be_allowed_to(:update, Project) }

      context "when authorizing against a Project instance" do
        let(:project) { create(:project, facility:) }
        let(:subject_resource) { project }

        it { is_expected.not_to be_allowed_to(:show, project) }
        it { is_expected.not_to be_allowed_to(:edit, project) }
        it { is_expected.not_to be_allowed_to(:update, project) }
      end
    end

    context "with quoting access" do
      before do
        user.facility_user_permissions.where(facility:).update(quoting: true)
      end

      context "when show_estimates_option is enabled", feature_setting: { show_estimates_option: true } do
        it_behaves_like "it has estimate abilities"
      end

      context "when show_estimates_option is disabled", feature_setting: { show_estimates_option: false } do
        it_behaves_like "it does not have estimate abilities"
      end
    end

    context "with bulk_email" do
      before do
        user.facility_user_permissions.where(facility:).update(bulk_email: true)
      end

      it { is_expected.to be_allowed_to(:send_bulk_emails, facility) }
    end

    context "with only read_access (no other flags)" do
      before do
        FacilityUserPermission.find_by(user:, facility:).update!(billing_send: false, read_access: true)
      end

      it_is_allowed_to([:list, :dashboard, :show], Facility)
      it_is_allowed_to([:administer, :index, :show, :tab_counts], Order)
      it_is_allowed_to([:index, :show], OrderDetail)
      it_is_allowed_to(%i[administer index show timeline tab_counts], Reservation)
      it_is_allowed_to(%i[administer index view_details schedule show], Product)
      it_is_allowed_to([:index], Project)
      it_is_allowed_to(:read, PriceGroupProduct)
      it_is_allowed_to(:index, StoredFile)
      it_is_allowed_to(:product_survey, StoredFile)

      context "when downloading order files" do
        let(:subject_resource) { build_stubbed(:order_detail, order: build_stubbed(:order, facility:)) }

        [:sample_results, :sample_results_zip, :template_results].each do |action|
          it { is_expected.to be_allowed_to(action, subject_resource) }
        end

        context "from another facility" do
          let(:other_order_detail) { build_stubbed(:order_detail, order: build_stubbed(:order, facility: create(:facility))) }

          [:sample_results, :sample_results_zip, :template_results].each do |action|
            it { is_expected.not_to be_allowed_to(action, other_order_detail) }
          end
        end
      end

      it_is_not_allowed_to([:manage], Journal)
      it_is_not_allowed_to([:manage], Statement)
      it_is_not_allowed_to([:manage], FacilityUserPermission)
      it_is_not_allowed_to([:manage, :adjust_price, :cancel], OrderDetail)
      it_is_not_allowed_to([:manage], Product)
      it_is_not_allowed_to([:manage], OfflineReservation)
      it_is_not_allowed_to([:manage], Account)
      it_is_not_allowed_to([:manage], AccountUser)
      it_is_not_allowed_to([:manage], Reports::ReportsController)

      context "with show_estimates_option enabled", feature_setting: { show_estimates_option: true } do
        it_behaves_like "it does not have estimate abilities"
      end

      it { is_expected.not_to be_allowed_to(:manage_billing, facility) }
      it { is_expected.not_to be_allowed_to(:edit, facility) }
      it { is_expected.not_to be_allowed_to(:act_as, facility) }
      it { is_expected.not_to be_allowed_to(:send_bulk_emails, facility) }
    end
  end

  describe "account administrator" do
    let(:user) { create(:user) }
    let(:account) { create(:setup_account, owner: user) }

    context "managing accounts" do
      let(:subject_resource) { account }

      it_is_allowed_to([:manage], Account)
      it_is_allowed_to([:manage], AccountUser)
      it_is_allowed_to %i[show suspend unsuspend user_search user_accounts statements show_statement index], Statement
    end

    context "when managing order details of own account" do
      let(:order) { build_stubbed(:order, facility:, user: build_stubbed(:user)) }
      let(:subject_resource) { build_stubbed(:order_detail, order:, account:) }
      let(:other_detail) { build_stubbed(:order_detail, order:, account: build_stubbed(:account)) }

      it_is_allowed_to([:show, :update, :dispute], OrderDetail)

      [:sample_results, :sample_results_zip, :template_results].each do |action|
        it "allows #{action} only for the administered account" do
          expect(ability).to be_allowed_to(action, subject_resource)
          expect(ability).not_to be_allowed_to(action, other_detail)
        end
      end

      context "as a business administrator" do
        let(:account) { create(:setup_account) }

        before { create(:account_user, :business_administrator, account:, user:) }

        it "allows account file downloads" do
          [:sample_results, :sample_results_zip, :template_results].each do |action|
            expect(ability).to be_allowed_to(action, subject_resource)
          end
        end
      end

      context "as a purchaser" do
        let(:account) { create(:setup_account) }

        before { create(:account_user, :purchaser, account:, user:) }

        it "does not allow downloading another user's order files" do
          [:sample_results, :sample_results_zip, :template_results].each do |action|
            expect(ability).not_to be_allowed_to(action, subject_resource)
          end
        end
      end
    end
  end
end
