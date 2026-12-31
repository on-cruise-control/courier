<script setup>
import { computed, onMounted, ref, watch } from 'vue';
import { useRoute, useRouter } from 'vue-router';
import { useI18n } from 'vue-i18n';
import { differenceInCalendarDays, format, parse, subDays } from 'date-fns';
import { useAlert } from 'dashboard/composables';
import { useAdmin } from 'dashboard/composables/useAdmin';
import ExtensionStatsAPI from 'dashboard/api/extensionStats';
import WootDatePicker from 'dashboard/components/ui/DatePicker/DatePicker.vue';
import { DATE_RANGE_TYPES } from 'dashboard/components/ui/DatePicker/helpers/DatePickerHelper';
import { getUnixStartOfDay, getUnixEndOfDay } from 'helpers/DateHelper';
import {
  generateReportURLParams,
  parseReportURLParams,
} from 'dashboard/routes/dashboard/settings/reports/helpers/reportFilterHelper';
import ActiveFilterChip from 'dashboard/routes/dashboard/settings/reports/components/Filters/v3/ActiveFilterChip.vue';
import Avatar from 'dashboard/components-next/avatar/Avatar.vue';
import BackButton from 'dashboard/components/widgets/BackButton.vue';
import BarChart from 'shared/components/charts/BarChart.vue';
import Spinner from 'dashboard/components-next/spinner/Spinner.vue';
import ExtensionStatsUsersList from '../components/ExtensionStatsUsersList.vue';

const { t } = useI18n();
const route = useRoute();
const router = useRouter();

// A user id in the route shows that user's stats, otherwise the whole account's
const userId = computed(() => route.params.userId || '');
// Agents never see the account or the users list, the API returns only their own stats
const { isAdmin } = useAdmin();
const isUserView = computed(() => !!userId.value || !isAdmin.value);
// The email is only for the header; it is passed in the navigation state so it stays out of the URL
const userEmail = ref(window.history.state?.email || '');
// Avatar takes initials from the first letter of each of two words, so split the email after its first letter
const avatarName = computed(
  () => `${userEmail.value.charAt(0)} ${userEmail.value.slice(1)}`
);

const API_DATE_FORMAT = 'yyyy-MM-dd';
const PERIODS = { 1: 'daily', 2: 'weekly', 3: 'monthly' };

// Restore the filter from the URL so a refresh keeps the selected range
const urlParams = parseReportURLParams(route.query);
const dateRange = ref(
  urlParams.from && urlParams.to
    ? [new Date(urlParams.from * 1000), new Date(urlParams.to * 1000)]
    : [subDays(new Date(), 6), new Date()]
);
const rangeType = ref(urlParams.range || DATE_RANGE_TYPES.LAST_7_DAYS);

const days = computed(
  () => differenceInCalendarDays(dateRange.value[1], dateRange.value[0]) + 1
);

// Same rules as the Reports page: 7 days or less has no period choice, up to a month is day or week, longer adds month
const groupByOptions = computed(() => {
  const options = [
    { id: 1, name: t('REPORT.GROUPING_OPTIONS.DAY') },
    { id: 2, name: t('REPORT.GROUPING_OPTIONS.WEEK') },
    { id: 3, name: t('REPORT.GROUPING_OPTIONS.MONTH') },
  ];
  if (days.value <= 7) return options.slice(0, 1);
  return options.slice(0, days.value <= 31 ? 2 : 3);
});

const defaultGroupById = () => {
  if (days.value <= 7) return 1;
  return days.value <= 31 ? 2 : 3;
};

const groupById = ref(
  groupByOptions.value.some(option => option.id === urlParams.groupBy)
    ? urlParams.groupBy
    : defaultGroupById()
);
const showGroupByMenu = ref(false);

// The header shadow only shows once the content has scrolled under it
const isScrolled = ref(false);

const stats = ref(null);
const isFetching = ref(true);
const fetchFailed = ref(false);

// Only the latest request may update the page, so a slow older response can't overwrite newer data
let latestRequest = 0;

const fetchStats = async () => {
  latestRequest += 1;
  const requestId = latestRequest;
  isFetching.value = true;
  fetchFailed.value = false;
  try {
    const { data } = await ExtensionStatsAPI.getStats({
      fromDate: format(dateRange.value[0], API_DATE_FORMAT),
      toDate: format(dateRange.value[1], API_DATE_FORMAT),
      period: PERIODS[groupById.value],
      userId: userId.value,
    });
    if (requestId !== latestRequest) return;
    stats.value = data.payload;
    // Show the email passed via navigation right away, then silently sync it with the response
    if (data.payload.user_email) userEmail.value = data.payload.user_email;
  } catch (error) {
    if (requestId === latestRequest) {
      fetchFailed.value = true;
      stats.value = null;
      // Agents get the friendly empty state instead of an error toast
      if (isAdmin.value) useAlert(t('EXTENSION.STATS.FETCH_ERROR'));
    }
  } finally {
    if (requestId === latestRequest) isFetching.value = false;
  }
};

const updateURL = () => {
  router.replace({
    state: userEmail.value ? { email: userEmail.value } : undefined,
    query: {
      ...route.query,
      ...generateReportURLParams({
        from: getUnixStartOfDay(dateRange.value[0]),
        to: getUnixEndOfDay(dateRange.value[1]),
        range: rangeType.value,
        groupBy: groupById.value,
      }),
    },
  });
};

const onDateRangeChange = ([startDate, endDate, type]) => {
  dateRange.value = [startDate, endDate];
  rangeType.value = type || DATE_RANGE_TYPES.CUSTOM_RANGE;
  if (!groupByOptions.value.some(option => option.id === groupById.value)) {
    groupById.value = defaultGroupById();
  }
  updateURL();
  fetchStats();
};

const onGroupByChange = option => {
  groupById.value = option.id;
  showGroupByMenu.value = false;
  updateURL();
  fetchStats();
};

const METRICS = [
  { key: 'vehicles_posted', color: '#3a47b0', label: 'POSTED' },
  { key: 'vehicles_sold', color: '#0b9a3f', label: 'SOLD' },
  { key: 'vehicles_removed', color: '#c2410c', label: 'REMOVED' },
];

const metrics = computed(() =>
  METRICS.map(metric => ({
    ...metric,
    name: t(`EXTENSION.STATS.METRICS.${metric.label}`),
    value: stats.value?.totals?.[metric.key] ?? 0,
  }))
);

// Agents with nothing to show (no activity in the range, or no stats for their user) get a friendly message, admins keep seeing the zeros
const hasNoData = computed(
  () =>
    !isAdmin.value &&
    !isFetching.value &&
    (fetchFailed.value || metrics.value.every(metric => !metric.value))
);

// The API names each row's label by period: date (daily), week (weekly) or month (monthly)
const rowLabel = row => {
  if (row.date)
    return format(parse(row.date, API_DATE_FORMAT, new Date()), 'dd-MMM');
  if (row.month)
    return format(parse(row.month, 'yyyy-MM', new Date()), 'MMM-yyyy');
  return row.week.replace(/^(\d{2}-[A-Za-z]{3})-/, '$1 - ');
};

const chartData = computed(() => {
  const rows = stats.value?.data || [];
  return {
    labels: rows.map(rowLabel),
    datasets: metrics.value.map(metric => ({
      label: metric.name,
      data: rows.map(row => row[metric.key]),
      backgroundColor: metric.color,
      borderRadius: 4,
      maxBarThickness: 28,
    })),
  };
});

const chartOptions = {
  datasets: { bar: { barPercentage: 0.9, categoryPercentage: 0.8 } },
  plugins: { legend: { display: false } },
};

onMounted(() => {
  fetchStats();
});

// The account and user routes share this component, so Vue reuses it when moving between them: refetch and keep the filter in the URL
watch(userId, () => {
  userEmail.value = window.history.state?.email || '';
  updateURL();
  fetchStats();
});
</script>

<template>
  <section class="flex flex-col w-full h-full overflow-hidden bg-n-surface-1">
    <header class="relative z-10 px-4 md:px-6">
      <div
        class="flex flex-col w-full max-w-5xl gap-4 pt-8 pb-4 mx-auto transition-shadow md:pt-12 md:pb-6"
        :class="{ 'shadow-[0_6px_6px_-6px_rgba(0,0,0,0.15)]': isScrolled }"
      >
        <BackButton
          v-if="userId"
          compact
          :back-url="{ name: 'extension_stats_index' }"
        />
        <div class="flex items-center gap-3 min-w-0">
          <Avatar v-if="userEmail" :name="avatarName" :size="40" rounded-full />
          <div class="flex flex-col min-w-0">
            <span
              class="text-lg font-medium truncate md:text-xl text-n-slate-12"
            >
              {{ isUserView ? userEmail : t('EXTENSION.STATS.HEADER') }}
            </span>
            <span class="text-sm text-n-slate-11">
              {{
                isUserView
                  ? t('EXTENSION.STATS.USER_DESCRIPTION')
                  : t('EXTENSION.STATS.DESCRIPTION')
              }}
            </span>
          </div>
        </div>
        <div class="flex flex-wrap items-center gap-2">
          <WootDatePicker
            v-model:date-range="dateRange"
            v-model:range-type="rangeType"
            @date-range-changed="onDateRangeChange"
          />
          <ActiveFilterChip
            v-if="groupByOptions.length > 1"
            :id="groupById"
            :name="groupByOptions.find(option => option.id === groupById).name"
            type="groupBy"
            :options="groupByOptions"
            :active-filter-type="showGroupByMenu ? 'groupBy' : ''"
            :show-menu="showGroupByMenu"
            :placeholder="t('REPORT.GROUP_BY_FILTER_DROPDOWN_LABEL')"
            :enable-search="false"
            :show-clear-filter="false"
            @toggle-dropdown="showGroupByMenu = !showGroupByMenu"
            @close-dropdown="showGroupByMenu = false"
            @add-filter="onGroupByChange"
            @remove-filter="() => {}"
          />
        </div>
      </div>
    </header>
    <main
      class="flex flex-col flex-1 px-4 overflow-y-auto md:px-6"
      @scroll="isScrolled = $event.target.scrollTop > 0"
    >
      <div class="flex flex-col flex-1 w-full max-w-5xl gap-6 pb-6 mx-auto">
        <section
          v-if="hasNoData"
          class="flex flex-col items-center justify-center flex-1 gap-3 pb-16 text-center"
        >
          <span
            class="i-lucide-chart-no-axes-column size-16 text-n-slate-9 animate-bounce"
          />
          <h3 class="m-0 text-lg font-medium text-n-slate-12">
            {{ t('EXTENSION.STATS.EMPTY_TITLE') }}
          </h3>
          <p class="max-w-md m-0 text-sm text-n-slate-11">
            {{ t('EXTENSION.STATS.EMPTY_DESCRIPTION') }}
          </p>
        </section>
        <template v-else>
          <section>
            <h3 class="mb-2 text-sm font-semibold text-n-slate-12">
              {{
                isUserView
                  ? t('EXTENSION.STATS.USER_TITLE')
                  : t('EXTENSION.STATS.ACCOUNT_TITLE')
              }}
            </h3>
            <div class="grid grid-cols-1 gap-3 sm:grid-cols-3">
              <div
                v-for="metric in metrics"
                :key="metric.key"
                class="flex flex-col gap-2 px-5 py-4 shadow outline-1 outline outline-n-container rounded-xl bg-n-solid-2"
              >
                <span class="flex items-center gap-2 text-sm text-n-slate-11">
                  <span
                    class="inline-block rounded-sm size-2.5"
                    :style="{ backgroundColor: metric.color }"
                  />
                  {{ metric.name }}
                </span>
                <span class="text-2xl font-semibold text-n-slate-12">
                  {{ isFetching ? '-' : metric.value }}
                </span>
              </div>
            </div>
          </section>
          <section>
            <h3 class="mb-2 text-sm font-semibold text-n-slate-12">
              {{ t('EXTENSION.STATS.TREND_TITLE') }}
            </h3>
            <div
              class="px-6 py-5 shadow outline-1 outline outline-n-container rounded-xl bg-n-solid-2"
            >
              <div v-if="isFetching" class="flex justify-center py-10">
                <Spinner />
              </div>
              <template v-else>
                <div class="h-72">
                  <BarChart
                    :collection="chartData"
                    :chart-options="chartOptions"
                  />
                </div>
                <ul
                  class="flex flex-wrap justify-center gap-4 p-0 mt-3 mb-0 text-sm list-none text-n-slate-11"
                >
                  <li
                    v-for="metric in metrics"
                    :key="metric.key"
                    class="flex items-center gap-2"
                  >
                    <span
                      class="inline-block size-2.5 rounded-full"
                      :style="{ backgroundColor: metric.color }"
                    />
                    {{ metric.name }}
                  </li>
                </ul>
              </template>
            </div>
          </section>
        </template>
        <ExtensionStatsUsersList v-if="!isUserView" />
      </div>
    </main>
  </section>
</template>
