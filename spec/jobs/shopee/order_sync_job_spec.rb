require 'rails_helper'

RSpec.describe Shopee::OrderSyncJob do
  let(:account) { create(:account) }
  let(:channel) do
    Channel::Shopee.create!(account: account, shop_id: 321, access_token: 'a', refresh_token: 'r',
                            expires_at: 1.hour.from_now, refresh_token_expires_at: 20.days.from_now)
  end

  it 'queues one sync per connected shop' do
    channel
    expect { described_class.perform_now }.to have_enqueued_job(described_class).with(channel)
  end

  it 'logs Shopee errors such as a missing order permission instead of failing' do
    service = instance_double(Shopee::OrderSyncService)
    allow(Shopee::OrderSyncService).to receive(:new).and_return(service)
    allow(service).to receive(:perform).and_raise(Shopee::Client::Error.new('error_permission', 'no permission'))

    expect { described_class.perform_now(channel) }.not_to raise_error
  end
end
