import { frontendURL } from '../../../helper/URLHelper';
import ExtensionUsersIndex from './pages/ExtensionUsersIndex.vue';
import ExtensionProfileSettings from './pages/ExtensionProfileSettings.vue';

// `extension: true` marks routes available to extension accounts (see routes/index.js)
const meta = {
  permissions: ['administrator', 'agent', 'custom_role'],
  extension: true,
};

const routes = [
  {
    path: frontendURL('accounts/:accountId/marketplace/users'),
    name: 'extension_users_index',
    meta,
    component: ExtensionUsersIndex,
  },
  {
    path: frontendURL('accounts/:accountId/marketplace/profile'),
    name: 'extension_profile_settings',
    meta,
    component: ExtensionProfileSettings,
  },
];

export default {
  routes,
};
