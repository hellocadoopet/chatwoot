# == Schema Information
#
# Table name: whatsapp_broadcast_recipients
#
#  id                    :bigint           not null, primary key
#  error                 :string
#  phone                 :string           not null
#  sent_at               :datetime
#  status                :integer          default("pending"), not null
#  created_at            :datetime         not null
#  updated_at            :datetime         not null
#  contact_id            :bigint           not null
#  message_id            :bigint
#  whatsapp_broadcast_id :bigint           not null
#
# Indexes
#
#  idx_wa_broadcast_recipients_status                 (whatsapp_broadcast_id,status)
#  idx_wa_broadcast_recipients_unique                 (whatsapp_broadcast_id,contact_id) UNIQUE
#  index_whatsapp_broadcast_recipients_on_contact_id  (contact_id)
#
class WhatsappBroadcastRecipient < ApplicationRecord
  belongs_to :whatsapp_broadcast
  belongs_to :contact

  enum status: { pending: 0, sent: 1, failed: 2, skipped: 3 }
end
