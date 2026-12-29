/* global axios */
import ApiClient from './ApiClient';

class ExtensionStatsAPI extends ApiClient {
  constructor() {
    super('extension_stats', { accountScoped: true });
  }

  getStats({ fromDate, toDate, period, userId }) {
    return axios.get(this.url, {
      params: {
        from_date: fromDate,
        to_date: toDate,
        period,
        user_id: userId || undefined,
      },
    });
  }
}

export default new ExtensionStatsAPI();
