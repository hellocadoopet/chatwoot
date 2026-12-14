/* global axios */
import ApiClient from './ApiClient';

class SalesDashboardAPI extends ApiClient {
  constructor() {
    super('sales_dashboard', { accountScoped: true });
  }

  get() {
    return axios.get(this.url, {
      params: { timezone: Intl.DateTimeFormat().resolvedOptions().timeZone },
    });
  }
}

export default new SalesDashboardAPI();
