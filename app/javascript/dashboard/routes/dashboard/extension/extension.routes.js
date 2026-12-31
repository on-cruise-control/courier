import { frontendURL } from '../../../helper/URLHelper';
import ExtensionUsersIndex from './pages/ExtensionUsersIndex.vue';
import ExtensionStatsIndex from './pages/ExtensionStatsIndex.vue';
import ExtensionProfileSettings from './pages/ExtensionProfileSettings.vue';

// `extension: true` marks routes available to extension accounts (see routes/index.js)
const meta = {
  permissions: ['administrator', 'agent', 'custom_role'],
  extension: true,
};

// The stats overview is open to everyone (agents only see their own stats), a single user's stats page is for administrators
const adminMeta = { ...meta, permissions: ['administrator'] };

const routes = [
  {
    path: frontendURL('accounts/:accountId/marketplace/users'),
    name: 'extension_users_index',
    meta,
    component: ExtensionUsersIndex,
  },
  {
    path: frontendURL('accounts/:accountId/marketplace/stats'),
    name: 'extension_stats_index',
    meta,
    component: ExtensionStatsIndex,
  },
  {
    path: frontendURL('accounts/:accountId/marketplace/stats/users/:userId'),
    name: 'extension_user_stats',
    meta: adminMeta,
    component: ExtensionStatsIndex,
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
