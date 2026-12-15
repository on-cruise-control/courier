/* global axios */
import ApiClient from './ApiClient';

class ExtensionUsersAPI extends ApiClient {
  constructor() {
    super('extension_users', { accountScoped: true });
  }

  getUsers({ status, page, pageSize, search }) {
    return axios.get(this.url, {
      params: {
        status: status || undefined,
        page,
        page_size: pageSize,
        search: search || undefined,
      },
    });
  }

  updateStatus({ id, status }) {
    return axios.patch(`${this.url}/${id}`, { status });
  }
}

export default new ExtensionUsersAPI();
