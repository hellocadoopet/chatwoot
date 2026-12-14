require 'rails_helper'

RSpec.describe 'WhatsApp broadcasts API', type: :request do
  let(:account) { create(:account) }
  let(:admin) { create(:user, account: account, role: :administrator) }
  let(:agent) { create(:user, account: account, role: :agent) }
  let(:channel) do
    stub_request(:put, %r{/sessions/}).to_return(status: 200, body: '{}', headers: { 'Content-Type' => 'application/json' })
    create(:channel_whatsapp, account: account, provider: 'baileys', provider_config: {}, validate_provider_config: false, sync_templates: false)
  end
  let(:base) { "/api/v1/accounts/#{account.id}/whatsapp_broadcasts" }
  let(:params) { { name: 'Promo', inbox_id: channel.inbox.id, message_type: 'text', content: 'Hi', warm_only: false } }

  before { stub_const('ENV', ENV.to_h.merge('BAILEYS_API_KEY' => 'k')) }

  it 'lets administrators create, preview, start and pause a broadcast' do
    create(:contact, account: account, phone_number: '+60123450001')

    get "#{base}/preview", params: params, headers: admin.create_new_auth_token
    expect(response.parsed_body['count']).to eq(1)

    post base, params: params, headers: admin.create_new_auth_token, as: :json
    id = response.parsed_body['id']
    expect(response.parsed_body).to include('status' => 'draft', 'daily_cap' => 30, 'warm_only' => false)

    expect { post "#{base}/#{id}/start", headers: admin.create_new_auth_token }.to have_enqueued_job(WhatsappBroadcasts::SendJob)
    expect(response.parsed_body).to include('status' => 'running', 'pending_count' => 1)

    post "#{base}/#{id}/pause", headers: admin.create_new_auth_token
    expect(response.parsed_body).to include('status' => 'paused', 'paused_reason' => 'paused_by_user')
  end

  it 'rejects caps above the safety limit and non-QR inboxes' do
    post base, params: params.merge(daily_cap: 500), headers: admin.create_new_auth_token, as: :json
    expect(response).to have_http_status(:unprocessable_entity)

    other = create(:inbox, account: account)
    post base, params: params.merge(inbox_id: other.id), headers: admin.create_new_auth_token, as: :json
    expect(response).to have_http_status(:unprocessable_entity)
  end

  it 'is for administrators only' do
    get base, headers: agent.create_new_auth_token
    expect(response).to have_http_status(:forbidden)
  end
end
