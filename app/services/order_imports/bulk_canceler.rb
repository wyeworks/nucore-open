# frozen_string_literal: true

module OrderImports
  class BulkCanceler
    class CancelError < StandardError; end

    attr_reader :order_import, :user, :errors, :canceled_count

    def initialize(order_import, user)
      @order_import = order_import
      @user = user
      @errors = []
      @canceled_count = 0
    end

    def cancel_all
      return false unless valid?

      OrderDetail.transaction do
        cancelable_order_details.each { |order_detail| cancel(order_detail) }
        order_import.update!(canceled_at: Time.current, canceled_by: user)
        LogEvent.log(order_import, :bulk_canceled, user, metadata: { canceled_count: })
      end

      true
    rescue CancelError, ActiveRecord::RecordInvalid => e
      @canceled_count = 0
      errors << I18n.t("services.order_imports.bulk_canceler.errors.failed", error: e.message)
      false
    end

    def reconciled_order_details
      order_import.order_details.where(state: "reconciled")
    end

    def cancelable_order_details
      order_import.order_details.where.not(state: %w[canceled reconciled]).includes(:order, :journal, :statement, :journal_rows).order(:id)
    end

    def canceled_reason
      I18n.t("services.order_imports.bulk_canceler.canceled_reason", id: order_import.id)
    end

    private

    def valid?
      if order_import.canceled?
        errors << I18n.t("services.order_imports.bulk_canceler.errors.already_canceled")
      elsif order_import.order_details.none?
        errors << I18n.t("services.order_imports.bulk_canceler.errors.no_order_details")
      elsif reconciled_order_details.exists?
        errors << I18n.t("services.order_imports.bulk_canceler.errors.reconciled", count: reconciled_order_details.count)
      end

      errors.empty?
    end

    def cancel(order_detail)
      if order_detail.journal_id.present?
        OrderDetailJournalRemover.remove_from_journal(order_detail)
        order_detail.journal_rows.reset
      end
      order_detail.canceled_reason = canceled_reason
      order_detail.update_order_status!(user, OrderStatus.canceled, admin: true)
      @canceled_count += 1
    rescue AASM::InvalidTransition, ActiveRecord::RecordInvalid, ActiveRecord::RecordNotSaved => e
      raise CancelError, "#{order_detail}: #{e.message}"
    end
  end
end
