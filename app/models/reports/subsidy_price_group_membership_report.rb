# frozen_string_literal: true

module Reports
  class SubsidyPriceGroupMembershipReport
    include Reports::CsvExporter

    def default_report_hash
      {
        price_group: ->(member) { member.price_group.name },
        facility: ->(member) { facility_name(member.price_group) },
        member_type: ->(member) { member_type(member) },
        full_name: ->(member) { user_for(member)&.full_name },
        username: ->(member) { user_for(member)&.username },
        email: ->(member) { user_for(member)&.email },
        account_number: ->(member) { account_for(member)&.account_number },
        account_description: ->(member) { account_for(member)&.description },
        account_owner: ->(member) { account_for(member)&.owner_user_name },
      }
    end

    def report_data_query
      members = PriceGroupMember
                .where(price_group: PriceGroup.subsidies.visible.for_pricing.reorder(nil))
                .joins(:price_group)
                .includes(price_group: :facility)
                .order("price_groups.name", "price_groups.id", type: :desc, id: :asc)
                .to_a

      preload(members.grep(UserPriceGroupMember), :user)
      preload(members.grep(AccountPriceGroupMember), account: :owner_user)
      members
    end

    def filename
      "subsidy_price_group_members.csv"
    end

    def description
      text(".subject")
    end

    protected

    def translation_scope
      "reports.subsidy_price_group_membership"
    end

    private

    def preload(records, associations)
      ActiveRecord::Associations::Preloader.new(records:, associations:).call
    end

    def facility_name(price_group)
      price_group.facility&.name || text(".global")
    end

    def member_type(member)
      member.is_a?(AccountPriceGroupMember) ? Account.model_name.human : User.model_name.human
    end

    def user_for(member)
      member.user if member.is_a?(UserPriceGroupMember)
    end

    def account_for(member)
      member.account if member.is_a?(AccountPriceGroupMember)
    end
  end
end
