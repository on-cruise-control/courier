/* global axios */
import ApiClient from '../ApiClient';

class GotoChannel extends ApiClient {
  constructor() {
    super('channels/goto_channels', { accountScoped: true });
  }

  authorization() {
    return axios.post(`${this.url}/authorization`);
  }

  reauthorization(channelId) {
    return axios.post(`${this.url}/${channelId}/reauthorization`);
  }

  lines(channelId) {
    return axios.get(`${this.url}/${channelId}/lines`);
  }

  lookup(channelId, phoneNumber, accountKey) {
    return axios.get(`${this.url}/${channelId}/lookup`, {
      params: { phone_number: phoneNumber, account_key: accountKey },
    });
  }

  createInbox(channelId, payload) {
    return axios.put(`${this.url}/${channelId}`, payload);
  }
}

export default new GotoChannel();
