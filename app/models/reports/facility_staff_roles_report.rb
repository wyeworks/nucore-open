# frozen_string_literal: true

module Reports
  class FacilityStaffRolesReport
    include Reports::CsvExporter

    def default_report_hash
      {
        facility: ->(user_role) { user_role.facility.name },
        abbreviation: ->(user_role) { user_role.facility.abbreviation },
        name: ->(user_role) { user_role.user.full_name },
        username: ->(user_role) { user_role.user.username },
        email: ->(user_role) { user_role.user.email },
        role: :role,
      }
    end

    def report_data_query
      UserRole.where(role: UserRole.facility_roles)
              .joins(:facility, :user)
              .includes(:facility, :user)
              .order("facilities.name", "users.last_name", "users.first_name", "user_roles.role")
    end

    def filename
      "facility_staff_roles.csv"
    end

    def description
      text(".subject")
    end

    protected

    def translation_scope
      "reports.facility_staff_roles"
    end
  end
end
