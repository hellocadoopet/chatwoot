# Sends the next pending recipient of a running broadcast, applying the anti-ban rules, and returns
# when to run again (seconds from now) or nil when the broadcast stopped (paused or completed).
class WhatsappBroadcasts::SendNextService
  RECHECK_OUTSIDE_HOURS = 15.minutes

  pattr_initialize [:broadcast!]

  def perform
    return RECHECK_OUTSIDE_HOURS.to_i unless broadcast.within_send_hours?
    return seconds_until_tomorrow_window if broadcast.sent_today_on_inbox >= broadcast.daily_cap
    return pause!('number_not_linked') unless number_linked?

    send_next
  end

  private

  delegate :inbox, to: :broadcast

  def send_next
    recipient = broadcast.recipients.pending.order(:id).first
    return complete! unless recipient

    deliver(recipient)
    return pause!('too_many_failures') if too_many_failures?
    return complete! if broadcast.recipients.pending.none?

    rand(broadcast.min_delay_seconds..broadcast.max_delay_seconds)
  end

  def provider
    inbox.channel.provider_service
  end

  def number_linked?
    provider.session_status['status'] == 'connected'
  rescue StandardError
    false
  end

  def deliver(recipient)
    message_id = provider.send_broadcast(recipient.phone, payload)
    message = record_message(recipient, message_id)
    recipient.update!(status: :sent, sent_at: Time.current, message_id: message&.id, error: nil)
    broadcast.increment!(:sent_count) # rubocop:disable Rails/SkipsModelValidations
  rescue StandardError => e
    recipient.update!(status: :failed, error: e.message.to_s.truncate(250))
    broadcast.increment!(:failed_count) # rubocop:disable Rails/SkipsModelValidations
  end

  def payload
    case broadcast.message_type
    when 'poll' then { type: 'poll', text: broadcast.content, options: broadcast.poll_options.map(&:to_s).compact_blank }
    when 'image', 'video' then { type: broadcast.message_type, url: broadcast.media_url, caption: broadcast.content.presence }
    else { type: 'text', text: broadcast.content }
    end
  end

  # Keep a copy in the customer's conversation so the team sees what was sent. The WhatsApp id as
  # source_id stops Chatwoot from sending it a second time.
  def record_message(recipient, whatsapp_id)
    conversation_for(recipient).messages.create!(account: broadcast.account, inbox: inbox, message_type: :outgoing, content: message_text,
                                                 source_id: whatsapp_id, status: :sent,
                                                 additional_attributes: { 'whatsapp_broadcast_id' => broadcast.id })
  rescue StandardError => e
    Rails.logger.warn("[WhatsappBroadcast #{broadcast.id}] sent but not recorded: #{e.message}")
    nil
  end

  def conversation_for(recipient)
    contact_inbox = ContactInbox.find_or_create_by!(contact_id: recipient.contact_id, inbox: inbox) { |ci| ci.source_id = recipient.phone }
    contact_inbox.conversations.order(last_activity_at: :desc).first ||
      Conversation.create!(account: broadcast.account, inbox: inbox, contact_inbox: contact_inbox,
                           contact_id: recipient.contact_id, status: :resolved)
  end

  def message_text
    case broadcast.message_type
    when 'poll' then (["📊 #{broadcast.content}"] + broadcast.poll_options.map { |o| "• #{o}" }).join("\n")
    when 'image', 'video' then ["[#{broadcast.message_type}]", broadcast.content].compact_blank.join(' ')
    else broadcast.content
    end
  end

  def too_many_failures?
    limit = broadcast.max_consecutive_failures
    last = broadcast.recipients.where(status: %i[sent failed]).order(updated_at: :desc, id: :desc).limit(limit).pluck(:status)
    last.size == limit && last.all?('failed')
  end

  def seconds_until_tomorrow_window
    zone = ActiveSupport::TimeZone[WhatsappBroadcast::TIME_ZONE]
    next_start = zone.now.tomorrow.beginning_of_day + broadcast.send_from_hour.hours
    (next_start - Time.current).to_i
  end

  def pause!(reason)
    broadcast.update!(status: :paused, paused_reason: reason, run_token: nil)
    nil
  end

  def complete!
    broadcast.update!(status: :completed, completed_at: Time.current, run_token: nil)
    nil
  end
end
