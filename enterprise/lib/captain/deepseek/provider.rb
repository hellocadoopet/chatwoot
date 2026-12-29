# ruby_llm provider for DeepSeek, on the key an admin saves in /super_admin (CAPTAIN_DEEPSEEK_API_KEY).
# The key is read per request, so saving or clearing it needs no restart.
class Captain::Deepseek::Provider < RubyLLM::Providers::DeepSeek
  class << self
    def slug = 'captain_deepseek'
    def name = 'DeepSeek'
    def assume_models_exist? = true
    # The key comes from InstallationConfig, not from RubyLLM.config.
    def configuration_requirements = []
  end

  def api_base = 'https://api.deepseek.com'

  def headers
    { 'Authorization' => "Bearer #{Captain::Deepseek.api_key}" }
  end

  # In JSON mode DeepSeek sometimes answers with blank content; its docs advise retrying.
  def complete(messages, **options, &)
    2.times do
      message = super
      return message if message&.tool_call? || message&.content.present?
    end
    raise RubyLLM::Error.new(nil, 'DeepSeek returned an empty answer')
  end

  # DeepSeek has no json_schema response format: it takes json_object plus the format described in the prompt.
  # Thinking is on by default and would need every reasoning_content sent back with tools, so it is turned off.
  def render_payload(messages, schema: nil, **)
    payload = super(messages, **)
    payload[:thinking] = { type: 'disabled' }
    return payload unless schema

    payload[:response_format] = { type: 'json_object' }
    system_count = payload[:messages].take_while { |message| message[:role] == 'system' }.size
    payload[:messages] = payload[:messages].dup.insert(system_count, { role: 'system', content: schema_instructions(schema) })
    payload
  end

  private

  def schema_instructions(schema)
    'When you give your final answer, reply with one JSON object only, no other text and no code fences. ' \
      "It must follow this JSON schema:\n#{(schema[:schema] || schema).to_json}\n" \
      'Example: {"reasoning":"why","response_parts":[{"text":"message to the customer","citation_indexes":[]}]}'
  end
end
