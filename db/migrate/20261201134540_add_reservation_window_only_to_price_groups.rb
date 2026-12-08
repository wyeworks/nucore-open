# frozen_string_literal: true

class AddReservationWindowOnlyToPriceGroups < ActiveRecord::Migration[8.0]
  def change
    add_column :price_groups, :reservation_window_only, :boolean, default: false, null: false
  end
end
