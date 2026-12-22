# frozen_string_literal: true

module Reports
  class FacilityStaffRolesReport
    include Reports::CsvExporter

    StaffMember = Struct.new(:facility, :user, :roles, :permission, keyword_init: true)

    def default_report_hash
      hash = {
        facility: ->(member) { member.facility.name },
        abbreviation: ->(member) { member.facility.abbreviation },
        name: ->(member) { member.user.full_name },
        username: ->(member) { member.user.username },
        email: ->(member) { member.user.email },
        role: ->(member) { member.roles.join(", ").presence },
      }
      hash[:permissions] = ->(member) { permission_names(member.permission).join(", ").presence } if granular_permissions_enabled?
      hash
    end

    def report_data_query
      roles = facility_roles.group_by { |user_role| [user_role.facility, user_role.user] }
      permissions = granular_permissions.index_by { |permission| [permission.facility, permission.user] }

      members = (roles.keys | permissions.keys).map do |facility, user|
        StaffMember.new(
          facility:,
          user:,
          roles: roles.fetch([facility, user], []).map(&:role).sort,
          permission: permissions[[facility, user]],
        )
      end

      members.sort_by { |member| sort_key(member) }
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

    private

    def facility_roles
      UserRole.where(role: UserRole.facility_roles)
              .joins(:facility, :user)
              .includes(:facility, :user)
    end

    def granular_permissions
      return [] unless granular_permissions_enabled?

      FacilityUserPermission.joins(:facility, :user)
                            .includes(:facility, :user)
                            .reject(&:no_permissions?)
    end

    def granular_permissions_enabled?
      SettingsHelper.feature_on?(:granular_permissions)
    end

    def permission_names(permission)
      return [] unless permission

      permission.active_permissions.map { |name| FacilityUserPermission.human_attribute_name(name) }
    end

    def sort_key(member)
      [member.facility.name, member.user.last_name, member.user.first_name].map { |value| value.to_s.downcase }
    end
  end
end
