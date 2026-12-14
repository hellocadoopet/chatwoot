json.extract! broadcast, :id, :name, :inbox_id, :message_type, :content, :poll_options, :label_names, :warm_only,
              :daily_cap, :min_delay_seconds, :max_delay_seconds, :send_from_hour, :send_to_hour,
              :max_consecutive_failures, :status, :paused_reason, :sent_count, :failed_count, :skipped_count
json.inbox_name broadcast.inbox&.name
json.pending_count broadcast.pending_count
json.total_count broadcast.recipients.count
json.sent_today_on_inbox broadcast.sent_today_on_inbox
json.media_url broadcast.media_url
json.started_at broadcast.started_at&.to_i
json.completed_at broadcast.completed_at&.to_i
json.created_at broadcast.created_at.to_i
