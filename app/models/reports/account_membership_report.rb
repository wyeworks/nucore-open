# frozen_string_literal: true

module Reports
  class AccountMembershipReport
    include Reports::CsvExporter

    def default_report_hash
      {
        username: ->(account_user) { account_user.user.username },
        account_number: ->(account_user) { account_user.account.account_number },
        account_url: ->(account_user) { account_path(account_user.account) },
        description: ->(account_user) { account_user.account.description },
        type: ->(account_user) { account_user.account.type_string },
        expiration: ->(account_user) { formatted_date(account_user.account.expires_at) },
        suspended: ->(account_user) { formatted_date(account_user.account.suspended_at) },
        deleted: ->(account_user) { formatted_date(account_user.deleted_at) },
        account_role: :user_role,
        facilities: ->(account_user) { account_user.account.facilities.map(&:name).join(";") },
        full_name: ->(account_user) { account_user.user.full_name },
        email: ->(account_user) { account_user.user.email },
      }
    end

    def report_data_query
      AccountUser.includes(:user, account: :facilities).order(:id)
    end

    def filename
      "account_member_data.csv"
    end

    def description
      text(".subject")
    end

    protected

    def translation_scope
      "reports.account_membership"
    end

    private

    def formatted_date(date)
      date.present? ? human_date(date) : ""
    end

    def account_path(account)
      facility = account.global? ? Facility.cross_facility : account.facilities.first
      return if facility.nil?

      Rails.application.routes.url_helpers.facility_account_path(facility, account)
    end
  end
end
