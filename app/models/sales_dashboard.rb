# Numbers for the Sales dashboard page: chats waiting for a reply (per agent) and sales from the
# manual purchase records in contact.additional_attributes.purchases.
#
# `user_id` limits everything to one person (agents only see their own chats and customers).
class SalesDashboard
  WAITING_LIST_LIMIT = 20
  DAILY_DAYS = 14
  PAID_STATUSES = %w[paid shipped delivered].freeze

  def initialize(account, time_zone:, user_id: nil)
    @account = account
    @zone = ActiveSupport::TimeZone[time_zone] || ActiveSupport::TimeZone['Asia/Kuala_Lumpur']
    @user_id = user_id
  end

  def waiting
    scope = waiting_scope
    {
      agents: agent_rows(scope),
      unassigned: summary(scope.where(assignee_id: nil)),
      total: summary(scope),
      conversations: scope.includes(:contact, :assignee).order(:waiting_since).limit(WAITING_LIST_LIMIT).map { |c| waiting_row(c) }
    }
  end

  def sales
    rows = purchase_rows
    paid = rows.select { |r| r[:paid] }
    {
      today: totals(since(paid, today)),
      week: totals(since(paid, today.beginning_of_week)),
      month: totals(since(paid, today.beginning_of_month)),
      unpaid: totals(rows.reject { |r| r[:paid] }),
      by_pic: by_pic(since(paid, today.beginning_of_month)),
      daily: daily(paid)
    }
  end

  private

  def today
    @today ||= @zone.today
  end

  def since(rows, day)
    rows.select { |r| r[:date].between?(day, today) }
  end

  def daily(paid)
    sums = paid.group_by { |r| r[:date] }.transform_values { |rows| rows.sum { |r| r[:amount] }.round(2) }
    (DAILY_DAYS - 1).downto(0).map { |ago| today - ago }.map { |day| { date: day.iso8601, total: sums[day] || 0.0 } }
  end

  def waiting_scope
    scope = @account.conversations.open.where.not(waiting_since: nil)
    @user_id ? scope.where(assignee_id: @user_id) : scope
  end

  def summary(scope)
    { count: scope.count, oldest_waiting_since: scope.minimum(:waiting_since)&.to_i }
  end

  def agent_rows(scope)
    stats = scope.where.not(assignee_id: nil).group(:assignee_id)
                 .pluck(:assignee_id, Arel.sql('COUNT(*)'), Arel.sql('MIN(waiting_since)'))
    ids = stats.map(&:first)
    open_counts = @account.conversations.open.where(assignee_id: ids).group(:assignee_id).count
    users = @account.users.where(id: ids).index_by(&:id)
    rows = stats.filter_map { |user_id, count, oldest| agent_row(users[user_id], count, open_counts[user_id], oldest) }
    rows.sort_by { |row| -row[:waiting_count] }
  end

  def agent_row(user, waiting_count, open_count, oldest)
    return unless user

    { id: user.id, name: user.available_name, thumbnail: user.avatar_url, waiting_count: waiting_count,
      open_count: open_count.to_i, oldest_waiting_since: oldest&.to_i }
  end

  def waiting_row(conversation)
    { id: conversation.display_id, contact_name: conversation.contact&.name, assignee_name: conversation.assignee&.available_name,
      waiting_since: conversation.waiting_since.to_i, inbox_id: conversation.inbox_id }
  end

  def purchase_rows
    contacts = @account.contacts.where("jsonb_typeof(additional_attributes->'purchases') = 'array'")
    contacts = contacts.where("additional_attributes->>'pic_user_id' = ?", @user_id.to_s) if @user_id
    contacts.pluck(:additional_attributes).flat_map do |attrs|
      Array(attrs['purchases']).filter_map { |p| purchase_row(p, attrs['pic_user_id']) }
    end
  end

  def purchase_row(purchase, pic_user_id)
    date = Date.iso8601(purchase['date'].to_s)
    # Records saved before purchase statuses existed count as paid.
    { date: date, amount: purchase['amount'].to_f, pic_user_id: pic_user_id.presence&.to_i,
      paid: purchase['status'].blank? || PAID_STATUSES.include?(purchase['status']) }
  rescue Date::Error
    nil
  end

  def totals(rows)
    { total: rows.sum { |r| r[:amount] }.round(2), count: rows.size }
  end

  def by_pic(rows)
    users = @account.users.where(id: rows.filter_map { |r| r[:pic_user_id] }.uniq).index_by(&:id)
    pics = rows.group_by { |r| r[:pic_user_id] }.map { |pic_id, pic_rows| { id: pic_id, name: users[pic_id]&.available_name, **totals(pic_rows) } }
    pics.sort_by { |row| -row[:total] }
  end
end
