require 'rails_helper'

RSpec.describe Captain::Product do
  let(:assistant) { create(:captain_assistant) }

  def product(**attrs)
    described_class.new(account: assistant.account, assistant: assistant, name: 'Herbal Spray', **attrs)
  end

  describe '#facts' do
    it 'states price and stock for the AI' do
      expect(product(price: 39.9, stock: 12).facts).to eq("Price: RM 39.90\nStock: 12 available")
    end

    it 'says out of stock at zero and leaves unknown fields out' do
      expect(product(stock: 0).facts).to eq('Stock: out of stock')
      expect(product.facts).to eq('')
    end
  end

  it 'rejects negative prices and fractional stock' do
    expect(product(price: -1)).not_to be_valid
    expect(product(stock: 1.5)).not_to be_valid
    expect(product(price: 0, stock: 0)).to be_valid
  end

  it 'gives the AI price and stock with the product' do
    expect(product(price: 10, stock: 3).ai_context).to include(name: 'Herbal Spray', facts: "Price: RM 10.00\nStock: 3 available")
  end
end
