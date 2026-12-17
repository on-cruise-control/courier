<script setup>
import { onMounted, ref, watch } from 'vue';
import { useRoute, useRouter } from 'vue-router';
import { useI18n } from 'vue-i18n';
import { useDebounceFn } from '@vueuse/core';
import { useAlert } from 'dashboard/composables';
import ExtensionUsersAPI from 'dashboard/api/extensionUsers';
import MetricCard from 'dashboard/routes/dashboard/settings/reports/components/overview/MetricCard.vue';
import Spinner from 'dashboard/components-next/spinner/Spinner.vue';
import Input from 'dashboard/components-next/input/Input.vue';
import Avatar from 'dashboard/components-next/avatar/Avatar.vue';
import PaginationFooter from 'dashboard/components-next/pagination/PaginationFooter.vue';

const ITEMS_PER_PAGE = 10;

const { t } = useI18n();
const route = useRoute();
const router = useRouter();

const users = ref([]);
const isFetching = ref(false);
const searchQuery = ref('');
const currentPage = ref(1);
const meta = ref({ count: 0, page_size: ITEMS_PER_PAGE });

const fetchUsers = async () => {
  isFetching.value = true;
  try {
    const { data } = await ExtensionUsersAPI.getUsers({
      page: currentPage.value,
      pageSize: ITEMS_PER_PAGE,
      search: searchQuery.value.trim(),
    });
    users.value = data.payload;
    meta.value = data.meta;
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

const onPageChange = page => {
  currentPage.value = page;
  fetchUsers();
};

watch(searchQuery, useDebounceFn(refetchFromFirstPage, 400));

// Avatar takes initials from the first letter of each of two words, so split the email after its first letter
const avatarName = user => `${user.email.charAt(0)} ${user.email.slice(1)}`;

const openUser = user => {
  router.push({
    name: 'extension_user_stats',
    params: { accountId: route.params.accountId, userId: user.id },
    state: { email: user.email },
  });
};

onMounted(fetchUsers);
</script>

<template>
  <MetricCard>
    <template #header>
      <div
        class="flex flex-col w-full col-span-full gap-3 sm:flex-row sm:items-center sm:justify-between"
      >
        <div class="flex flex-col min-w-0">
          <h5 class="mb-0 text-lg font-medium text-n-slate-12">
            {{ t('EXTENSION.STATS.USERS_TITLE') }}
          </h5>
          <span class="text-sm text-n-slate-11">
            {{ t('EXTENSION.STATS.USERS_DESCRIPTION') }}
          </span>
        </div>
        <Input
          v-model="searchQuery"
          type="search"
          :placeholder="t('EXTENSION.USERS.SEARCH_PLACEHOLDER')"
          class="w-full sm:w-64"
        />
      </div>
    </template>
    <div class="flex flex-col w-full min-w-0">
      <div v-if="isFetching" class="flex justify-center py-10">
        <Spinner />
      </div>
      <p
        v-else-if="!users.length"
        class="py-10 text-sm text-center text-n-slate-11"
      >
        {{ t('EXTENSION.USERS.EMPTY') }}
      </p>
      <ul v-else class="p-0 m-0 list-none divide-y divide-n-weak">
        <li v-for="user in users" :key="user.id">
          <button
            type="button"
            class="flex items-center w-full gap-3 px-2 py-3 text-left rounded-lg hover:bg-n-alpha-1"
            @click="openUser(user)"
          >
            <Avatar :name="avatarName(user)" :size="32" rounded-full />
            <span class="flex-1 min-w-0 text-sm break-all text-n-slate-12">
              {{ user.email }}
            </span>
            <span class="i-lucide-chevron-right size-4 text-n-slate-11" />
          </button>
        </li>
      </ul>
      <div v-if="meta.count > 0" class="mt-3">
        <PaginationFooter
          :current-page="currentPage"
          :total-items="meta.count"
          :items-per-page="meta.page_size"
          @update:current-page="onPageChange"
        />
      </div>
    </div>
  </MetricCard>
</template>
