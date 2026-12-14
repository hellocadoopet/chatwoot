# Notifies a contact's PIC (additional_attributes.pic_user_id) when their follow-up time
# (additional_attributes.follow_up_at) arrives. Runs every 5 minutes from TriggerScheduledItemsJob.
#
# Each follow-up is announced once: the follow_up_at that was announced is stored in
# follow_up_notified_at, so changing the follow-up time arms a new reminder.
class Contacts::FollowUpRemindersJob < ApplicationJob
  queue_as :scheduled_jobs

  # Follow-ups older than this when first seen are not announced (e.g. right after deploy).
  LOOKBACK = 7.days

  def perform
    due_contacts.find_each(batch_size: 100) { |contact| remind(contact) }
  end

  private

  def due_contacts
    now = Time.current.utc.iso8601
    since = LOOKBACK.ago.utc.iso8601
    Contact.where("additional_attributes ? 'follow_up_at' AND additional_attributes ? 'pic_user_id'")
           .where("additional_attributes->>'follow_up_at' <> ''")
           .where("(additional_attributes->>'follow_up_at')::timestamptz BETWEEN ?::timestamptz AND ?::timestamptz", since, now)
           .where("additional_attributes->>'follow_up_notified_at' IS DISTINCT FROM additional_attributes->>'follow_up_at'")
  end

  def remind(contact)
    attrs = contact.additional_attributes
    user = contact.account.users.find_by(id: attrs['pic_user_id'])
    conversation = contact.conversations.order(last_activity_at: :desc).first
    notify(user, contact, conversation, attrs['follow_up_note']) if user && conversation
  rescue StandardError => e
    Rails.logger.error("[FollowUpReminders] contact #{contact.id}: #{e.message}")
  ensure
    mark_notified(contact)
  end

  def notify(user, contact, conversation, note)
    user.notifications.create!(
      notification_type: :follow_up_due,
      account: contact.account,
      primary_actor: conversation,
      meta: { follow_up_note: note.to_s, contact_id: contact.id }
    )
  end

  # update_column: no contact.updated event for a bookkeeping field.
  def mark_notified(contact)
    attrs = contact.additional_attributes.merge('follow_up_notified_at' => contact.additional_attributes['follow_up_at'])
    contact.update_column(:additional_attributes, attrs) # rubocop:disable Rails/SkipsModelValidations
  end
end
