require 'rails_helper'

RSpec.describe 'Captain products API', type: :request do
  let(:account) { create(:account) }
  let(:admin) { create(:user, account: account, role: :administrator) }
  let(:assistant) { create(:captain_assistant, account: account) }
  let(:product) { Captain::Product.create!(account: account, assistant: assistant, name: 'Herbal Spray') }

  it 'saves and returns price and stock, and clears them with null' do
    url = "/api/v1/accounts/#{account.id}/captain/assistants/#{assistant.id}/products/#{product.id}"
    patch url, params: { product: { price: 39.9, stock: 5 } }, headers: admin.create_new_auth_token, as: :json

    expect(response).to have_http_status(:success)
    expect(response.parsed_body.values_at('price', 'stock')).to eq([39.9, 5])

    patch url, params: { product: { price: nil, stock: nil } }, headers: admin.create_new_auth_token, as: :json
    expect(product.reload.attributes.values_at('price', 'stock')).to eq([nil, nil])
  end
end
