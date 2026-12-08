# frozen_string_literal: true

class AddBulkCancelTrackingToOrderImports < ActiveRecord::Migration[8.0]
  def change
    add_reference :order_details, :order_import, type: :integer, foreign_key: true, null: true
    add_column :order_imports, :canceled_at, :datetime, precision: nil
    add_reference :order_imports, :canceled_by, type: :integer, foreign_key: { to_table: :users }, null: true
  end
end
