# Copies a Shopee shop's recent orders into the purchase history of the matching Chatwoot contact
# (contact.additional_attributes.purchases), so customers who chat on Shopee show what they bought.
#
# Orders are matched to contacts through the buyer's Shopee user id, which is the contact_inbox source_id
# of the shop's inbox (set when the buyer first chats). Buyers who never chatted are skipped.
# Each order is stored once (id "shopee-<order_sn>") and updated as its status changes; cancelled and
# returned orders are removed. A paid / shipped order moves the contact forward on the sales pipeline.
class Shopee::OrderSyncService
  WINDOW = 15.days # Shopee's maximum range per order-list call
  DAYS = 30
  DETAIL_BATCH = 50

  STATUS_MAP = {
    'UNPAID' => 'unpaid',
    'READY_TO_SHIP' => 'paid', 'PROCESSED' => 'paid', 'RETRY_SHIP' => 'paid',
    'SHIPPED' => 'shipped', 'TO_CONFIRM_RECEIVE' => 'shipped',
    'COMPLETED' => 'delivered'
  }.freeze
  STAGE_FOR_STATUS = { 'paid' => 'payment_made', 'shipped' => 'sent', 'delivered' => 'sent' }.freeze
  MALAYSIA = 'Asia/Kuala_Lumpur'.freeze

  pattr_initialize [:channel!, { days: DAYS }]

  # Returns how many contacts were updated.
  def perform
    orders = order_sns.each_slice(DETAIL_BATCH).flat_map { |sns| client.order_details(sns) }
    orders.group_by { |order| order['buyer_user_id'].to_s }.count do |buyer_id, buyer_orders|
      contact = contact_for(buyer_id)
      contact && apply(contact, buyer_orders)
    end
  end

  private

  def client
    @client ||= channel.client
  end

  def order_sns
    now = Time.current
    windows = (0...(days.days / WINDOW).ceil).map { |i| [now - ((i + 1) * WINDOW), now - (i * WINDOW)] }
    windows.flat_map { |from, to| order_sns_between(from.to_i, to.to_i) }.uniq
  end

  def order_sns_between(from, to)
    sns = []
    cursor = ''
    loop do
      page = client.order_list(from, to, cursor)
      sns.concat(Array(page['order_list']).map { |order| order['order_sn'] })
      break unless page['more'] && page['next_cursor'].present?

      cursor = page['next_cursor']
    end
    sns
  end

  def contact_for(buyer_id)
    return if buyer_id.blank?

    channel.inbox.contact_inboxes.find_by(source_id: buyer_id)&.contact
  end

  def apply(contact, orders)
    attrs = (contact.additional_attributes || {}).deep_dup
    purchases = Array(attrs['purchases'])
    orders.each { |order| purchases = merge_order(purchases, order) }
    purchases = purchases.sort_by { |p| p['date'].to_s }.reverse
    attrs['purchases'] = purchases
    advance_stage(attrs, purchases)
    return false if attrs == contact.additional_attributes

    contact.update!(additional_attributes: attrs)
    true
  end

  def merge_order(purchases, order)
    id = "shopee-#{order['order_sn']}"
    rest = purchases.reject { |p| p['id'] == id }
    status = STATUS_MAP[order['order_status']]
    return rest unless status # cancelled, in cancel, returned

    rest + [purchase_for(order, id, status)]
  end

  def purchase_for(order, id, status)
    items = Array(order['item_list'])
    {
      'id' => id, 'source' => 'shopee', 'order_sn' => order['order_sn'],
      'date' => Time.zone.at(order['create_time'].to_i).in_time_zone(MALAYSIA).to_date.iso8601,
      'item' => items.map { |i| item_label(i) }.join(', ').presence || "Shopee order #{order['order_sn']}",
      'quantity' => [items.sum { |i| i['model_quantity_purchased'].to_i }, 1].max,
      'amount' => order['total_amount'].to_f, 'payment_method' => 'shopee', 'status' => status, 'tracking' => ''
    }
  end

  def item_label(item)
    name = [item['item_name'], item['model_name'].presence && "(#{item['model_name']})"].compact.join(' ')
    qty = item['model_quantity_purchased'].to_i
    qty > 1 ? "#{name} ×#{qty}" : name
  end

  # Forward only, never for customers taken off the board.
  def advance_stage(attrs, purchases)
    current = attrs['pipeline_stage']
    target = furthest_stage(purchases)
    return if target.nil? || current == ContactPipeline::REMOVED
    return if (ContactPipeline::STAGES.index(current) || -1) >= ContactPipeline::STAGES.index(target)

    attrs['pipeline_stage'] = target
    attrs['pipeline_stage_at'] = Time.current.iso8601
  end

  def furthest_stage(purchases)
    purchases.filter_map { |p| p['source'] == 'shopee' && STAGE_FOR_STATUS[p['status']] }
             .max_by { |stage| ContactPipeline::STAGES.index(stage) }
  end
end
