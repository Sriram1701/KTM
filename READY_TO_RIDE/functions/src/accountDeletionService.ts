import { BackendValidationError } from './types';

export interface AccountDeletionStore {
  deleteUserFirestoreData(uid: string): Promise<void>;
}

export interface AuthUserDeleter {
  deleteAuthUser(uid: string): Promise<void>;
}

export interface DeleteUserAccountDeps {
  store: AccountDeletionStore;
  auth: AuthUserDeleter;
}

export interface DeleteUserAccountResult {
  deleted: boolean;
  alreadyDeleted: boolean;
}

function isAuthUserNotFoundError(err: unknown): boolean {
  if (!err || typeof err !== 'object') return false;
  const record = err as { code?: unknown; errorInfo?: { code?: unknown } };
  return (
    record.code === 'auth/user-not-found' ||
    record.errorInfo?.code === 'auth/user-not-found'
  );
}

/**
 * Deletes the authenticated user's Firestore data first, then deletes the
 * Firebase Authentication user. Purchase token ownership records and global
 * RTDN idempotency records are intentionally preserved for anti-fraud protection.
 */
export async function deleteUserAccountCore(
  uid: string | undefined | null,
  deps: DeleteUserAccountDeps
): Promise<DeleteUserAccountResult> {
  if (!uid || typeof uid !== 'string' || uid.trim().length === 0) {
    throw new BackendValidationError(
      'unauthenticated',
      'Firebase Authentication is required.'
    );
  }

  const targetUid = uid.trim();

  try {
    await deps.store.deleteUserFirestoreData(targetUid);
  } catch (err) {
    if (err instanceof BackendValidationError) throw err;
    throw new BackendValidationError(
      'unavailable',
      'Unable to delete user account data. Please try again.'
    );
  }

  try {
    await deps.auth.deleteAuthUser(targetUid);
  } catch (err) {
    if (isAuthUserNotFoundError(err)) {
      return { deleted: true, alreadyDeleted: true };
    }
    if (err instanceof BackendValidationError) throw err;
    throw new BackendValidationError(
      'unavailable',
      'Unable to complete authentication account deletion. Please try again.'
    );
  }

  return { deleted: true, alreadyDeleted: false };
}
