require 'rails_helper'

RSpec.describe Captain::Deepseek::Provider do
  let(:url) { 'https://api.deepseek.com/chat/completions' }
  let(:answer) { { reasoning: 'price known', response_parts: [{ text: 'RM 30 ya', citation_indexes: [] }] } }
  let(:account) { create(:account) }
  let(:assistant) { create(:captain_assistant, account: account) }
  let(:inbox) { create(:inbox, account: account) }
  let(:conversation) { create(:conversation, account: account, inbox: inbox) }

  def completion(content)
    { status: 200, headers: { 'Content-Type' => 'application/json' },
      body: { model: 'deepseek-flash', choices: [{ message: { role: 'assistant', content: content } }],
              usage: { prompt_tokens: 10, completion_tokens: 5, total_tokens: 15 } }.to_json }
  end

  def run(source: nil)
    options = Captain::Assistant::AgentRunnerService::RunOptions.new(source: source)
    Captain::Assistant::AgentRunnerService.new(assistant: assistant, conversation: conversation, run_options: options)
                                          .generate_response(message_history: [{ role: 'user', content: 'berapa harga?' }])
  end

  before { InstallationConfig.where(name: 'CAPTAIN_DEEPSEEK_API_KEY').first_or_initialize.update!(value: ' test-key ') }

  [nil, Captain::Assistant::AgentRunnerService::DRAFT_SOURCE, Captain::Assistant::AgentRunnerService::REPLY_SUGGESTION_SOURCE].each do |source|
    it "answers #{source || 'auto-reply'} runs with DeepSeek" do
      stub = stub_request(:post, url).with(headers: { 'Authorization' => 'Bearer test-key' }).to_return(completion(answer.to_json))

      result = run(source: source)

      expect(result['response']).to eq('RM 30 ya')
      expect(result['error']).to be_nil
      expect(stub).to have_been_requested.once
    end
  end

  it 'sends JSON mode, the answer format and no thinking' do
    stub_request(:post, url).to_return(completion(answer.to_json))
    run

    expect(WebMock).to(have_requested(:post, url).with do |request|
      body = JSON.parse(request.body)
      system_text = body['messages'].select { |m| m['role'] == 'system' }.pluck('content').join
      body['model'] == 'deepseek-flash' && body['thinking'] == { 'type' => 'disabled' } &&
        body['response_format'] == { 'type' => 'json_object' } && system_text.include?('response_parts') && system_text.include?('JSON') &&
        body['messages'].last['role'] == 'user'
    end)
  end

  it 'retries a blank answer once' do
    stub = stub_request(:post, url).to_return(completion('  '), completion(answer.to_json))
    expect(run['response']).to eq('RM 30 ya')
    expect(stub).to have_been_requested.twice
  end

  it 'reports an error when every answer is blank' do
    stub_request(:post, url).to_return(completion(''))
    expect(run['error']).to be(true)
  end

  it 'reports an error when the key is rejected or the balance is empty' do
    [401, 402].each do |status|
      stub_request(:post, url).to_return(status: status, headers: { 'Content-Type' => 'application/json' },
                                         body: { error: { message: 'no' } }.to_json)
      expect(run['error']).to be(true)
    end
  end

  it 'goes back to ChatGPT for drafts when the key is cleared' do
    InstallationConfig.find_by(name: 'CAPTAIN_DEEPSEEK_API_KEY').update!(value: '')
    expect(run(source: Captain::Assistant::AgentRunnerService::DRAFT_SOURCE)['error_reason']).to eq('captain_chatgpt_auth_error')
    expect(WebMock).not_to have_requested(:post, url)
  end
end
