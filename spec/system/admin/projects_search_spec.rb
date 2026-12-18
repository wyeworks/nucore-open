# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Projects search" do
  # Defined in spec/support/contexts/cross_core_context.rb
  include_context "cross core orders"

  let!(:active_project) { create(:project, facility:) }
  let!(:inactive_project) { create(:project, :inactive, facility:) }

  before do
    login_as facility_administrator

    active_project_order = create(:purchased_order, product: item, account: accounts.first)
    active_project_order.order_details.first.update(project: active_project)

    inactive_project_order = create(:purchased_order, product: item, account: accounts.first)
    inactive_project_order.order_details.first.update(project: inactive_project)

    visit facility_projects_path(facility)
  end

  context "by default" do
    it "shows only non cross core active projects for current facility" do
      expect(page).not_to have_content(cross_core_project.name)
      expect(page).not_to have_content(cross_core_project2.name)
      expect(page).not_to have_content(cross_core_project3.name)

      expect(page).to have_content(active_project.name)
      expect(page).not_to have_content(inactive_project.name)
    end

    it "user can navigate to project show" do
      click_link active_project.name
      expect(page).to have_current_path(facility_project_path(facility, active_project))
      expect(page).to have_content(active_project.name)
    end
  end

  context "when Active and Cross Core are selected" do
    before do
      select "Active", from: "Active/Inactive"
      select "Yes", from: "Cross Core"
      click_button "Filter"
    end

    it "shows only cross core active projects for current facility" do
      expect(page).to have_content(cross_core_project.name)
      expect(page).to have_content(cross_core_project2.name)

      expect(page).not_to have_content(cross_core_project3.name)

      expect(page).not_to have_content(active_project.name)
      expect(page).not_to have_content(inactive_project.name)
    end

    it "user can navigate to cross core project show (originated in current facility)" do
      click_link cross_core_project.name
      expect(page).to have_current_path(facility_project_path(facility, cross_core_project))
      expect(page).to have_content(cross_core_project.name)
    end

    it "user can navigate to cross core project show (originated in another facility)" do
      click_link cross_core_project2.name
      expect(page).to have_current_path(facility_project_path(facility, cross_core_project2))
      expect(page).to have_content(cross_core_project2.name)
    end
  end

  context "when Inactive and Cross Core are selected" do
    before do
      select "Inactive", from: "Active/Inactive"
      select "Yes", from: "Cross Core"
      click_button "Filter"
    end

    it "shows only cross core inactive projects for current facility" do
      expect(page).not_to have_content(cross_core_project.name)
      expect(page).not_to have_content(cross_core_project2.name)
      expect(page).not_to have_content(cross_core_project3.name)

      expect(page).not_to have_content(active_project.name)
      expect(page).not_to have_content(inactive_project.name)

      expect(page).to have_content("No projects found")
    end
  end

  context "when Inactive and non Cross Core are selected" do
    before do
      select "Inactive", from: "Active/Inactive"
      select "No", from: "Cross Core"
      click_button "Filter"
    end

    it "shows only non cross core inactive projects for current facility" do
      expect(page).not_to have_content(cross_core_project.name)
      expect(page).not_to have_content(cross_core_project2.name)
      expect(page).not_to have_content(cross_core_project3.name)

      expect(page).not_to have_content(active_project.name)
      expect(page).to have_content(inactive_project.name)
    end
  end

  context "when the user cannot see project details" do
    let(:read_access_user) { create(:user) }

    before do
      create(:facility_user_permission, user: read_access_user, facility:)
      login_as read_access_user
      visit facility_projects_path(facility)
    end

    it "shows the project name without a link" do
      expect(page).to have_content(active_project.name)
      expect(page).not_to have_link(active_project.name)
    end
  end

  context "when the user has project management" do
    let(:project_manager) { create(:user) }

    before do
      create(:facility_user_permission, user: project_manager, facility:, project_management: true)
    end

    it "links to cross core projects from facilities where the user can manage projects" do
      create(:facility_user_permission, user: project_manager, facility: facility2, project_management: true)
      login_as project_manager
      visit facility_projects_path(facility)
      select "Yes", from: "Cross Core"
      click_button "Filter"

      expect(page).to have_link(cross_core_project2.name, href: facility_project_path(facility, cross_core_project2))
    end

    it "does not link to cross core projects from facilities where the user cannot manage projects" do
      login_as project_manager
      visit facility_projects_path(facility)
      select "Yes", from: "Cross Core"
      click_button "Filter"

      expect(page).to have_link(cross_core_project.name)
      expect(page).to have_content(cross_core_project2.name)
      expect(page).not_to have_link(cross_core_project2.name)
    end
  end
end
