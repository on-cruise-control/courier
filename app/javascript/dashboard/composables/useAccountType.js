import { computed } from 'vue';
import { useAccount } from './useAccount';
import {
  isExtensionOnlyAccount,
  hasExtensionAccess,
} from 'dashboard/helper/accountType';

export function useAccountType() {
  const { currentAccount } = useAccount();

  const isExtensionOnly = computed(() =>
    isExtensionOnlyAccount(currentAccount.value)
  );
  const hasExtension = computed(() => hasExtensionAccess(currentAccount.value));

  return { isExtensionOnly, hasExtension };
}
