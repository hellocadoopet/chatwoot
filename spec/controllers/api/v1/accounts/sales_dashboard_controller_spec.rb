require 'rails_helper'

RSpec.describe 'Sales dashboard API', type: :request do
  let(:account) { create(:account) }
  let(:admin) { create(:user, account: account, role: :administrator) }
  let(:agent) { create(:user, account: account, role: :agent) }
  let(:inbox) { create(:inbox, account: account) }
  let(:today) { Time.current.in_time_zone('Asia/Kuala_Lumpur').to_date }

  before do
    create(:conversation, account: account, inbox: inbox, assignee: agent, waiting_since: 2.hours.ago)
    create(:conversation, account: account, inbox: inbox, assignee: admin, waiting_since: 30.minutes.ago)
    create(:conversation, account: account, inbox: inbox, assignee: nil, waiting_since: 10.minutes.ago)
    create(:conversation, account: account, inbox: inbox, assignee: agent).update_column(:waiting_since, nil) # rubocop:disable Rails/SkipsModelValidations
    create(:contact, account: account, additional_attributes: { 'pic_user_id' => agent.id, 'purchases' => [
             { 'date' => today.iso8601, 'amount' => 40, 'status' => 'paid' },
             { 'date' => today.iso8601, 'amount' => 25, 'status' => 'unpaid' },
             { 'date' => (today - 40).iso8601, 'amount' => 100 }
           ] })
    create(:contact, account: account, additional_attributes: { 'pic_user_id' => admin.id, 'purchases' => [
             { 'date' => today.iso8601, 'amount' => 60, 'status' => 'shipped' },
             { 'date' => 'not a date', 'amount' => 5 }
           ] })
  end

  def fetch(user)
    get "/api/v1/accounts/#{account.id}/sales_dashboard", headers: user.create_new_auth_token, as: :json
    response.parsed_body
  end

  it 'gives administrators the whole team waiting list' do
    body = fetch(admin)

    expect(response).to have_http_status(:success)
    expect(body['scope']).to eq('team')
    expect(body['waiting']['total']['count']).to eq(3)
    expect(body['waiting']['unassigned']['count']).to eq(1)
    expect(body['waiting']['agents'].map { |a| [a['id'], a['waiting_count'], a['open_count']] })
      .to contain_exactly([agent.id, 1, 2], [admin.id, 1, 1])
    expect(body['waiting']['conversations'].first['assignee_name']).to eq(agent.available_name)
  end

  it 'totals paid sales for administrators' do
    body = fetch(admin)

    expect(body['sales']['today']).to eq('total' => 100.0, 'count' => 2)
    expect(body['sales']['unpaid']).to eq('total' => 25.0, 'count' => 1)
    expect(body['sales']['by_pic'].first['id']).to eq(admin.id)
    expect(body['sales']['daily'].size).to eq(14)
    expect(body['sales']['daily'].last).to eq('date' => today.iso8601, 'total' => 100.0)
  end

  it 'limits agents to their own chats and customers' do
    body = fetch(agent)

    expect(body['scope']).to eq('mine')
    expect(body['waiting']['total']['count']).to eq(1)
    expect(body['waiting']['unassigned']['count']).to eq(0)
    expect(body['sales']['today']).to eq('total' => 40.0, 'count' => 1)
  end

  it 'requires login' do
    get "/api/v1/accounts/#{account.id}/sales_dashboard", as: :json
    expect(response).to have_http_status(:unauthorized)
  end
end
