class Api::V1::Accounts::SalesDashboardController < Api::V1::Accounts::BaseController
  # Administrators see the whole team; agents see only their own chats and customers.
  def show
    authorize Contact, :index?
    dashboard = SalesDashboard.new(Current.account, time_zone: params[:timezone].presence || 'Asia/Kuala_Lumpur', user_id: scoped_user_id)
    render json: { scope: scoped_user_id ? 'mine' : 'team', waiting: dashboard.waiting, sales: dashboard.sales }
  end

  private

  def scoped_user_id
    Current.account_user&.administrator? ? nil : Current.user.id
  end
end
