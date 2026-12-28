import { APP_CONFIG } from '../../../frontend/js/services/config.js';

const SESSION_MAX_MS = 12 * 60 * 60 * 1000;
const DEFAULT_IDLE_MINS = 30;
const FIREBASE_VERSION = '10.14.1';

export const REMEMBER_FLAG_KEY = 'rentiq_remember_device';
export const REMEMBER_EMAIL_KEY = 'rentiq_remember_email';

let firebaseAuthInstance = null;
let authChannel = null;

function getAuthChannel() {
  if (typeof BroadcastChannel === 'undefined') return null;
  if (!authChannel) {
    authChannel = new BroadcastChannel('rentiq_admin_auth');
  }
  return authChannel;
}

export async function getFirebaseAuth() {
  if (!APP_CONFIG.firebaseConfig) return null;
  if (firebaseAuthInstance) return firebaseAuthInstance;
  const appMod = await import(
    /* @vite-ignore */ `https://www.gstatic.com/firebasejs/${FIREBASE_VERSION}/firebase-app.js`
  );
  const authMod = await import(
    /* @vite-ignore */ `https://www.gstatic.com/firebasejs/${FIREBASE_VERSION}/firebase-auth.js`
  );
  const app = appMod.getApps().length
    ? appMod.getApps()[0]
    : appMod.initializeApp(APP_CONFIG.firebaseConfig);
  firebaseAuthInstance = authMod.getAuth(app);
  return firebaseAuthInstance;
}

export function getAuthToken() {
  return sessionStorage.getItem('rentiq_token') || localStorage.getItem('rentiq_token') || '';
}

function getIdleTimeoutMs() {
  const mins = Math.max(
    5,
    Math.min(60, Number(localStorage.getItem('rentiq_idle_mins') || DEFAULT_IDLE_MINS))
  );
  return mins * 60 * 1000;
}

export function getSessionValidity() {
  const token = getAuthToken();
  if (!token) return { valid: false, reason: '' };

  const now = Date.now();
  const expiresAt = Number(localStorage.getItem('rentiq_session_expires_at') || 0);
  const lastActivity = Number(localStorage.getItem('rentiq_last_activity') || 0);

  if (!expiresAt || now >= expiresAt) {
    return { valid: false, reason: 'session_expired' };
  }
  if (!lastActivity || now - lastActivity >= getIdleTimeoutMs()) {
    return { valid: false, reason: 'inactivity' };
  }
  return { valid: true, reason: '' };
}

export function setSession(token, admin, { expiresAtIso = '', sessionId = '' } = {}) {
  const now = Date.now();
  let expiresAtMs = now + SESSION_MAX_MS;
  if (expiresAtIso) {
    const parsed = Date.parse(expiresAtIso);
    if (!Number.isNaN(parsed)) {
      expiresAtMs = parsed;
    }
  }
  sessionStorage.setItem('rentiq_token', token || '');
  localStorage.removeItem('rentiq_token');
  localStorage.setItem('rentiq_admin', JSON.stringify(admin));
  localStorage.setItem('rentiq_login_at', String(now));
  localStorage.setItem('rentiq_session_expires_at', String(expiresAtMs));
  localStorage.setItem('rentiq_last_activity', String(now));
  if (sessionId) {
    localStorage.setItem('rentiq_session_id', sessionId);
  }
}

export function clearSession(reason = '') {
  sessionStorage.removeItem('rentiq_token');
  localStorage.removeItem('rentiq_token');
  localStorage.removeItem('rentiq_admin');
  localStorage.removeItem('rentiq_session_id');
  localStorage.removeItem('rentiq_last_heartbeat_at');
  localStorage.removeItem('rentiq_login_at');
  localStorage.removeItem('rentiq_session_expires_at');
  localStorage.removeItem('rentiq_last_activity');
  localStorage.setItem('rentiq_logout_sync', String(Date.now()));
  try {
    getAuthChannel()?.postMessage({ type: 'logout', reason: reason || 'session_expired' });
  } catch {
    // ignore BroadcastChannel failures
  }
  if (reason) {
    sessionStorage.setItem('rentiq_logout_reason', reason);
  }
}

export async function clearStaleFirebaseAuth(reason = '') {
  clearSession(reason);
  try {
    const auth = await getFirebaseAuth();
    if (auth && auth.currentUser) {
      const { signOut } = await import(
        /* @vite-ignore */ `https://www.gstatic.com/firebasejs/${FIREBASE_VERSION}/firebase-auth.js`
      );
      await signOut(auth);
    }
  } catch {
    // ignore signOut errors
  }
}

export function loadRememberedEmail() {
  if (localStorage.getItem(REMEMBER_FLAG_KEY) === '1') {
    return { remember: true, email: localStorage.getItem(REMEMBER_EMAIL_KEY) || '' };
  }
  return { remember: false, email: '' };
}

export function isValidEmail(val) {
  return /^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(String(val || '').trim());
}

export function friendlyAuthError(err) {
  const code = String(err?.code || '');
  if (
    code === 'auth/invalid-credential' ||
    code === 'auth/wrong-password' ||
    code === 'auth/user-not-found'
  ) {
    return 'Invalid email or password. Please verify your admin credentials.';
  }
  if (code === 'auth/invalid-email') return 'Please enter a valid admin email address.';
  if (code === 'auth/user-disabled') return 'This account has been disabled by an administrator.';
  if (code === 'auth/too-many-requests') {
    return 'Too many failed attempts. Please wait a few minutes and try again.';
  }
  if (code === 'auth/network-request-failed') {
    return 'Network error. Please check your internet connection.';
  }
  return err?.message || 'Invalid credentials or unauthorized account.';
}

export function prewarmBackend() {
  const healthUrl = `${APP_CONFIG.apiBaseUrl.replace(/\/api\/v1\/?$/, '')}/health`;
  fetch(healthUrl, { mode: 'cors' }).catch(() => {});
}

export async function checkExistingSession({ onExpired } = {}) {
  const tok = getAuthToken();
  const validity = getSessionValidity();
  if (!tok || !validity.valid) {
    if (tok && !validity.valid) {
      onExpired?.(
        validity.reason === 'inactivity'
          ? 'You were logged out due to inactivity. Please sign in again.'
          : 'Your session expired. Please sign in again.'
      );
    }
    await clearStaleFirebaseAuth(validity.reason);
    return false;
  }

  if (tok === 'demo-admin-token') {
    window.location.replace('pages/dashboard.html');
    return true;
  }

  try {
    const auth = await getFirebaseAuth();
    if (!auth) {
      await clearStaleFirebaseAuth('session_expired');
      return false;
    }
    await auth.authStateReady();
    if (!auth.currentUser) {
      await clearStaleFirebaseAuth('session_expired');
      return false;
    }
    const fresh = await auth.currentUser.getIdToken();
    const sid = localStorage.getItem('rentiq_session_id') || '';
    const vRes = await fetch(`${APP_CONFIG.apiBaseUrl}/auth/sessions/register`, {
      method: 'POST',
      headers: {
        Authorization: `Bearer ${fresh}`,
        ...(sid ? { 'X-Session-Id': sid } : {}),
      },
    });
    if (!vRes.ok) {
      onExpired?.('Your session expired or was revoked. Please sign in again.');
      await clearStaleFirebaseAuth('session_expired');
      return false;
    }
    const ses = await vRes.json();
    sessionStorage.setItem('rentiq_token', fresh);
    localStorage.removeItem('rentiq_token');
    localStorage.setItem('rentiq_last_activity', String(Date.now()));
    if (ses.id) localStorage.setItem('rentiq_session_id', ses.id);
    if (ses.expiresAt) {
      const expMs = Date.parse(ses.expiresAt);
      if (!Number.isNaN(expMs)) {
        localStorage.setItem('rentiq_session_expires_at', String(expMs));
      }
    }
    window.location.replace('pages/dashboard.html');
    return true;
  } catch {
    return false;
  }
}

async function verifyWithBackend(idToken, onRetry) {
  const delays = [2500, 5000];
  let res = null;
  for (let attempt = 0; attempt <= delays.length; attempt++) {
    const controller = new AbortController();
    const timer = setTimeout(() => controller.abort(), 45000);
    try {
      res = await fetch(`${APP_CONFIG.apiBaseUrl}/auth/verify`, {
        method: 'POST',
        headers: { Authorization: `Bearer ${idToken}` },
        signal: controller.signal,
      });
      clearTimeout(timer);
      if ([502, 503, 504].includes(res.status) && attempt < delays.length) {
        if (res.status === 503) {
          try {
            const peek = (await res.clone().text()).toLowerCase();
            if (peek.includes('quota') || peek.includes('429')) break;
          } catch {
            // fall through
          }
        }
        onRetry?.(attempt + 2, delays.length + 1);
        await new Promise((r) => setTimeout(r, delays[attempt]));
        continue;
      }
      break;
    } catch {
      clearTimeout(timer);
      if (attempt < delays.length) {
        onRetry?.(attempt + 2, delays.length + 1);
        await new Promise((r) => setTimeout(r, delays[attempt]));
        continue;
      }
      throw new Error(
        `Cannot reach API at ${APP_CONFIG.apiBaseUrl}. Render may still be waking up — wait 15s and try again.`
      );
    }
  }
  if (!res || !res.ok) {
    const body = res ? await res.json().catch(() => ({})) : {};
    throw new Error(
      body.detail || body.message || `Admin verification failed (${res?.status || 'network'})`
    );
  }
  const admin = await res.json();
  let sessionMeta = {};
  try {
    const sesRes = await fetch(`${APP_CONFIG.apiBaseUrl}/auth/sessions/register`, {
      method: 'POST',
      headers: { Authorization: `Bearer ${idToken}` },
    });
    if (sesRes.ok) {
      const ses = await sesRes.json();
      sessionMeta = {
        sessionId: ses.id || '',
        expiresAtIso: ses.expiresAt || '',
      };
    }
  } catch {
    // optional if backend lacks session endpoint
  }
  return { admin, sessionMeta };
}

export async function signInAdmin({ email, password, remember, onProgress }) {
  const auth = await getFirebaseAuth();
  if (auth) {
    const {
      signInWithEmailAndPassword,
      setPersistence,
      browserLocalPersistence,
      browserSessionPersistence,
    } = await import(
      /* @vite-ignore */ `https://www.gstatic.com/firebasejs/${FIREBASE_VERSION}/firebase-auth.js`
    );
    await setPersistence(auth, remember ? browserLocalPersistence : browserSessionPersistence);
    const cred = await signInWithEmailAndPassword(auth, email, password);
    const idToken = await cred.user.getIdToken();
    const { admin, sessionMeta } = await verifyWithBackend(idToken, (n, total) => {
      onProgress?.(`Waking server (${n}/${total})...`);
    });
    if (remember) {
      localStorage.setItem(REMEMBER_FLAG_KEY, '1');
      localStorage.setItem(REMEMBER_EMAIL_KEY, email);
    } else {
      localStorage.removeItem(REMEMBER_FLAG_KEY);
      localStorage.removeItem(REMEMBER_EMAIL_KEY);
    }
    setSession(idToken, admin, sessionMeta);
    return admin;
  }
  const { admin, sessionMeta } = await verifyWithBackend('demo-admin-token');
  setSession('demo-admin-token', admin, sessionMeta);
  return admin;
}

export async function requestPasswordReset(email) {
  const auth = await getFirebaseAuth();
  if (!auth) {
    throw new Error('Password reset requires live Firebase Authentication.');
  }
  const { sendPasswordResetEmail } = await import(
    /* @vite-ignore */ `https://www.gstatic.com/firebasejs/${FIREBASE_VERSION}/firebase-auth.js`
  );
  try {
    await sendPasswordResetEmail(auth, email);
  } catch (err) {
    if (String(err?.code || '') !== 'auth/user-not-found') {
      throw err;
    }
  }
  return `If an admin account exists for ${email}, a password reset link has been sent.`;
}
