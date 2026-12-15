export const ACCOUNT_TYPES = {
  COURIER: 'courier',
  EXTENSION: 'extension',
  COURIER_EXTENSION: 'courier_extension',
};

export const isExtensionOnlyAccount = account =>
  account?.account_type === ACCOUNT_TYPES.EXTENSION;

export const hasExtensionAccess = account =>
  [ACCOUNT_TYPES.EXTENSION, ACCOUNT_TYPES.COURIER_EXTENSION].includes(
    account?.account_type
  );
