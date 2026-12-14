# One step of a running broadcast. Each run sends at most one message, then schedules the next run
# after a random pause. The run token makes sure only one chain of jobs drives a broadcast: starting,
# pausing or resuming issues a new token and older scheduled jobs just stop.
class WhatsappBroadcasts::SendJob < ApplicationJob
  queue_as :low

  def perform(broadcast_id, token)
    broadcast = WhatsappBroadcast.find_by(id: broadcast_id)
    return unless broadcast&.running? && broadcast.run_token == token

    wait = broadcast.with_lock do
      broadcast.running? && broadcast.run_token == token ? WhatsappBroadcasts::SendNextService.new(broadcast: broadcast).perform : nil
    end
    self.class.set(wait: wait.seconds).perform_later(broadcast_id, token) if wait
  end
end
