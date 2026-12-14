require 'rails_helper'

RSpec.describe WhatsappBroadcasts::SendJob do
  let(:broadcast) { instance_double(WhatsappBroadcast, running?: true, run_token: 'abc') }
  let(:service) { instance_double(WhatsappBroadcasts::SendNextService) }

  before do
    allow(WhatsappBroadcast).to receive(:find_by).with(id: 1).and_return(broadcast)
    allow(broadcast).to receive(:with_lock).and_yield
    allow(WhatsappBroadcasts::SendNextService).to receive(:new).and_return(service)
  end

  it 'schedules the next step after the pause the sender asked for' do
    allow(service).to receive(:perform).and_return(45)
    expect { described_class.perform_now(1, 'abc') }.to have_enqueued_job(described_class).with(1, 'abc')
  end

  it 'stops when the sender returns nil' do
    allow(service).to receive(:perform).and_return(nil)
    expect { described_class.perform_now(1, 'abc') }.not_to have_enqueued_job(described_class)
  end

  it 'ignores jobs from an older run' do
    expect { described_class.perform_now(1, 'old') }.not_to have_enqueued_job(described_class)
    expect(WhatsappBroadcasts::SendNextService).not_to have_received(:new)
  end
end
