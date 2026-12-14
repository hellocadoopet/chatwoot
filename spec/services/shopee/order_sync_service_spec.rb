require 'rails_helper'

RSpec.describe Shopee::OrderSyncService do
  let(:account) { create(:account) }
  let(:channel) do
    Channel::Shopee.create!(account: account, shop_id: 123, access_token: 'a', refresh_token: 'r',
                            expires_at: 1.hour.from_now, refresh_token_expires_at: 20.days.from_now)
  end
  let!(:inbox) { create(:inbox, account: account, channel: channel) }
  let(:contact) { create(:contact, account: account, additional_attributes: { 'pipeline_stage' => 'closing' }) }
  let(:client) { instance_double(Shopee::Client) }

  let(:items) { [{ 'item_name' => 'Herbal Spray', 'model_name' => 'Combo A', 'model_quantity_purchased' => 2 }] }

  def order(order_sn, status, buyer: 555, amount: 59.9)
    { 'order_sn' => order_sn, 'order_status' => status, 'buyer_user_id' => buyer, 'total_amount' => amount,
      'create_time' => Time.zone.parse('2026-12-10 20:00 UTC').to_i, 'item_list' => items }
  end

  before do
    create(:contact_inbox, contact: contact, inbox: inbox, source_id: '555')
    allow(channel).to receive(:client).and_return(client)
    allow(client).to receive(:order_list).and_return({ 'order_list' => [], 'more' => false })
  end

  def stub_orders(*orders)
    allow(client).to receive(:order_list).and_return({ 'order_list' => orders.map { |o| { 'order_sn' => o['order_sn'] } }, 'more' => false })
    allow(client).to receive(:order_details).and_return(orders)
  end

  it 'adds the buyer’s orders to their purchase history and moves them forward' do
    stub_orders(order('A1', 'READY_TO_SHIP'), order('B2', 'UNPAID', buyer: 999))

    expect(described_class.new(channel: channel).perform).to eq(1)

    attrs = contact.reload.additional_attributes
    expected = { 'id' => 'shopee-A1', 'source' => 'shopee', 'date' => '2026-12-11', 'item' => 'Herbal Spray (Combo A) ×2',
                 'quantity' => 2, 'amount' => 59.9, 'payment_method' => 'shopee', 'status' => 'paid' }
    expect(attrs['purchases']).to contain_exactly(include(expected))
    expect(attrs['pipeline_stage']).to eq('payment_made')
  end

  it 'updates an order in place and keeps manual purchases' do
    manual = [{ 'date' => '2026-12-01', 'item' => 'Manual', 'amount' => 10 }]
    contact.update!(additional_attributes: contact.additional_attributes.merge('purchases' => manual))
    stub_orders(order('A1', 'READY_TO_SHIP'))
    described_class.new(channel: channel).perform
    stub_orders(order('A1', 'SHIPPED'))
    described_class.new(channel: channel).perform

    purchases = contact.reload.additional_attributes['purchases']
    expect(purchases.pluck('item')).to eq(['Herbal Spray (Combo A) ×2', 'Manual'])
    expect(purchases.first['status']).to eq('shipped')
    expect(contact.additional_attributes['pipeline_stage']).to eq('sent')
  end

  it 'removes cancelled orders and never moves a customer backward' do
    contact.update!(additional_attributes: { 'pipeline_stage' => 'sent' })
    stub_orders(order('A1', 'READY_TO_SHIP'))
    described_class.new(channel: channel).perform
    expect(contact.reload.additional_attributes['pipeline_stage']).to eq('sent')

    stub_orders(order('A1', 'CANCELLED'))
    described_class.new(channel: channel).perform
    expect(contact.reload.additional_attributes['purchases']).to eq([])
  end

  it 'does not touch the contact when nothing changed' do
    stub_orders(order('A1', 'COMPLETED'))
    described_class.new(channel: channel).perform

    expect { described_class.new(channel: channel).perform }.not_to(change { contact.reload.updated_at })
  end

  it 'asks Shopee in 15-day windows and follows cursors' do
    allow(client).to receive(:order_list).and_return(
      { 'order_list' => [{ 'order_sn' => 'A1' }], 'more' => true, 'next_cursor' => 'c2' },
      { 'order_list' => [{ 'order_sn' => 'A2' }], 'more' => false },
      { 'order_list' => [], 'more' => false }
    )
    allow(client).to receive(:order_details).and_return([])

    described_class.new(channel: channel).perform

    expect(client).to have_received(:order_list).exactly(3).times
    expect(client).to have_received(:order_details).with(%w[A1 A2])
  end
end
