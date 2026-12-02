# frozen_string_literal: true

require "csv"

class OrderImport < ApplicationRecord
  belongs_to :facility, optional: true
  belongs_to :upload_file, class_name: "StoredFile", dependent: :destroy, optional: false
  belongs_to :error_file, class_name: "StoredFile", dependent: :destroy, optional: true
  belongs_to :creator, class_name: "User", foreign_key: :created_by
  belongs_to :canceled_by, class_name: "User", optional: true
  has_many :order_details, dependent: :nullify

  validates :upload_file, :created_by, presence: true
  attr_accessor :error_report

  delegate :download_url, to: :error_file, prefix: true, allow_nil: true

  def fetch_or_create_order!(row_importer)
    order_cache[row_importer.order_key] || create_order_from_imported_row!(row_importer)
  end

  #
  # Process each line of CSV file in #upload_file.
  #
  # if fail_on_error
  #   If an error is encountered create the exact
  #   same CSV with the error annotated in a new error column.
  #   Save error file to #error_file.
  # else
  #   Save all valid orders and keep track of any failures.
  #   At end of processing create a #error_file out of the failures.
  #   Include each failed line with the error annotated in a new error column.
  # end
  #
  # Be sure to honor #send_receipts
  #

  def process_upload!
    imported = false

    transaction do
      if persisted?
        self.class.where(id:).lock.load
        reload
      end
      next if processed?

      import_upload
      imported = true
    end

    send_notifications(orders_to_notify) if imported
    imported
  end

  def result
    @result ||= Result.new
  end

  def error_file_content
    error_file.try(:read_attached_file)
  end

  def error_file_present?
    error_file_id.present?
  end

  def processed?
    processed_at.present?
  end

  def canceled?
    canceled_at.present?
  end

  def error_mode?
    @in_error_mode
  end

  def to_s
    upload_file.name
  end

  private

  def create_order_from_imported_row!(row_importer)
    Order.create!(
      facility:,
      account: row_importer.account,
      user: row_importer.user,
      created_by_user: creator,
      order_import_id: id,
    )
  end

  def discard_error_report
    self.error_file = nil
    self.error_report = nil
  end

  def import_upload
    init_error_report

    if fail_on_error?
      handle_save_nothing_on_error
    else
      handle_save_clean_orders
    end

    store_error_report if result.failed?
    self.processed_at = Time.zone.now
    save!
  end

  def handle_save_clean_orders # TODO: refactor and rename
    rows_by_order_key.each do |order_key, rows|
      reset_error_mode
      processed_rows = []

      # one savepoint per order_key (per order effectively)
      Order.transaction(requires_new: true) do
        processed_rows += rows.map { |row| process_row(row).to_csv }

        if error_mode?
          self.error_report += processed_rows.join("")
          result.failures += rows.length
          raise ActiveRecord::Rollback
        else
          result.successes += rows.length
          # don't write anything from this order to the error_report
        end
      end

      orders_to_notify << order_cache[order_key] if !error_mode? && send_receipts?
    end
  end

  def handle_save_nothing_on_error # TODO: refactor and rename
    Order.transaction(requires_new: true) do
      begin
        csv.each do |row|
          row_importer = import_row(row)
          self.error_report += row_importer.row_with_errors.to_csv

          if row_importer.errors?
            result.failures += 1
          else
            result.successes += 1
          end
        end
      rescue => e
        set_error_mode
        result.failures += 1
        self.error_report += "Unable to open CSV File: #{e.message}"
      end

      raise ActiveRecord::Rollback if result.failed?
    end

    return unless result.succeeded?

    orders_to_notify.concat(processed_orders.to_a) if send_receipts?
    discard_error_report
  end

  def import_row(row) # TODO: refactor
    begin
      row_importer = OrderRowImporter.new(row, self)
      row_importer.import
    rescue => e
      ActiveSupport::Notifications.instrument("background_error",
                                              exception: e, information: "Failed to bulk import: #{upload_file_path}")
      row_importer.add_error("Failed to import row")
    end
    if row_importer.errors?
      set_error_mode
    else
      order_cache[row_importer.order_key] = row_importer.order_id
    end
    row_importer
  end

  def init_error_report
    self.error_report = OrderRowImporter.headers_to_s + "\n"
  end

  def order_cache
    @order_cache ||= OrderCache.new
  end

  def orders_to_notify
    @orders_to_notify ||= []
  end

  def process_row(row)
    row_importer = import_row(row)
    @in_error_mode ? row_importer.row_with_errors : row
  end

  def processed_orders
    order_cache.fetch_all_orders
  end

  def reset_error_mode
    @in_error_mode = false
  end

  def rows_by_order_key # TODO: refactor
    rows = Hash.new { |hash, key| hash[key] = [] }
    csv.each do |row|
      order_key = OrderRowImporter.order_key_for_row(row)
      rows[order_key] << row
    end
    rows
  end

  def send_notifications(orders)
    orders.each do |order|
      PurchaseNotifier.order_receipt(user: order.user, order:).deliver_later
    end
  end

  def set_error_mode
    @in_error_mode = true
  end

  def store_error_report
    io = StringIO.new(error_report)

    self.error_file = StoredFile.new(
      name: "error_report.csv",
      file_content_type: "text/csv",
      file_type: "import_error",
      created_by: creator.id,
    )

    if SettingsHelper.feature_on?(:active_storage)
      error_file.file.attach(
        io:,
        filename: "error_report.csv",
        content_type: "text/csv",
      )
    else
      error_file.file = io
      error_file.update_filename("error_report.csv")
    end

    error_file.save!
  end

  def upload_file_path
    @upload_file_path ||= upload_file.file_path
  end

  def csv
    @csv ||= CSV.parse(upload_file.read_attached_file, headers: true, skip_blanks: true)
  end

  class Result
    attr_accessor :successes, :failures

    def initialize(successes: 0, failures: 0)
      self.successes = successes
      self.failures = failures
    end

    def failed?
      failures > 0
    end

    def succeeded?
      failures == 0 && successes > 0
    end

    def blank?
      successes == 0 && failures == 0
    end

    def to_h
      { successes:, failures: }
    end
  end

  class OrderCache
    def initialize
      @orders = {}
    end

    delegate :[]=, to: :@orders

    def [](order_key)
      Order.find(@orders[order_key]) if @orders[order_key].present?
    end

    def fetch_all_orders
      Order.where(id: @orders.values)
    end
  end
end
