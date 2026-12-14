# Hourly: copy each connected Shopee shop's recent orders into customers' purchase history.
class Shopee::OrderSyncJob < ApplicationJob
  queue_as :scheduled_jobs

  def perform(channel = nil)
    return Channel::Shopee.find_each { |c| self.class.perform_later(c) unless c.reauthorization_required? } if channel.nil?

    updated = Shopee::OrderSyncService.new(channel: channel).perform
    Rails.logger.info("[ShopeeOrderSync] channel #{channel.id}: #{updated} contacts updated")
  rescue Shopee::Client::Error => e
    # e.g. the Shopee app has no order permission, or the shop needs to be re-authorized.
    Rails.logger.warn("[ShopeeOrderSync] channel #{channel&.id}: #{e.message}")
  end
end
