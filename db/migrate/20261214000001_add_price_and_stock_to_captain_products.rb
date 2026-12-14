class AddPriceAndStockToCaptainProducts < ActiveRecord::Migration[7.1]
  def change
    add_column :captain_products, :price, :decimal, precision: 10, scale: 2
    add_column :captain_products, :stock, :integer
  end
end
