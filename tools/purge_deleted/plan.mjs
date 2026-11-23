export const GRACE_PERIOD_MS = 30 * 24 * 60 * 60 * 1000;

function timestampMillis(value) {
  if (value instanceof Date) return value.getTime();
  if (value && typeof value.toMillis === 'function') return value.toMillis();
  if (typeof value === 'number') return value;
  return null;
}

/** True at exactly 30 days and after; missing or invalid dates never qualify. */
export function isPurgeEligible(deletionRequestedAt, now) {
  const requestedAt = timestampMillis(deletionRequestedAt);
  const currentTime = timestampMillis(now);
  return requestedAt !== null && currentTime !== null &&
    currentTime - requestedAt >= GRACE_PERIOD_MS;
}

/** Return eligible users in request-date order without mutating the input. */
export function planPurgeUsers(users, now) {
  return users
    .filter((user) => isPurgeEligible(user.deletionRequestedAt, now))
    .slice()
    .sort((a, b) => {
      const byDate = timestampMillis(a.deletionRequestedAt) -
        timestampMillis(b.deletionRequestedAt);
      return byDate || String(a.uid).localeCompare(String(b.uid));
    })
    .map(({ uid, deletionRequestedAt }) => ({ uid, requestedAt: deletionRequestedAt }));
}

/** Document locations changed for one account; useful for review and tests. */
export function cleanupPlan(uid) {
  return {
    authUser: { uid, action: 'delete first' },
    userTree: { path: `users/${uid}`, action: 'recursiveDelete last' },
    counters: { collection: 'counters', documentIdPrefix: `${uid}_`, action: 'delete' },
    clinicFlags: { path: `clinics/*/flags/${uid}`, action: 'delete' },
    reports: { collection: 'reports', matchUid: uid, replaceUid: 'deleted' },
    feedback: { collection: 'feedback', matchUid: uid, replaceUid: 'deleted' },
  };
}

/**
 * True when the user signed in after asking to delete (Auth
 * metadata.lastSignInTime later than deletionRequestedAt): the grace period
 * was used to come back, so the account is kept even if the app hasn't
 * cleared the field yet. No Auth user (already deleted) = false.
 */
export function signedInAfterRequest(authUser, deletionRequestedAt) {
  const last = authUser?.metadata?.lastSignInTime;
  const requested = timestampMillis(deletionRequestedAt);
  if (!last || requested === null) return false;
  const lastMs = Date.parse(last);
  return Number.isFinite(lastMs) && lastMs > requested;
}

export function isAuthUserNotFound(error) {
  return error?.code === 'auth/user-not-found';
}

/** Auth first, then Firestore cleanup, then the audit log. */
export async function purgeOneUser(uid, dependencies) {
  const authUser = await dependencies.getAuthUser(uid);
  if (authUser?.customClaims?.admin) return { status: 'admin' };

  // Recheck immediately before deleting Auth; a recent sign-in may have cancelled deletion.
  const requestedAt = await dependencies.getDeletionRequestedAt(uid);
  if (!isPurgeEligible(requestedAt, dependencies.now())) {
    return { status: 'cancelled' };
  }
  if (signedInAfterRequest(authUser, requestedAt)) {
    return { status: 'signed_in', lastSignInTime: authUser.metadata.lastSignInTime };
  }

  try {
    await dependencies.deleteAuthUser(uid);
  } catch (error) {
    if (!isAuthUserNotFound(error)) throw error;
  }
  // Users doc goes last inside eraseFirestore, so a half-done user is found
  // again by the next run. Returns what was removed (counts only).
  const removed = (await dependencies.eraseFirestore(uid)) ?? {};
  await dependencies.writeAdminLog(uid, requestedAt, removed);
  return { status: 'purged', requestedAt, removed };
}
