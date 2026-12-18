# frozen_string_literal: true

class OrderDetailsController < ApplicationController
  customer_tab  :all

  before_action :check_acting_as
  before_action :init_order_detail
  before_action :set_active_tab
  before_action :prevent_edit_based_on_state, only: [:edit, :update]
  authorize_resource

  # GET /orders/:order_id/order_details/:id
  def show
  end

  # GET /orders/:order_id/order_details/:id
  def edit
    @accounts = AvailableAccountsFinder.new(@order_detail.user, @order_detail.facility, current: @order_detail.account, current_user: acting_user)
  end

  # Put /orders/:order_id/order_details/:id
  def update
    if @order_detail.update(order_detail_params)
      flash[:notice] = text("update.success")
      redirect_to action: :show
    else
      flash.now[:error] = text("update.error")
      render :edit
    end
  end

  # PUT /orders/:order_id/order_details/:id/cancel
  def cancel
    # handle reservation cancellation
    raise ActiveRecord::RecordNotFound unless @order_detail.reservation && @order_detail.reservation.can_cancel?

    @order_detail.transaction do
      if @order_detail.cancel_reservation(session_user)
        flash[:notice] = text("cancel.success")
      else
        flash[:error] = text("cancel.error")
        raise ActiveRecord::Rollback
      end
    end

    if @order_detail.canceled? && @order_detail.status_recently_changed
      CancellationMailer.notify_facility(@order_detail).deliver_later
      ProductNotifications::SlotAvailableService.from_reservation(@order_detail.reservation).notify_later
    end

    redirect_to redirect_to_path
  end

  # PUT /orders/:order_id/order_details/:id/dispute
  def dispute
    raise ActiveRecord::RecordNotFound unless @order_detail.can_dispute?

    @order_detail.transaction do
      @order_detail.dispute_reason = params[:order_detail][:dispute_reason]
      @order_detail.dispute_at = Time.zone.now
      @order_detail.dispute_by = current_user
      @order_detail.save!
      flash[:notice] = text("dispute.success")
      LogEvent.log(@order_detail, :dispute, current_user)
      redirect_to in_review_transactions_path
    rescue # TODO: be more specific about what Exceptions to rescue
      flash.now[:error] = text("dispute.error")
      @order_detail.dispute_at = nil # manually set this because rollback doesn't reset the unsaved value
      @order_detail = OrderDetailPresenter.new(@order_detail)
      render :show

      raise ActiveRecord::Rollback
    end
  end

  def add_missing_form
    if @order_detail.missing_form?
      skip_missing_form
    else
      flash[:error] = text("add_missing_file.file_not_missing")
    end

    redirect_back_or_to(root_path)
  end

  private

  def skip_missing_form
    merge_into_order = @order.merge_order
    @order_detail.skip_missing_form = true

    saved = OrderDetail.transaction do
      @order_detail.save.tap do |success|
        MergedCrossCoreOrderPurchaser.new(merge_into_order).purchase! if success && merge_into_order
      end
    end

    if saved
      flash[:notice] = text("add_missing_file.success")
    else
      flash[:error] = text("add_missing_file.saving_error")
    end
  rescue NUCore::PurchaseException => e
    flash[:error] = I18n.t("orders.purchase.error", message: e.message)
  end

  def prevent_edit_based_on_state
    return if order_editable?

    flash[:notice] = I18n.t("order_details.edit.failure")
    redirect_to action: :show
  end

  def order_editable?
    @order_detail.customer_account_changeable?
  end
  helper_method :order_editable?

  def init_order_detail
    @order = Order.find(params[:order_id])
    @order_detail = @order.order_details.find(params[:id] || params[:order_detail_id])
  end

  def set_active_tab
    @active_tab = @order_detail.reservation.nil? ? "orders" : "reservations"
  end

  def ability_resource
    @order_detail
  end

  def order_detail_params
    params.require(:order_detail).permit(:account_id)
  end

  def redirect_to_path
    redirect_to_order_id = params[:redirect_to_order_id]

    if redirect_to_order_id.present?
      order = Order.find(redirect_to_order_id)
      facility_order_path(order.facility, order)
    else
      reservations_path
    end
  end
end
