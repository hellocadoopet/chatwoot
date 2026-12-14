json.partial! 'broadcast', broadcast: @broadcast
json.recent_failures @broadcast.recipients.failed.order(updated_at: :desc).limit(5) do |recipient|
  json.phone recipient.phone
  json.error recipient.error
end
