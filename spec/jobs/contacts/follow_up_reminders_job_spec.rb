require 'rails_helper'

RSpec.describe Contacts::FollowUpRemindersJob do
  let(:account) { create(:account) }
  let(:agent) { create(:user, account: account, role: :agent) }
  let(:inbox) { create(:inbox, account: account) }
  let(:contact) { create(:contact, account: account) }
  let!(:conversation) { create(:conversation, account: account, inbox: inbox, contact: contact) }

  def set_follow_up(time, pic: agent.id, note: 'Send Combo A price')
    contact.update!(additional_attributes: { 'follow_up_at' => time.utc.iso8601, 'pic_user_id' => pic, 'follow_up_note' => note })
  end

  it 'notifies the PIC once when the follow-up is due' do
    set_follow_up(10.minutes.ago)

    expect { described_class.perform_now }.to change { agent.notifications.follow_up_due.count }.by(1)
    notification = agent.notifications.follow_up_due.last
    expect(notification.primary_actor).to eq(conversation)
    expect(notification.push_message_body).to eq('Send Combo A price')
    expect(contact.reload.additional_attributes['follow_up_notified_at']).to eq(contact.additional_attributes['follow_up_at'])

    expect { described_class.perform_now }.not_to(change { agent.notifications.count })
  end

  it 'does nothing before the follow-up time' do
    set_follow_up(1.hour.from_now)
    expect { described_class.perform_now }.not_to(change { agent.notifications.count })
  end

  it 'skips follow-ups older than the lookback window' do
    set_follow_up(8.days.ago)
    expect { described_class.perform_now }.not_to(change { agent.notifications.count })
  end

  it 'arms a new reminder when the follow-up time changes' do
    set_follow_up(10.minutes.ago)
    described_class.perform_now
    attrs = contact.reload.additional_attributes.merge('follow_up_at' => 2.minutes.ago.utc.iso8601)
    contact.update!(additional_attributes: attrs)

    expect { described_class.perform_now }.to change { agent.notifications.follow_up_due.count }.by(1)
  end

  it 'ignores a PIC who is not in the account' do
    set_follow_up(10.minutes.ago, pic: create(:user).id)
    expect { described_class.perform_now }.not_to(change(Notification, :count))
  end
end
