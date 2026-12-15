<script setup>
import { ref } from 'vue';
import { useI18n } from 'vue-i18n';
import { useStore } from 'vuex';
import { useAlert } from 'dashboard/composables';
import { useMapGetter } from 'dashboard/composables/store';
import { useFontSize } from 'dashboard/composables/useFontSize';
import { useBranding } from 'shared/composables/useBranding';
import {
  clearCookiesOnLogout,
  parseAPIErrorResponse,
} from 'dashboard/store/utils/api';
import BackButton from 'dashboard/components/widgets/BackButton.vue';
import SectionLayout from 'dashboard/routes/dashboard/settings/account/components/SectionLayout.vue';
import UserProfilePicture from 'dashboard/routes/dashboard/settings/profile/UserProfilePicture.vue';
import UserBasicDetails from 'dashboard/routes/dashboard/settings/profile/UserBasicDetails.vue';
import FontSize from 'dashboard/routes/dashboard/settings/profile/FontSize.vue';
import ChangePassword from 'dashboard/routes/dashboard/settings/profile/ChangePassword.vue';
import ActiveSessions from 'dashboard/routes/dashboard/settings/profile/ActiveSessions.vue';

const { t } = useI18n();
const store = useStore();
const { currentFontSize, updateFontSize } = useFontSize();
const { replaceInstallationName } = useBranding();

const currentUser = useMapGetter('getCurrentUser');
const globalConfig = useMapGetter('globalConfig/get');

const avatarFile = ref('');
const avatarUrl = ref(currentUser.value.avatar_url);

const updateProfilePicture = ({ file, url }) => {
  avatarFile.value = file;
  avatarUrl.value = url;
};

const deleteProfilePicture = async () => {
  try {
    await store.dispatch('deleteAvatar');
    avatarUrl.value = '';
    avatarFile.value = '';
    useAlert(t('PROFILE_SETTINGS.AVATAR_DELETE_SUCCESS'));
  } catch (error) {
    useAlert(t('PROFILE_SETTINGS.AVATAR_DELETE_FAILED'));
  }
};

const updateProfile = async ({ name, email, displayName, phoneNumber }) => {
  const hasEmailChanged = currentUser.value.email !== email;
  try {
    await store.dispatch('updateProfile', {
      name,
      email,
      displayName,
      phone_number: phoneNumber,
      avatar: avatarFile.value,
    });
    useAlert(
      hasEmailChanged
        ? t('PROFILE_SETTINGS.AFTER_EMAIL_CHANGED')
        : t('PROFILE_SETTINGS.UPDATE_SUCCESS')
    );
    // Changing the email invalidates the session, so the user has to sign in again
    if (hasEmailChanged) clearCookiesOnLogout();
  } catch (error) {
    useAlert(
      parseAPIErrorResponse(error) || t('RESET_PASSWORD.API.ERROR_MESSAGE')
    );
  }
};
</script>

<template>
  <div class="flex-1 w-full h-full overflow-y-auto bg-n-surface-1">
    <div class="grid w-full max-w-2xl px-4 pb-24 mx-auto md:px-6 md:pb-8">
      <div class="flex flex-col gap-3 pt-6">
        <BackButton :back-url="{ name: 'extension_users_index' }" compact />
        <h1 class="text-lg font-medium md:text-xl text-n-slate-12">
          {{ t('PROFILE_SETTINGS.TITLE') }}
        </h1>
      </div>
      <SectionLayout title="" description="" class="!pt-4">
        <div class="flex flex-col gap-6">
          <UserProfilePicture
            :src="avatarUrl"
            :name="currentUser.name"
            @change="updateProfilePicture"
            @delete="deleteProfilePicture"
          />
          <UserBasicDetails
            :name="currentUser.name"
            :display-name="currentUser.display_name || ''"
            :email="currentUser.email"
            :phone-number="currentUser.phone_number || ''"
            :email-enabled="!globalConfig.disableUserProfileUpdate"
            @update-user="updateProfile"
          />
        </div>
      </SectionLayout>
      <SectionLayout
        with-border
        :title="t('PROFILE_SETTINGS.FORM.INTERFACE_SECTION.TITLE')"
        :description="
          replaceInstallationName(
            t('PROFILE_SETTINGS.FORM.INTERFACE_SECTION.NOTE')
          )
        "
      >
        <div class="flex flex-col items-start gap-6">
          <FontSize
            :value="currentFontSize"
            :label="
              t('PROFILE_SETTINGS.FORM.INTERFACE_SECTION.FONT_SIZE.TITLE')
            "
            :description="
              t('PROFILE_SETTINGS.FORM.INTERFACE_SECTION.FONT_SIZE.NOTE')
            "
            @change="updateFontSize"
          />
        </div>
      </SectionLayout>
      <SectionLayout
        v-if="!globalConfig.disableUserProfileUpdate"
        with-border
        :title="t('PROFILE_SETTINGS.FORM.PASSWORD_SECTION.TITLE')"
        description=""
      >
        <ChangePassword />
      </SectionLayout>
      <SectionLayout
        with-border
        :title="t('PROFILE_SETTINGS.FORM.SESSIONS_SECTION.TITLE')"
        :description="t('PROFILE_SETTINGS.FORM.SESSIONS_SECTION.NOTE')"
      >
        <ActiveSessions />
      </SectionLayout>
    </div>
  </div>
</template>
