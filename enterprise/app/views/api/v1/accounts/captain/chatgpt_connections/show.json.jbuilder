json.merge! @connection.as_status_json
json.models @models
json.deepseek_enabled Captain::Deepseek.enabled?
