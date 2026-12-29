# Registers the ChatGPT (Codex Responses) and DeepSeek providers with ruby_llm; re-registered on code reload.
Rails.application.config.to_prepare do
  RubyLLM::Provider.register :chatgpt, Captain::Chatgpt::Provider
  RubyLLM::Provider.register :captain_deepseek, Captain::Deepseek::Provider
end
