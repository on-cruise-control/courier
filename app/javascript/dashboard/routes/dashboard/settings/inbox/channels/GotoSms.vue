<script setup>
import { ref, computed, watch, onMounted, onUnmounted } from 'vue';
import { useI18n } from 'vue-i18n';
import { useRoute, useRouter } from 'vue-router';
import { useAlert } from 'dashboard/composables';
import GotoChannel from 'dashboard/api/channel/gotoChannel';
import InboxesAPI from 'dashboard/api/inboxes';
import NextButton from 'dashboard/components-next/button/Button.vue';
import GotoConnectButton from 'dashboard/components-next/goto/GotoConnectButton.vue';

const { t } = useI18n();
const route = useRoute();
const router = useRouter();

const channelId = computed(() => route.query.goto_channel);
const lines = ref([]);
const selectedNumber = ref('');
const manualNumber = ref('');
const inboxName = ref('');
const isLoading = ref(false);
const isFetchingLines = ref(false);
const formError = ref('');
const showManual = ref(false);
// The user types their number when GoTo has none for them (or loading them fails), or ticks "Enter number manually".
const isManual = computed(
  () => showManual.value || (!isFetchingLines.value && !lines.value.length)
);
const phoneNumber = computed(() =>
  isManual.value ? manualNumber.value.trim() : selectedNumber.value
);
// The GoTo account of the picked number, so the inbox is linked to it. A typed number is searched in all of the user's accounts.
const accountKey = computed(() =>
  isManual.value
    ? undefined
    : lines.value.find(line => line.number === selectedNumber.value)
        ?.account_key
);
// Numbers are listed under the name of the GoTo account they belong to.
const accounts = computed(() =>
  Object.values(
    lines.value.reduce((groups, line) => {
      groups[line.account_key] ||= {
        key: line.account_key,
        name: line.account_name,
        lines: [],
      };
      groups[line.account_key].lines.push(line);
      return groups;
    }, {})
  )
);
const lineLabel = line =>
  line.name === line.number ? line.number : `${line.name} (${line.number})`;
// A native <option> can only hold text, so the loader is animated dots after the text.
const dots = ref(0);
const dotsTimer = setInterval(() => {
  dots.value = (dots.value + 1) % 4;
}, 400);
onUnmounted(() => clearInterval(dotsTimer));

// Every error keeps the user on this form so they can fix the number or pick another one.
const errorText = error =>
  ({
    phone_number_taken: t('INBOX_MGMT.ADD.SMS.GOTO.API.NUMBER_TAKEN'),
    name_taken: t('INBOX_MGMT.ADD.SMS.GOTO.API.NAME_TAKEN'),
    invalid_number: t('INBOX_MGMT.ADD.SMS.GOTO.API.INVALID_NUMBER'),
    number_not_found: t('INBOX_MGMT.ADD.SMS.GOTO.API.NUMBER_NOT_FOUND'),
    sms_not_enabled: t('INBOX_MGMT.ADD.SMS.GOTO.API.SMS_NOT_ENABLED'),
    no_texting_permission: t(
      'INBOX_MGMT.ADD.SMS.GOTO.API.NO_TEXTING_PERMISSION'
    ),
  })[error.response?.data?.error] ||
  t('INBOX_MGMT.ADD.SMS.GOTO.API.CREATE_ERROR');

// The chosen number (picked or typed) is checked against GoTo before the user creates the inbox.
const numberCheck = ref({ state: '', message: '' });
const resetCheck = () => {
  numberCheck.value = { state: '', message: '' };
};
const checkNumber = async (value, isCurrent, account) => {
  numberCheck.value = {
    state: 'checking',
    message: t('INBOX_MGMT.ADD.SMS.GOTO.ADD_NUMBER.CHECKING'),
  };
  try {
    await GotoChannel.lookup(channelId.value, value, account);
    if (!isCurrent()) return;
    numberCheck.value = {
      state: 'valid',
      message: t('INBOX_MGMT.ADD.SMS.GOTO.ADD_NUMBER.VALID'),
    };
  } catch (error) {
    if (!isCurrent()) return;
    numberCheck.value = { state: 'invalid', message: errorText(error) };
  }
};

// A typed number is checked shortly after the user stops typing.
let checkTimer;
watch(manualNumber, value => {
  // Only digits and one leading "+" are allowed in the field.
  const clean = value.replace(/[^\d+]/g, '').replace(/(?!^)\+/g, '');
  if (clean !== value) {
    manualNumber.value = clean;
    return;
  }
  clearTimeout(checkTimer);
  resetCheck();
  if (value.replace(/\D/g, '').length < 10) return;
  checkTimer = setTimeout(
    () =>
      checkNumber(value, () => isManual.value && value === manualNumber.value),
    600
  );
});
onUnmounted(() => clearTimeout(checkTimer));

const onNumberChange = () => {
  const value = selectedNumber.value;
  checkNumber(
    value,
    () => !isManual.value && value === selectedNumber.value,
    accountKey.value
  );
};

// Switching between the picker and the typed field shows the check for the field now in use.
watch(showManual, () => {
  resetCheck();
  if (!isManual.value && selectedNumber.value) onNumberChange();
});

const connect = async () => {
  isLoading.value = true;
  try {
    const { data } = await GotoChannel.authorization();
    window.location.href = data.url;
  } catch (error) {
    isLoading.value = false;
    useAlert(
      error.response?.data?.error || t('INBOX_MGMT.ADD.SMS.GOTO.API.ERROR')
    );
  }
};

const createInbox = async () => {
  isLoading.value = true;
  formError.value = '';
  try {
    const { data } = await GotoChannel.createInbox(channelId.value, {
      name: inboxName.value.trim(),
      phone_number: phoneNumber.value,
      account_key: accountKey.value,
    });
    InboxesAPI.syncServiceHours(data.id)
      .then(() => useAlert(t('INBOX_MGMT.SERVICE_HOURS.SYNC_SUCCESS')))
      .catch(() => useAlert(t('INBOX_MGMT.SERVICE_HOURS.SYNC_ERROR')));
    router.replace({
      name: 'settings_inboxes_add_agents',
      params: { page: 'new', inbox_id: data.id },
    });
  } catch (error) {
    isLoading.value = false;
    formError.value = errorText(error);
  }
};

onMounted(async () => {
  if (!channelId.value) return;
  isFetchingLines.value = true;
  try {
    const { data } = await GotoChannel.lines(channelId.value);
    lines.value = data.lines;
  } catch {
    lines.value = [];
  } finally {
    isFetchingLines.value = false;
  }
});
</script>

<template>
  <div class="flex flex-col gap-4 mt-4">
    <div
      v-if="!channelId"
      class="flex flex-col items-center justify-center py-12 text-center"
    >
      <GotoConnectButton :is-loading="isLoading" @click="connect" />
      <p class="py-6 text-sm text-n-slate-11">
        {{ t('INBOX_MGMT.ADD.SMS.GOTO.HELP') }}
      </p>
    </div>
    <form
      v-else
      class="flex flex-wrap flex-col mx-0"
      @submit.prevent="createInbox"
    >
      <label>
        {{ t('INBOX_MGMT.ADD.SMS.GOTO.INBOX_NAME.LABEL') }}
        <input
          v-model="inboxName"
          type="text"
          required
          :placeholder="t('INBOX_MGMT.ADD.SMS.GOTO.INBOX_NAME.PLACEHOLDER')"
        />
      </label>
      <label v-if="isManual">
        {{ t('INBOX_MGMT.ADD.SMS.GOTO.ADD_NUMBER.LABEL') }}
        <input
          v-model="manualNumber"
          type="tel"
          maxlength="16"
          required
          :placeholder="t('INBOX_MGMT.ADD.SMS.GOTO.ADD_NUMBER.PLACEHOLDER')"
        />
      </label>
      <label v-else>
        {{ t('INBOX_MGMT.ADD.SMS.GOTO.SELECT_NUMBER') }}
        <select v-model="selectedNumber" required @change="onNumberChange">
          <option value="" disabled>
            {{ t('INBOX_MGMT.ADD.SMS.GOTO.SELECT_NUMBER_PLACEHOLDER') }}
          </option>
          <option v-if="isFetchingLines" value="__loading" disabled>
            {{ t('INBOX_MGMT.ADD.SMS.GOTO.LOADING_NUMBERS')
            }}{{ '.'.repeat(dots) }}
          </option>
          <optgroup
            v-for="account in accounts"
            :key="account.key"
            :label="account.name"
          >
            <option
              v-for="line in account.lines"
              :key="line.number"
              :value="line.number"
            >
              {{ lineLabel(line) }}
            </option>
          </optgroup>
        </select>
      </label>
      <p
        v-if="numberCheck.message"
        class="-mt-2 text-sm"
        :class="{
          'text-n-slate-11': numberCheck.state === 'checking',
          'text-n-teal-11': numberCheck.state === 'valid',
          'text-n-ruby-11': numberCheck.state === 'invalid',
        }"
      >
        {{ numberCheck.message }}
      </p>
      <label
        v-if="lines.length"
        for="gotoManualNumber"
        class="flex items-center gap-2"
      >
        <input
          id="gotoManualNumber"
          v-model="showManual"
          type="checkbox"
          class="m-0"
        />
        {{ t('INBOX_MGMT.ADD.SMS.GOTO.ADD_NUMBER.MANUAL') }}
      </label>
      <p v-if="formError" class="text-sm text-n-ruby-11">
        {{ formError }}
      </p>
      <div class="w-full mt-4">
        <NextButton
          :is-loading="isLoading"
          type="submit"
          solid
          blue
          :disabled="numberCheck.state !== 'valid'"
          :label="t('INBOX_MGMT.ADD.SMS.GOTO.SUBMIT_BUTTON')"
        />
      </div>
    </form>
  </div>
</template>
