<script setup>
import { computed, onMounted, ref, watch } from 'vue';
import { useI18n } from 'vue-i18n';
import { useRoute, useRouter } from 'vue-router';
import { useDebounceFn } from '@vueuse/core';
import { format, formatDistanceToNow } from 'date-fns';
import { useAlert } from 'dashboard/composables';
import { useAdmin } from 'dashboard/composables/useAdmin';
import ExtensionUsersAPI from 'dashboard/api/extensionUsers';
import Spinner from 'dashboard/components-next/spinner/Spinner.vue';
import TabBar from 'dashboard/components-next/tabbar/TabBar.vue';
import Input from 'dashboard/components-next/input/Input.vue';
import Avatar from 'dashboard/components-next/avatar/Avatar.vue';
import Switch from 'dashboard/components-next/switch/Switch.vue';
import Dialog from 'dashboard/components-next/dialog/Dialog.vue';
import PaginationFooter from 'dashboard/components-next/pagination/PaginationFooter.vue';

const ITEMS_PER_PAGE = 10;

const { t } = useI18n();
const route = useRoute();
const router = useRouter();
// Only administrators can change a user's status; agents get a read-only list
const { isAdmin } = useAdmin();

const users = ref([]);
const isFetching = ref(false);
const isUpdating = ref(false);
const statusFilter = ref('');
const searchQuery = ref('');
const currentPage = ref(1);
const meta = ref({ count: 0, page_size: ITEMS_PER_PAGE });
const dealershipName = ref('');
const pendingUser = ref(null);
const confirmDialogRef = ref(null);

const tabs = [
  { label: t('EXTENSION.USERS.TABS.ALL'), value: '' },
  { label: t('EXTENSION.USERS.STATUS.ACTIVE'), value: 'active' },
  { label: t('EXTENSION.USERS.STATUS.INACTIVE'), value: 'inactive' },
];
const activeTabIndex = computed(() =>
  tabs.findIndex(tab => tab.value === statusFilter.value)
);

const fetchUsers = async () => {
  isFetching.value = true;
  try {
    const { data } = await ExtensionUsersAPI.getUsers({
      status: statusFilter.value,
      page: currentPage.value,
      pageSize: ITEMS_PER_PAGE,
      search: searchQuery.value.trim(),
    });
    users.value = data.payload;
    meta.value = data.meta;
    // Name comes from the users list, so keep the last known one when a filter returns nothing
    dealershipName.value = data.meta.dealership_name || dealershipName.value;
  } catch (error) {
    useAlert(t('EXTENSION.USERS.FETCH_ERROR'));
  } finally {
    isFetching.value = false;
  }
};

const refetchFromFirstPage = () => {
  currentPage.value = 1;
  fetchUsers();
};

const onTabChange = tab => {
  statusFilter.value = tab.value;
  refetchFromFirstPage();
};

const onPageChange = page => {
  currentPage.value = page;
  fetchUsers();
};

watch(searchQuery, useDebounceFn(refetchFromFirstPage, 400));

const isActive = user => user.status === 'active';

// Administrators can open a user's stats by clicking their email
const openStats = user =>
  router.push({
    name: 'extension_user_stats',
    params: { accountId: route.params.accountId, userId: user.id },
    state: { email: user.email },
  });

const avatarName = user => `${user.email.charAt(0)} ${user.email.slice(1)}`;

const pendingActivate = computed(
  () => pendingUser.value && !isActive(pendingUser.value)
);

const askToggle = user => {
  pendingUser.value = user;
  confirmDialogRef.value.open();
};

const confirmToggle = async () => {
  const user = pendingUser.value;
  isUpdating.value = true;
  try {
    const { data } = await ExtensionUsersAPI.updateStatus({
      id: user.id,
      status: isActive(user) ? 'inactive' : 'active',
    });
    if (statusFilter.value && data.payload.status !== statusFilter.value) {
      // The user left the filtered list: step back if this page is now empty, then refetch
      if (users.value.length === 1 && currentPage.value > 1) {
        currentPage.value -= 1;
      }
      fetchUsers();
    } else {
      Object.assign(user, data.payload);
    }
    useAlert(t('EXTENSION.USERS.UPDATE_SUCCESS'));
  } catch (error) {
    useAlert(t('EXTENSION.USERS.UPDATE_ERROR'));
  } finally {
    isUpdating.value = false;
    confirmDialogRef.value.close();
  }
};

const lastLogin = user =>
  user.last_login_at
    ? formatDistanceToNow(new Date(user.last_login_at), { addSuffix: true })
    : t('EXTENSION.USERS.NEVER');

const joinedOn = user => format(new Date(user.created_at), 'MMM d');

const userMeta = user =>
  user.email_verified_at
    ? t('EXTENSION.USERS.VERIFIED_JOINED', { date: joinedOn(user) })
    : t('EXTENSION.USERS.JOINED', { date: joinedOn(user) });

const statusClass = user =>
  isActive(user)
    ? 'bg-n-teal-3 text-n-teal-11'
    : 'bg-n-slate-3 text-n-slate-11';

const statusLabel = user =>
  isActive(user)
    ? t('EXTENSION.USERS.STATUS.ACTIVE')
    : t('EXTENSION.USERS.STATUS.INACTIVE');

onMounted(fetchUsers);
</script>

<template>
  <section class="flex flex-col w-full h-full overflow-hidden bg-n-surface-1">
    <header class="px-4 md:px-6">
      <div
        class="flex flex-col w-full max-w-5xl gap-4 pt-8 pb-4 mx-auto md:pt-12 md:pb-6"
      >
        <div class="flex flex-col min-w-0">
          <span class="text-lg font-medium truncate md:text-xl text-n-slate-12">
            {{ t('EXTENSION.USERS.HEADER') }}
          </span>
          <span v-if="dealershipName" class="text-sm truncate text-n-slate-11">
            {{ dealershipName }}
          </span>
        </div>
        <div
          class="flex flex-col gap-3 sm:flex-row sm:items-center sm:justify-between"
        >
          <TabBar
            :tabs="tabs"
            :initial-active-tab="activeTabIndex"
            @tab-changed="onTabChange"
          />
          <Input
            v-model="searchQuery"
            type="search"
            :placeholder="t('EXTENSION.USERS.SEARCH_PLACEHOLDER')"
            class="w-full sm:w-64"
          />
        </div>
      </div>
    </header>
    <main class="flex-1 px-4 overflow-y-auto md:px-6">
      <div class="w-full max-w-5xl pb-6 mx-auto">
        <div v-if="isFetching" class="flex justify-center py-10">
          <Spinner />
        </div>
        <p
          v-else-if="!users.length"
          class="py-10 text-sm text-center text-n-slate-11"
        >
          {{ t('EXTENSION.USERS.EMPTY') }}
        </p>
        <template v-else>
          <!-- Mobile: stacked cards -->
          <ul class="flex flex-col gap-3 p-0 m-0 list-none md:hidden">
            <li
              v-for="user in users"
              :key="user.id"
              class="flex items-center gap-3 p-4 border rounded-lg border-n-weak"
            >
              <Avatar :name="avatarName(user)" :size="32" rounded-full />
              <div class="flex flex-col flex-1 min-w-0 gap-1">
                <span
                  class="text-sm font-medium break-all text-n-slate-12"
                  :class="{ 'cursor-pointer hover:underline': isAdmin }"
                  @click="isAdmin && openStats(user)"
                >
                  {{ user.email }}
                </span>
                <span class="text-xs text-n-slate-11">
                  {{ userMeta(user) }}
                </span>
                <span class="text-xs text-n-slate-11">
                  {{
                    t('EXTENSION.USERS.LAST_LOGIN_AT', {
                      time: lastLogin(user),
                    })
                  }}
                </span>
                <span
                  class="self-start px-2 py-0.5 text-xs rounded-md"
                  :class="statusClass(user)"
                >
                  {{ statusLabel(user) }}
                </span>
              </div>
              <Switch
                v-if="isAdmin"
                :model-value="isActive(user)"
                @update:model-value="askToggle(user)"
              />
            </li>
          </ul>
          <!-- Tablet and up: table -->
          <table class="hidden w-full text-sm md:table text-n-slate-12">
            <thead class="text-left text-n-slate-11">
              <tr class="border-b border-n-weak">
                <th class="px-4 py-3 font-normal">
                  {{ t('EXTENSION.USERS.TABLE.USER') }}
                </th>
                <th class="px-4 py-3 font-normal">
                  {{ t('EXTENSION.USERS.TABLE.LAST_LOGIN') }}
                </th>
                <th class="px-4 py-3 font-normal">
                  {{ t('EXTENSION.USERS.TABLE.STATUS') }}
                </th>
                <th v-if="isAdmin" class="px-4 py-3 font-normal">
                  {{ t('EXTENSION.USERS.TABLE.ACTIVE') }}
                </th>
              </tr>
            </thead>
            <tbody>
              <tr
                v-for="user in users"
                :key="user.id"
                class="border-b border-n-weak last:border-b-0"
              >
                <td class="px-4 py-3">
                  <div class="flex items-center gap-3 min-w-0">
                    <Avatar :name="avatarName(user)" :size="32" rounded-full />
                    <div class="flex flex-col min-w-0">
                      <span
                        class="break-all"
                        :class="{ 'cursor-pointer hover:underline': isAdmin }"
                        @click="isAdmin && openStats(user)"
                      >
                        {{ user.email }}
                      </span>
                      <span class="text-xs text-n-slate-11">
                        {{ userMeta(user) }}
                      </span>
                    </div>
                  </div>
                </td>
                <td class="px-4 py-3 text-n-slate-11">
                  {{ lastLogin(user) }}
                </td>
                <td class="px-4 py-3">
                  <span
                    class="px-2 py-0.5 text-xs rounded-md"
                    :class="statusClass(user)"
                  >
                    {{ statusLabel(user) }}
                  </span>
                </td>
                <td v-if="isAdmin" class="px-4 py-3">
                  <Switch
                    v-if="isAdmin"
                    :model-value="isActive(user)"
                    @update:model-value="askToggle(user)"
                  />
                </td>
              </tr>
            </tbody>
          </table>
        </template>
      </div>
    </main>
    <footer
      v-if="meta.count > 0"
      class="flex-shrink-0 px-4 pt-3 pb-20 md:px-6 md:pb-3"
    >
      <div class="w-full max-w-5xl mx-auto">
        <PaginationFooter
          :current-page="currentPage"
          :total-items="meta.count"
          :items-per-page="meta.page_size"
          @update:current-page="onPageChange"
        />
      </div>
    </footer>
    <Dialog
      ref="confirmDialogRef"
      :type="pendingActivate ? 'edit' : 'alert'"
      :title="
        pendingActivate
          ? t('EXTENSION.USERS.CONFIRM.ACTIVATE_TITLE')
          : t('EXTENSION.USERS.CONFIRM.DEACTIVATE_TITLE')
      "
      :description="
        pendingActivate
          ? t('EXTENSION.USERS.CONFIRM.ACTIVATE_DESCRIPTION', {
              email: pendingUser?.email,
            })
          : t('EXTENSION.USERS.CONFIRM.DEACTIVATE_DESCRIPTION', {
              email: pendingUser?.email,
            })
      "
      :confirm-button-label="
        pendingActivate
          ? t('EXTENSION.USERS.CONFIRM.ACTIVATE')
          : t('EXTENSION.USERS.CONFIRM.DEACTIVATE')
      "
      :is-loading="isUpdating"
      width="md"
      @confirm="confirmToggle"
    />
  </section>
</template>
