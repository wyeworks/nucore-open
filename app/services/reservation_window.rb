# frozen_string_literal: true

##
# Computes reservation window for reservation
# create/edit form
#
# With reservation window only groups enabled, the window depends on the price
# groups of the account being charged, which the user may still change on the
# form. When the order detail has no account yet, the window is the longest
# one among the accounts the user can choose, and #max_dates_by_account lets
# the form narrow it once an account is picked.
class ReservationWindow
  def initialize(reservation, user, accounts: nil)
    @reservation = reservation
    @user = user
    @given_accounts = accounts
  end

  def max_window
    @max_window ||= calculate_max_window
  end

  def max_days_ago
    operator? ? -365 : 0
  end

  def min_date
    max_days_ago.days.from_now.to_date
  end

  def max_date
    max_window.days.from_now.to_date
  end

  # Accounts the user can choose on the form
  def accounts
    @accounts ||= (@given_accounts || order_user&.accounts_for_product(product) || []).to_a
  end

  # { account_id => "YYYY-MM-DD" } with the last date that can be reserved when
  # charging each account. nil when the window doesn't depend on the account.
  def max_dates_by_account
    return unless PriceGroup.reservation_window_only_enabled?

    accounts.to_h do |account|
      window = operator? ? max_window : windows_by_account[account.id]
      [account.id, window.days.from_now.to_date.iso8601]
    end
  end

  private

  def calculate_max_window
    return 365 if operator?
    return @reservation.longest_reservation_window(product_price_groups) unless PriceGroup.reservation_window_only_enabled?

    account = order_detail&.account
    return window_for(price_groups_for(account)) if account

    windows_by_account.values.max || window_for(purchaser_price_groups)
  end

  def operator?
    @user.can_act_as?(@reservation.facility)
  end

  ##
  # Use all price groups product since conditions might
  # change depending on the selected account
  def product_price_groups
    product.price_groups || []
  end

  def order_detail
    @reservation.order_detail
  end

  def product
    @reservation.product
  end

  def order_user
    order_detail&.user
  end

  def windows_by_account
    @windows_by_account ||= begin
      preload_price_groups
      accounts.to_h { |account| [account.id, window_for(price_groups_for(account))] }
    end
  end

  # Same as Reservation#longest_reservation_window, using the windows of the
  # product loaded once.
  def window_for(groups)
    groups.filter_map { |group| product_windows[group.id] }.max || PriceGroupProduct::DEFAULT_RESERVATION_WINDOW
  end

  def product_windows
    @product_windows ||= product.price_group_products.pluck(:price_group_id, :reservation_window).to_h
  end

  # Mirrors OrderDetail#price_groups for an account the order is not using yet
  def price_groups_for(account)
    return [PriceGroup.nonbillable] if product.nonbillable_mode?

    (purchaser_price_groups + account.price_groups).uniq
  end

  def purchaser_price_groups
    @purchaser_price_groups ||= order_user&.purchaser_price_groups.to_a
  end

  # Loads what Account#price_groups uses for all the accounts at once
  def preload_price_groups
    return if product.nonbillable_mode?

    ActiveRecord::Associations::Preloader.new(
      records: accounts.select(&:persisted?),
      associations: [{ price_group_members: :price_group }, { owner_user: :price_groups }],
    ).call
  end
end
