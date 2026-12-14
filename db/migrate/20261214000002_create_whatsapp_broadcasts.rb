class CreateWhatsappBroadcasts < ActiveRecord::Migration[7.1]
  def change # rubocop:disable Metrics/AbcSize, Metrics/MethodLength
    create_table :whatsapp_broadcasts do |t|
      t.references :account, null: false, index: true
      t.references :inbox, null: false, index: true
      t.string :name, null: false
      t.string :message_type, null: false, default: 'text'
      t.text :content
      t.jsonb :poll_options, null: false, default: []
      t.jsonb :label_names, null: false, default: []
      t.boolean :warm_only, null: false, default: true
      t.integer :daily_cap, null: false, default: 30
      t.integer :min_delay_seconds, null: false, default: 45
      t.integer :max_delay_seconds, null: false, default: 120
      t.integer :send_from_hour, null: false, default: 9
      t.integer :send_to_hour, null: false, default: 21
      t.integer :max_consecutive_failures, null: false, default: 3
      t.integer :status, null: false, default: 0
      t.string :paused_reason
      t.string :run_token
      t.integer :sent_count, null: false, default: 0
      t.integer :failed_count, null: false, default: 0
      t.integer :skipped_count, null: false, default: 0
      t.datetime :started_at
      t.datetime :completed_at
      t.timestamps
    end

    create_table :whatsapp_broadcast_recipients do |t|
      t.references :whatsapp_broadcast, null: false, index: false
      t.references :contact, null: false, index: true
      t.string :phone, null: false
      t.integer :status, null: false, default: 0
      t.string :error
      t.bigint :message_id
      t.datetime :sent_at
      t.timestamps
    end
    add_index :whatsapp_broadcast_recipients, [:whatsapp_broadcast_id, :contact_id], unique: true, name: 'idx_wa_broadcast_recipients_unique'
    add_index :whatsapp_broadcast_recipients, [:whatsapp_broadcast_id, :status], name: 'idx_wa_broadcast_recipients_status'
  end
end
