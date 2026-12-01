<script setup>
import { ref, watch } from 'vue';
import { useI18n } from 'vue-i18n';
import { useAccount } from 'dashboard/composables/useAccount';
import { useAlert } from 'dashboard/composables';
import SectionLayout from './SectionLayout.vue';
import NextButton from 'dashboard/components-next/button/Button.vue';
import Checkbox from 'dashboard/components-next/checkbox/Checkbox.vue';

const { t } = useI18n();
const { currentAccount, updateAccount } = useAccount();

const pushCrm = ref(false);
const pushSms = ref(false);
const isUpdating = ref(false);

watch(
  currentAccount,
  () => {
    const { push_booking_to_crm, send_booking_sms } =
      currentAccount.value?.settings || {};
    pushCrm.value = push_booking_to_crm !== false;
    pushSms.value = send_booking_sms !== false;
  },
  { deep: true, immediate: true }
);

const save = async () => {
  isUpdating.value = true;
  try {
    await updateAccount(
      {
        push_booking_to_crm: pushCrm.value,
        send_booking_sms: pushSms.value,
      },
      { silent: true }
    );
    useAlert(t('GENERAL_SETTINGS.FORM.BOOKING_INTEGRATION.API.SUCCESS'));
  } catch (error) {
    useAlert(t('GENERAL_SETTINGS.FORM.BOOKING_INTEGRATION.API.ERROR'));
  } finally {
    isUpdating.value = false;
  }
};
</script>

<template>
  <SectionLayout
    :title="t('GENERAL_SETTINGS.FORM.BOOKING_INTEGRATION.TITLE')"
    :description="t('GENERAL_SETTINGS.FORM.BOOKING_INTEGRATION.NOTE')"
    with-border
  >
    <form class="flex flex-col gap-4" @submit.prevent="save">
      <div class="flex flex-col items-start sm:flex-row gap-3">
        <label
          class="flex items-center gap-3 px-4 py-3 rounded-xl border cursor-pointer transition-colors"
          :class="
            pushCrm
              ? 'border-n-brand bg-n-brand/5'
              : 'border-n-weak hover:border-n-slate-7'
          "
        >
          <Checkbox v-model="pushCrm" />
          <span class="text-sm font-medium text-n-slate-12 whitespace-nowrap">
            {{ t('GENERAL_SETTINGS.FORM.BOOKING_INTEGRATION.PUSH_CRM') }}
          </span>
        </label>
        <label
          class="flex items-center gap-3 px-4 py-3 rounded-xl border cursor-pointer transition-colors"
          :class="
            pushSms
              ? 'border-n-brand bg-n-brand/5'
              : 'border-n-weak hover:border-n-slate-7'
          "
        >
          <Checkbox v-model="pushSms" />
          <span class="text-sm font-medium text-n-slate-12 whitespace-nowrap">
            {{ t('GENERAL_SETTINGS.FORM.BOOKING_INTEGRATION.PUSH_SMS') }}
          </span>
        </label>
      </div>
      <div>
        <NextButton
          type="submit"
          :label="t('GENERAL_SETTINGS.SUBMIT')"
          :is-loading="isUpdating"
        />
      </div>
    </form>
  </SectionLayout>
</template>
