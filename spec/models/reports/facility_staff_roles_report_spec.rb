# frozen_string_literal: true

require "rails_helper"

RSpec.describe Reports::FacilityStaffRolesReport do
  subject(:report) { described_class.new }

  let(:facility_a) { create(:facility, name: "A Facility", abbreviation: "AF") }
  let(:facility_b) { create(:facility, name: "B Facility", abbreviation: "BF") }
  let!(:director) { create(:user, :facility_director, facility: facility_b, first_name: "Dana", last_name: "Director") }
  let!(:staff) { create(:user, :staff, facility: facility_a, first_name: "Sam", last_name: "Staff") }
  let!(:senior_staff) { create(:user, :senior_staff, facility: facility_a, first_name: "Avery", last_name: "Senior") }

  before do
    create(:user, :administrator)
    create(:user, :staff, facility: facility_a).user_roles.destroy_all
  end

  it "has a header and one line per facility role, excluding global and removed roles" do
    expect(report.to_csv.split("\n").length).to eq(4)
  end

  it "populates the report ordered by facility and staff name" do
    expect(report).to have_column_values(
      "Facility Name" => ["A Facility", "A Facility", "B Facility"],
      "Facility Abbreviation" => %w[AF AF BF],
      "Staff Name" => [senior_staff.full_name, staff.full_name, director.full_name],
      "Username" => [senior_staff.username, staff.username, director.username],
      "Email Address" => [senior_staff.email, staff.email, director.email],
      "Facility Role" => [UserRole::FACILITY_SENIOR_STAFF, UserRole::FACILITY_STAFF, UserRole::FACILITY_DIRECTOR],
    )
  end

  it "lists a user once per facility role" do
    UserRole.create!(user: staff, facility: facility_b, role: UserRole::FACILITY_BILLING_ADMINISTRATOR)

    expect(report).to have_column_values(
      "Username" => [senior_staff.username, staff.username, director.username, staff.username],
      "Facility Role" => [
        UserRole::FACILITY_SENIOR_STAFF,
        UserRole::FACILITY_STAFF,
        UserRole::FACILITY_DIRECTOR,
        UserRole::FACILITY_BILLING_ADMINISTRATOR,
      ],
    )
  end

  it "has the email attributes" do
    expect(report).to have_attributes(
      filename: "facility_staff_roles.csv",
      description: "#{I18n.t('app_name')} All Staff from All Facilities Export",
      text_content: "Your export is ready. Please see the attached file.",
    )
  end
end
