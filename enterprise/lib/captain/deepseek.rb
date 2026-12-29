# DeepSeek as the AI for Captain replies. Saving a key turns it on for drafts, auto-replies and suggestions;
# clearing the key goes back to the ChatGPT connection (drafts) and OpenAI (the rest).
module Captain::Deepseek
  DEFAULT_MODEL = 'deepseek-flash'.freeze

  class << self
    def api_key = config_value('CAPTAIN_DEEPSEEK_API_KEY')
    def model = config_value('CAPTAIN_DEEPSEEK_MODEL') || DEFAULT_MODEL
    def enabled? = api_key.present?
    def agent_options = { provider: :captain_deepseek, model: model, assume_model_exists: true }

    private

    def config_value(name) = InstallationConfig.find_by(name: name)&.value.to_s.strip.presence
  end
end
