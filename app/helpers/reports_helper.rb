# frozen_string_literal: true

module ReportsHelper
  include DateHelper

  FISCAL_YEARS_BACK = 5

  def current_fiscal_year
    SettingsHelper.fiscal_year_end.year
  end

  def fiscal_year_options
    ((current_fiscal_year - FISCAL_YEARS_BACK)..(current_fiscal_year + 1)).to_a.reverse
  end

  def admin_report_name(report)
    key = "views.reports.admin_reports.reports.#{report.key}"
    return report.key.titleize unless I18n.exists?(key)

    text(key, scope: nil)
  end

  def to_hours(minutes, precision = 2)
    (minutes / 60.0).round(precision)
  end

  def to_percent(decimal)
    (decimal * 100).round(1)
  end

  def format_percent(percent)
    "#{percent}%"
  end

  def report_attributes(*records)
    combine_attributes(*records) do |ar|
      order_and_filter_attributes(ar).collect { |attr| ActiveSupport::Inflector.humanize(attr[0]) }
    end
  end

  def report_attribute_values(*records)
    combine_attributes(*records) do |ar|
      order_and_filter_attributes(ar).pluck(1)
    end
  end

  private

  def combine_attributes(*records)
    attrs = []
    records.each { |ar| attrs += yield(ar) }
    attrs
  end

  def order_and_filter_attributes(ar)
    attrs = ar.attributes.to_a
    attrs.delete_if { |ray| ray[0] =~ /._id$|^id$|^updated_at$|^created_at$|._by$/ }
    attrs.sort_by { |a| a[0] }
  end
end
