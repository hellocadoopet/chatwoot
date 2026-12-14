require 'rails_helper'

RSpec.describe WhatsappBroadcasts::SendNextService do
  let(:account) { create(:account) }
  let(:sidecar) { 'http://localhost:4100' }
  let(:channel) do
    stub_request(:put, %r{/sessions/}).to_return(status: 200, body: '{}', headers: { 'Content-Type' => 'application/json' })
    create(:channel_whatsapp, account: account, provider: 'baileys', provider_config: {}, validate_provider_config: false, sync_templates: false)
  end
  let(:inbox) { channel.inbox }
  let(:warm) { create(:contact, account: account, phone_number: '+60123450001') }
  let(:cold) { create(:contact, account: account, phone_number: '+60123450002') }
  let(:broadcast) do
    WhatsappBroadcast.create!(account: account, inbox: inbox, name: 'Promo', content: 'Hello!', daily_cap: 2,
                              send_from_hour: 0, send_to_hour: 24, min_delay_seconds: 30, max_delay_seconds: 40)
  end

  before do
    stub_const('ENV', ENV.to_h.merge('BAILEYS_API_KEY' => 'k', 'BAILEYS_API_URL' => sidecar))
    conversation = create(:conversation, account: account, inbox: inbox, contact: warm)
    create(:message, account: account, inbox: inbox, conversation: conversation, message_type: :incoming, sender: warm)
    cold
    stub_request(:get, %r{/sessions/\d+$}).to_return(status: 200, body: { status: 'connected' }.to_json,
                                                     headers: { 'Content-Type' => 'application/json' })
  end

  def stub_send(status: 200, body: { messages: [{ id: 'WA1' }] })
    stub_request(:post, %r{/sessions/\d+/messages}).to_return(status: status, body: body.to_json, headers: { 'Content-Type' => 'application/json' })
  end

  it 'only reaches warm contacts by default' do
    WhatsappBroadcasts::StartService.new(broadcast: broadcast).perform
    expect(broadcast.recipients.pluck(:contact_id)).to eq([warm.id])
  end

  it 'sends one message, records it in the conversation and waits a random pause' do
    stub_send
    broadcast.update!(warm_only: false)
    WhatsappBroadcasts::StartService.new(broadcast: broadcast).perform

    wait = described_class.new(broadcast: broadcast.reload).perform

    expect(wait).to be_between(30, 40)
    expect(broadcast.reload.sent_count).to eq(1)
    message = Message.find(broadcast.recipients.sent.first.message_id)
    expect(message).to have_attributes(content: 'Hello!', source_id: 'WA1', message_type: 'outgoing')
  end

  it 'stops for the day at the daily cap' do
    stub_send
    broadcast.update!(warm_only: false, daily_cap: 1)
    WhatsappBroadcasts::StartService.new(broadcast: broadcast).perform
    described_class.new(broadcast: broadcast.reload).perform

    wait = described_class.new(broadcast: broadcast.reload).perform
    expect(wait).to be > 60
    expect(broadcast.reload.sent_count).to eq(1)
  end

  it 'waits outside sending hours' do
    broadcast.update!(send_from_hour: 0, send_to_hour: 0)
    expect(described_class.new(broadcast: broadcast).perform).to eq(15.minutes.to_i)
  end

  it 'pauses when the number is not linked' do
    stub_request(:get, %r{/sessions/\d+$}).to_return(status: 200, body: { status: 'qr' }.to_json, headers: { 'Content-Type' => 'application/json' })
    WhatsappBroadcasts::StartService.new(broadcast: broadcast).perform

    expect(described_class.new(broadcast: broadcast.reload).perform).to be_nil
    expect(broadcast.reload).to have_attributes(status: 'paused', paused_reason: 'number_not_linked')
  end

  it 'pauses after too many failures in a row' do
    stub_send(status: 500, body: { error: { message: 'blocked' } })
    broadcast.update!(warm_only: false, max_consecutive_failures: 2)
    WhatsappBroadcasts::StartService.new(broadcast: broadcast).perform

    described_class.new(broadcast: broadcast.reload).perform
    expect(described_class.new(broadcast: broadcast.reload).perform).to be_nil
    expect(broadcast.reload).to have_attributes(status: 'paused', paused_reason: 'too_many_failures', failed_count: 2)
    expect(broadcast.recipients.failed.first.error).to eq('blocked')
  end

  it 'completes when everyone has been sent' do
    stub_send
    WhatsappBroadcasts::StartService.new(broadcast: broadcast).perform
    described_class.new(broadcast: broadcast.reload).perform

    expect(broadcast.reload).to be_completed
  end
end
