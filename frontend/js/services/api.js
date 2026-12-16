import { APP_CONFIG } from './config.js';

let firebaseAuthInstance = null;

export async function getFirebaseAuth() {
  if (!APP_CONFIG.firebaseConfig) return null;
  if (firebaseAuthInstance) return firebaseAuthInstance;
  const { initializeApp, getApps } = await import('https://www.gstatic.com/firebasejs/10.14.1/firebase-app.js');
  const { getAuth } = await import('https://www.gstatic.com/firebasejs/10.14.1/firebase-auth.js');
  const app = getApps().length ? getApps()[0] : initializeApp(APP_CONFIG.firebaseConfig);
  firebaseAuthInstance = getAuth(app);
  return firebaseAuthInstance;
}

export function getAuthToken() {
  return localStorage.getItem('rentiq_token') || '';
}

export function getAdminProfile() {
  try {
    return JSON.parse(localStorage.getItem('rentiq_admin') || 'null');
  } catch {
    return null;
  }
}

export function setSession(token, admin) {
  localStorage.setItem('rentiq_token', token);
  localStorage.setItem('rentiq_admin', JSON.stringify(admin));
}

export function clearSession(reason = '') {
  localStorage.removeItem('rentiq_token');
  localStorage.removeItem('rentiq_admin');
  localStorage.removeItem('rentiq_session_id');
  localStorage.setItem('rentiq_logout_sync', String(Date.now()));
  responseCache.clear();
  if (reason) {
    sessionStorage.setItem('rentiq_logout_reason', reason);
  }
}

function redirectToLogin(reason = '') {
  const inPages = window.location.pathname.includes('/pages/');
  const base = inPages ? '../index.html' : 'index.html';
  window.location.href = reason ? `${base}?reason=${encodeURIComponent(reason)}` : base;
}

let idleWatcherInitialized = false;

function initSessionGuards() {
  if (idleWatcherInitialized || !window.location.pathname.includes('/pages/')) return;
  idleWatcherInitialized = true;

  // Cross-tab logout sync
  const onStorage = (e) => {
    if ((e.key === 'rentiq_token' && !e.newValue) || e.key === 'rentiq_logout_sync') {
      redirectToLogin('session_expired');
    }
  };
  window.addEventListener('storage', onStorage);

  // Configurable inactivity auto-logout (default 30 min, warning 1 min prior)
  const idleMinutes = Math.max(2, Number(localStorage.getItem('rentiq_idle_mins') || 30));
  const warnMs = (idleMinutes - 1) * 60 * 1000;
  const logoutMs = idleMinutes * 60 * 1000;
  let lastActivity = Date.now();
  let warned = false;

  const bumpActivity = () => {
    lastActivity = Date.now();
    warned = false;
  };
  ['mousemove', 'keydown', 'click', 'scroll'].forEach((evt) =>
    window.addEventListener(evt, bumpActivity, { passive: true })
  );

  const timer = setInterval(async () => {
    const idle = Date.now() - lastActivity;
    if (idle >= logoutMs) {
      clearInterval(timer);
      clearSession('inactivity');
      redirectToLogin('inactivity');
    } else if (idle >= warnMs && !warned) {
      warned = true;
      try {
        const { openModal } = await import('../components/modal.js');
        openModal({
          title: 'Session Expiring Soon',
          bodyHtml: '<p>You will be automatically logged out in <strong>1 minute</strong> due to inactivity.</p>',
          confirmLabel: 'Stay Signed In',
          onConfirm: () => {
            bumpActivity();
          },
        });
      } catch {
        // ignore if modal not available
      }
    }
  }, 15000);

  window.addEventListener('pagehide', () => {
    clearInterval(timer);
    window.removeEventListener('storage', onStorage);
  });
}

export function requireAuth() {
  const token = getAuthToken();
  if (!token) {
    redirectToLogin();
    return false;
  }
  initSessionGuards();
  return true;
}

async function getFreshToken() {
  const stored = getAuthToken();
  if (!stored || stored === 'demo-admin-token') return stored;
  try {
    const auth = await getFirebaseAuth();
    if (auth) {
      await auth.authStateReady();
      if (auth.currentUser) {
        const fresh = await auth.currentUser.getIdToken();
        if (fresh) {
          localStorage.setItem('rentiq_token', fresh);
          return fresh;
        }
      }
    }
  } catch {
    // Fallback to stored token if Firebase SDK fails
  }
  return stored;
}

const responseCache = new Map();
const CACHE_TTL_MS = 15000;

export function clearApiCache() {
  responseCache.clear();
}

export function createRequestController() {
  let controller = null;
  return () => {
    if (controller) controller.abort();
    controller = new AbortController();
    return controller.signal;
  };
}

export async function apiFetch(path, options = {}) {
  const method = (options.method || 'GET').toUpperCase();
  const useCache = method === 'GET' && !options.skipCache;

  if (useCache) {
    const hit = responseCache.get(path);
    if (hit && Date.now() - hit.ts < CACHE_TTL_MS) {
      return hit.data;
    }
  } else if (method !== 'GET') {
    responseCache.clear();
  }

  const token = await getFreshToken();
  const sid = localStorage.getItem('rentiq_session_id') || '';
  const headers = { ...(options.headers || {}) };
  if (!(options.body instanceof FormData) && !headers['Content-Type']) {
    headers['Content-Type'] = 'application/json';
  }
  if (token) {
    headers.Authorization = `Bearer ${token}`;
  }
  if (sid) {
    headers['X-Session-Id'] = sid;
  }

  const retryDelays = [2000, 4500];
  let res;
  for (let attempt = 0; attempt <= retryDelays.length; attempt++) {
    try {
      res = await fetch(`${APP_CONFIG.apiBaseUrl}${path}`, {
        ...options,
        headers,
      });
      if ([502, 503, 504].includes(res.status) && attempt < retryDelays.length) {
        await new Promise((r) => setTimeout(r, retryDelays[attempt]));
        continue;
      }
      break;
    } catch {
      if (attempt < retryDelays.length) {
        await new Promise((r) => setTimeout(r, retryDelays[attempt]));
        continue;
      }
      throw new Error(
        `Cannot reach Rentiq API at ${APP_CONFIG.apiBaseUrl}. Render may be waking up — retry in a few seconds.`
      );
    }
  }

  if (res.status === 401 || res.status === 403) {
    const reason = res.status === 403 ? 'unauthorized' : 'session_expired';
    clearSession(reason);
    redirectToLogin(reason);
    throw new Error(res.status === 403 ? 'Admin access required.' : 'Session expired. Please sign in again.');
  }

  if (!res.ok) {
    let msg = `Request failed (${res.status})`;
    try {
      const err = await res.json();
      msg = err.detail || err.message || msg;
    } catch {
      // ignore non-json
    }
    throw new Error(msg);
  }

  const contentType = res.headers.get('content-type') || '';
  const data = contentType.includes('text/csv') ? await res.text() : await res.json();
  if (useCache) {
    responseCache.set(path, { ts: Date.now(), data });
  }
  return data;
}
