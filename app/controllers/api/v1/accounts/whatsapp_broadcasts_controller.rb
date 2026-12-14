# WhatsApp broadcasts for numbers linked by QR code. Administrators only.
class Api::V1::Accounts::WhatsappBroadcastsController < Api::V1::Accounts::BaseController
  before_action :require_administrator
  before_action :set_broadcast, except: [:index, :create, :preview]

  def index
    @broadcasts = Current.account.whatsapp_broadcasts.includes(:inbox).order(created_at: :desc)
  end

  def show; end

  def create
    @broadcast = Current.account.whatsapp_broadcasts.create!(broadcast_params)
    render :show
  end

  def update
    return render_error('Pause the broadcast before editing it') if @broadcast.running?
    return render_error('A finished broadcast cannot be edited') if @broadcast.completed?

    @broadcast.update!(broadcast_params)
    render :show
  end

  def destroy
    return render_error('Pause the broadcast before deleting it') if @broadcast.running?

    @broadcast.destroy!
    head :no_content
  end

  def start
    return render_error('This broadcast has finished') if @broadcast.completed?

    WhatsappBroadcasts::StartService.new(broadcast: @broadcast).perform
    render :show
  end

  def pause
    @broadcast.update!(status: :paused, paused_reason: 'paused_by_user', run_token: nil) if @broadcast.running?
    render :show
  end

  # How many contacts a draft would reach: ?inbox_id=&label_names[]=&warm_only=
  def preview
    draft = Current.account.whatsapp_broadcasts.new(broadcast_params.slice(:inbox_id, :label_names, :warm_only))
    return render json: { count: 0 } if draft.inbox.blank?

    render json: { count: draft.audience.count }
  end

  private

  def require_administrator
    render json: { error: 'Only administrators can send broadcasts' }, status: :forbidden unless Current.account_user&.administrator?
  end

  def set_broadcast
    @broadcast = Current.account.whatsapp_broadcasts.find(params[:id])
  end

  def render_error(message)
    render json: { error: message }, status: :unprocessable_entity
  end

  def broadcast_params
    params.permit(:name, :inbox_id, :message_type, :content, :warm_only, :daily_cap, :min_delay_seconds, :max_delay_seconds,
                  :send_from_hour, :send_to_hour, :max_consecutive_failures, :media, poll_options: [], label_names: [])
  end
end
