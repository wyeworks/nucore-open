# frozen_string_literal: true

class MergedCrossCoreOrderPurchaser
  attr_reader :order

  def initialize(order)
    @order = order
  end

  def purchase!
    return unless order.order_details.one? && order.cross_core_project.present?

    raise NUCore::PurchaseException, validation_error unless order.validate_order!

    order_purchaser.purchase_cross_core!

    raise NUCore::PurchaseException, order_purchaser.errors.to_sentence unless order_purchaser.success?
  end

  private

  def validation_error
    order_detail_errors = order.order_details.filter_map(&:validate_for_purchase).uniq
    return order_detail_errors.to_sentence if order_detail_errors.any?

    I18n.t("services.merged_cross_core_order_purchaser.invalid_payment_source")
  end

  def order_purchaser
    @order_purchaser ||= OrderPurchaser.new(
      order:,
      acting_as: order.user,
      order_in_past: nil,
      params: ActionController::Parameters.new({}),
      user: order.created_by,
    )
  end
end
