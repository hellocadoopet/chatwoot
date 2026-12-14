# A bulk message to many contacts from a WhatsApp number linked by QR code (Baileys provider).
#
# WhatsApp bans numbers that look like spam, so sending is deliberately slow and careful:
# - daily_cap: at most this many broadcast messages per number per day (all broadcasts together)
# - a random pause of min_delay_seconds..max_delay_seconds between messages
# - only between send_from_hour and send_to_hour, Malaysia time
# - warm_only (default): only contacts who have messaged this number before
# - auto-pause after max_consecutive_failures failed sends in a row, or when the number is not linked
# == Schema Information
#
# Table name: whatsapp_broadcasts
#
#  id                       :bigint           not null, primary key
#  completed_at             :datetime
#  content                  :text
#  daily_cap                :integer          default(30), not null
#  failed_count             :integer          default(0), not null
#  label_names              :jsonb            not null
#  max_consecutive_failures :integer          default(3), not null
#  max_delay_seconds        :integer          default(120), not null
#  message_type             :string           default("text"), not null
#  min_delay_seconds        :integer          default(45), not null
#  name                     :string           not null
#  paused_reason            :string
#  poll_options             :jsonb            not null
#  run_token                :string
#  send_from_hour           :integer          default(9), not null
#  send_to_hour             :integer          default(21), not null
#  sent_count               :integer          default(0), not null
#  skipped_count            :integer          default(0), not null
#  started_at               :datetime
#  status                   :integer          default("draft"), not null
#  warm_only                :boolean          default(TRUE), not null
#  created_at               :datetime         not null
#  updated_at               :datetime         not null
#  account_id               :bigint           not null
#  inbox_id                 :bigint           not null
#
# Indexes
#
#  index_whatsapp_broadcasts_on_account_id  (account_id)
#  index_whatsapp_broadcasts_on_inbox_id    (inbox_id)
#
class WhatsappBroadcast < ApplicationRecord
  MESSAGE_TYPES = %w[text image video poll].freeze
  TIME_ZONE = 'Asia/Kuala_Lumpur'.freeze
  MAX_DAILY_CAP = 200

  belongs_to :account
  belongs_to :inbox
  has_many :recipients, class_name: 'WhatsappBroadcastRecipient', dependent: :delete_all
  has_one_attached :media

  enum status: { draft: 0, running: 1, paused: 2, completed: 3 }

  validates :name, presence: true
  validates :message_type, inclusion: { in: MESSAGE_TYPES }
  validates :content, presence: true, if: -> { message_type.in?(%w[text poll]) }
  validates :daily_cap, numericality: { only_integer: true, greater_than: 0, less_than_or_equal_to: MAX_DAILY_CAP }
  validates :min_delay_seconds, numericality: { only_integer: true, greater_than_or_equal_to: 20 }
  validates :max_delay_seconds, numericality: { only_integer: true, greater_than_or_equal_to: :min_delay_seconds }
  validates :send_from_hour, :send_to_hour, numericality: { only_integer: true, in: 0..24 }
  validates :max_consecutive_failures, numericality: { only_integer: true, greater_than: 0 }
  validate :inbox_is_qr_whatsapp
  validate :poll_has_options
  validate :media_present_for_media_types

  # Contacts this broadcast would reach right now (labels + warm rule + has a phone).
  def audience
    contacts = account.contacts.where(blocked: false)
    contacts = contacts.tagged_with(label_names, any: true) if label_names.present?
    contacts = contacts.where(id: warm_contact_ids) if warm_only
    contacts.where("(contacts.phone_number IS NOT NULL AND contacts.phone_number <> '') OR contacts.id IN (?)",
                   inbox.contact_inboxes.select(:contact_id))
  end

  def within_send_hours?(time = Time.current)
    hour = time.in_time_zone(TIME_ZONE).hour
    hour >= send_from_hour && hour < send_to_hour
  end

  # Broadcast messages already sent from this number today (Malaysia time), across all broadcasts.
  def sent_today_on_inbox
    day_start = Time.current.in_time_zone(TIME_ZONE).beginning_of_day
    WhatsappBroadcastRecipient.joins(:whatsapp_broadcast)
                              .where(whatsapp_broadcasts: { inbox_id: inbox_id })
                              .where(status: :sent).where(sent_at: day_start..).count
  end

  def media_url
    return unless media.attached?

    ActiveStorage::Current.url_options = Rails.application.routes.default_url_options if ActiveStorage::Current.url_options.blank?
    media.blob.url(expires_in: 7.days)
  end

  def pending_count
    recipients.pending.count
  end

  private

  def warm_contact_ids
    Message.incoming.where(inbox_id: inbox_id, sender_type: 'Contact').select(:sender_id)
  end

  def inbox_is_qr_whatsapp
    channel = inbox&.channel
    return if channel.is_a?(Channel::Whatsapp) && channel.baileys? && inbox.account_id == account_id

    errors.add(:inbox_id, 'must be a WhatsApp number linked by QR code')
  end

  def poll_has_options
    return unless message_type == 'poll'

    options = Array(poll_options).map(&:to_s).compact_blank
    errors.add(:poll_options, 'need 2 to 12 options') unless options.size.between?(2, 12)
  end

  def media_present_for_media_types
    errors.add(:media, 'is required for image and video broadcasts') if message_type.in?(%w[image video]) && !media.attached?
  end
end
