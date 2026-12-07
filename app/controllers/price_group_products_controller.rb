# frozen_string_literal: true

class PriceGroupProductsController < ApplicationController
  admin_tab     :all
  before_action :check_acting_as
  before_action :init_current_facility
  before_action :init_price_group_products

  load_resource
  authorize_resource except: :edit

  layout "two_column"

  def initialize
    @active_tab = "admin_products"
    super
  end

  def edit
    authorize! :show, PriceGroupProduct
  end

  def update
    window_errors = []
    invalid_window_only_groups = []

    @price_groups.each do |pg|
      pg_key = :"price_group_#{pg.id}"
      pgp = PriceGroupProduct.find_by(price_group_id: pg.id, product_id: @product.id)

      if pg.reservation_window_only?
        next unless @is_instrument

        reservation_window = params.dig(pg_key, :reservation_window)
        if valid_reservation_window_only?(reservation_window)
          update_reservation_window_only(pg, pgp, reservation_window)
        else
          invalid_window_only_groups << pg.name
        end
      elsif params[pg_key].blank?
        pgp.destroy if pgp
      else
        res_win = params[pg_key][:reservation_window]

        if @is_instrument && res_win.blank?
          window_errors << pg.name
        else
          pgp ||= PriceGroupProduct.new(price_group: pg, product: @product)
          pgp.reservation_window = res_win.to_i if @is_instrument
          pgp.save!
        end
      end
    end

    errors = []
    errors << "Please assign a reservation window for the #{window_errors.to_sentence}" if window_errors.any?
    errors << I18n.t("controllers.price_group_products.update.invalid_reservation_window", groups: invalid_window_only_groups.to_sentence) if invalid_window_only_groups.any?

    if errors.empty?
      flash[:notice] = "Pricing restrictions successfully updated."
    else
      flash[:error] = errors.join(" ")
    end

    redirect_to edit_facility_price_group_product_path(current_facility, @product)
  end

  private

  def valid_reservation_window_only?(reservation_window)
    reservation_window.blank? || Integer(reservation_window, 10, exception: false)&.positive?
  end

  def update_reservation_window_only(price_group, price_group_product, reservation_window)
    if reservation_window.blank?
      price_group_product&.destroy
    else
      price_group_product ||= PriceGroupProduct.new(price_group:, product: @product)
      price_group_product.update!(reservation_window: reservation_window.to_i)
    end
  end

  def init_price_group_products
    @product = current_facility.products.find_by!(url_name: params[:id])
    @is_instrument = @product.is_a? Instrument
    @price_groups = current_facility.price_groups

    existing_pgps = @product.price_group_products
    groups_with_pgp = existing_pgps.index_by { |pgp| pgp.price_group }
    window_only_groups, pricing_groups = @price_groups.partition(&:reservation_window_only?)

    @price_group_products = pricing_groups.map do |pg|
      groups_with_pgp[pg] || PriceGroupProduct.new(price_group: pg, product: @product, reservation_window: @is_instrument ? PriceGroupProduct::DEFAULT_RESERVATION_WINDOW : nil)
    end

    @window_only_price_group_products = if @is_instrument
                                          window_only_groups.map do |pg|
                                            groups_with_pgp[pg] || PriceGroupProduct.new(price_group: pg, product: @product)
                                          end
                                        else
                                          []
                                        end

    @price_group_product = @price_group_products.empty? ? PriceGroupProduct.new : @price_group_products.first # for CanCan authorization
  end
end
