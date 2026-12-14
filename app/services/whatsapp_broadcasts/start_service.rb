# Starts (or resumes) a broadcast: on first start it freezes the audience into recipient rows,
# then hands over to SendJob, which sends one message at a time.
class WhatsappBroadcasts::StartService
  pattr_initialize [:broadcast!]

  def perform
    build_recipients if broadcast.draft?
    return broadcast.update!(status: :completed, completed_at: Time.current) if broadcast.recipients.pending.none?

    token = SecureRandom.hex(8)
    broadcast.update!(status: :running, paused_reason: nil, run_token: token, started_at: broadcast.started_at || Time.current)
    WhatsappBroadcasts::SendJob.perform_later(broadcast.id, token)
  end

  private

  def build_recipients
    sources = broadcast.inbox.contact_inboxes.pluck(:contact_id, :source_id).to_h
    rows = broadcast.audience.pluck(:id, :phone_number).filter_map do |contact_id, phone|
      address = sources[contact_id].presence || phone.to_s.gsub(/\D/, '').presence
      next unless address

      { whatsapp_broadcast_id: broadcast.id, contact_id: contact_id, phone: address, status: 0,
        created_at: Time.current, updated_at: Time.current }
    end
    WhatsappBroadcastRecipient.insert_all(rows, unique_by: :idx_wa_broadcast_recipients_unique) if rows.any? # rubocop:disable Rails/SkipsModelValidations
  end
end
