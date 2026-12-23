import { APP_CONFIG } from './config.js';

const SESSION_MAX_MS = 12 * 60 * 60 * 1000; // 12 hours default hard session TTL (overridden by server expiresAt)
const DEFAULT_IDLE_MINS = 30;
const HEARTBEAT_MS = 15 * 60 * 1000; // 15 min heartbeat to protect Firestore free-tier quota
const HEARTBEAT_SKIP_PAGE_MS = 10 * 60 * 1000; // skip page-load heartbeat if recently verified

let firebaseAuthInstance = null;
let authChannel = null;
let inMemoryToken = '';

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
  const { initializeApp, getApps } = await import('https://www.gstatic.com/firebasejs/10.14.1/firebase-app.js');
  const { getAuth } = await import('https://www.gstatic.com/firebasejs/10.14.1/firebase-auth.js');
  const app = getApps().length ? getApps()[0] : initializeApp(APP_CONFIG.firebaseConfig);
  firebaseAuthInstance = getAuth(app);
  return firebaseAuthInstance;
}

export function getAuthToken() {
  return inMemoryToken || sessionStorage.getItem('rentiq_token') || localStorage.getItem('rentiq_token') || '';
}

export function getAdminProfile() {
  try {
    return JSON.parse(localStorage.getItem('rentiq_admin') || 'null');
  } catch {
    return null;
  }
}

export function updateAdminProfile(admin) {
  localStorage.setItem('rentiq_admin', JSON.stringify(admin));
}

export function getIdleTimeoutMs() {
  const mins = Math.max(5, Math.min(60, Number(localStorage.getItem('rentiq_idle_mins') || DEFAULT_IDLE_MINS)));
  return mins * 60 * 1000;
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
  inMemoryToken = token || '';
  sessionStorage.setItem('rentiq_token', inMemoryToken);
  // Remove legacy localStorage bearer token so stale tokens never persist across sessions.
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
  inMemoryToken = '';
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
  responseCache.clear();
  if (reason) {
    sessionStorage.setItem('rentiq_logout_reason', reason);
  }
}

export async function logoutAndRedirect(reason = '') {
  const token = getAuthToken();
  const sid = localStorage.getItem('rentiq_session_id') || '';

  // Best-effort revoke active server session so Active Admin Sessions updates immediately.
  if (token && sid) {
    try {
      const controller = new AbortController();
      const t = setTimeout(() => controller.abort(), 2500);
      await fetch(`${APP_CONFIG.apiBaseUrl}/auth/sessions/${encodeURIComponent(sid)}/revoke`, {
        method: 'POST',
        headers: { Authorization: `Bearer ${token}`, 'X-Session-Id': sid },
        signal: controller.signal,
      });
      clearTimeout(t);
    } catch {
      // continue logout even if offline
    }
  }

  // Sign out Firebase Auth so reopening index.html after logout/expiry prompts login again.
  try {
    const auth = await getFirebaseAuth();
    if (auth && auth.currentUser) {
      const { signOut } = await import('https://www.gstatic.com/firebasejs/10.14.1/firebase-auth.js');
      await signOut(auth);
    }
  } catch {
    // ignore SDK sign-out errors
  }

  clearSession(reason);
  redirectToLogin(reason);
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

function redirectToLogin(reason = '') {
  const inPages = window.location.pathname.includes('/pages/');
  const base = inPages ? '../index.html' : 'index.html';
  const target = reason ? `${base}?reason=${encodeURIComponent(reason)}` : base;
  window.location.replace(target);
}

function showSessionWarningModal(onStay) {
  let backdrop = document.getElementById('sessionWarnModal');
  if (!backdrop) {
    backdrop = document.createElement('div');
    backdrop.id = 'sessionWarnModal';
    backdrop.className = 'modal-backdrop';
    backdrop.style.zIndex = '140';
    document.body.appendChild(backdrop);
  }
  backdrop.innerHTML = `
    <div class="modal-box" role="dialog" aria-modal="true" style="max-width:400px;">
      <div class="modal-header">
        <h3 class="card-title">Session Expiring Soon</h3>
      </div>
      <div class="modal-body">
        <p>You will be automatically logged out in <strong>1 minute</strong> due to inactivity. Any open form stays safe while you continue.</p>
      </div>
      <div class="modal-footer">
        <button type="button" class="btn btn-dark" id="staySignedInBtn">Stay Signed In</button>
      </div>
    </div>
  `;
  backdrop.classList.add('open');
  backdrop.querySelector('#staySignedInBtn').onclick = () => {
    backdrop.classList.remove('open');
    onStay();
  };
}

let idleWatcherInitialized = false;
let currentSessionUnsub = null;

function showAuthGateLoader() {
  let el = document.getElementById('rentiqAuthGate');
  if (!el) {
    el = document.createElement('div');
    el.id = 'rentiqAuthGate';
    el.style.cssText = 'position:fixed;inset:0;z-index:9999;background:var(--bg-canvas,#F6F7F9);display:flex;flex-direction:column;align-items:center;justify-content:center;gap:10px;font-family:inherit;color:var(--text-primary,#111827);';
    el.innerHTML = '<div style="width:28px;height:28px;border:3px solid var(--border-subtle,#E5E7EB);border-top-color:var(--bg-dark-card,#151618);border-radius:50%;animation:rentiqSpin .7s linear infinite;"></div><div style="font-size:13px;font-weight:500;color:var(--text-muted,#6B7280);">Verifying admin session...</div><style>@keyframes rentiqSpin{to{transform:rotate(360deg)}}</style>';
    document.body.appendChild(el);
  }
  const shell = document.querySelector('.app-shell');
  if (shell) shell.style.visibility = 'hidden';
}

function hideAuthGateLoader() {
  const el = document.getElementById('rentiqAuthGate');
  if (el) el.remove();
  const shell = document.querySelector('.app-shell');
  if (shell) shell.style.visibility = 'visible';
  document.documentElement.style.visibility = 'visible';
}

async function watchCurrentSessionDoc() {
  const sid = localStorage.getItem('rentiq_session_id') || '';
  if (!sid || currentSessionUnsub) return;
  try {
    const auth = await getFirebaseAuth();
    if (!auth || !auth.currentUser) return;
    const mod = await import('https://www.gstatic.com/firebasejs/10.14.1/firebase-firestore.js');
    if (typeof mod.doc !== 'function') return;
    const db = mod.getFirestore(auth.app);
    currentSessionUnsub = mod.onSnapshot(
      mod.doc(db, 'admin_sessions', sid),
      (snap) => {
        if (!snap.exists()) return;
        const data = snap.data() || {};
        if (data.revoked) {
          logoutAndRedirect('session_revoked');
        }
      },
      () => {
        // fallback heartbeat still enforces revocation server-side
      }
    );
  } catch {
    // fallback heartbeat enforces revocation
  }
}

async function sendSessionHeartbeat({ force = false } = {}) {
  const sid = localStorage.getItem('rentiq_session_id') || '';
  const lastHb = Number(localStorage.getItem('rentiq_last_heartbeat_at') || 0);
  if (!force && sid && lastHb && Date.now() - lastHb < HEARTBEAT_SKIP_PAGE_MS) {
    return true;
  }
  const token = await getFreshToken();
  if (!token) return false;
  try {
    const res = await fetch(`${APP_CONFIG.apiBaseUrl}/auth/sessions/register`, {
      method: 'POST',
      headers: {
        Authorization: `Bearer ${token}`,
        ...(sid ? { 'X-Session-Id': sid } : {}),
      },
    });
    if (res.status === 401 || res.status === 403) {
      await logoutAndRedirect(res.status === 403 ? 'unauthorized' : 'session_expired');
      return false;
    }
    if (res.ok) {
      const data = await res.json();
      if (data?.id) localStorage.setItem('rentiq_session_id', data.id);
      localStorage.setItem('rentiq_last_heartbeat_at', String(Date.now()));
      if (data?.expiresAt) {
        const expMs = Date.parse(data.expiresAt);
        if (!Number.isNaN(expMs)) {
          localStorage.setItem('rentiq_session_expires_at', String(expMs));
        }
      }
      return true;
    }
  } catch {
    // Allow brief network blips without kicking active admin mid-edit
  }
  return true;
}

async function verifyFirebaseSessionMatches() {
  const stored = getAuthToken();
  if (stored === 'demo-admin-token') return true;
  try {
    const auth = await getFirebaseAuth();
    if (!auth) return Boolean(stored);
    await auth.authStateReady();
    if (!auth.currentUser) {
      await logoutAndRedirect('session_expired');
      return false;
    }
    const fresh = await auth.currentUser.getIdToken();
    if (!fresh) {
      await logoutAndRedirect('session_expired');
      return false;
    }
    inMemoryToken = fresh;
    sessionStorage.setItem('rentiq_token', fresh);
    localStorage.removeItem('rentiq_token');
    return true;
  } catch {
    return Boolean(stored);
  }
}

function initSessionGuards() {
  if (idleWatcherInitialized || !window.location.pathname.includes('/pages/')) return;
  idleWatcherInitialized = true;

  // Cross-tab logout sync via BroadcastChannel + storage fallback
  const onStorage = (e) => {
    if ((e.key === 'rentiq_token' && !e.newValue) || e.key === 'rentiq_logout_sync') {
      redirectToLogin('session_expired');
    }
  };
  window.addEventListener('storage', onStorage);
  const bc = getAuthChannel();
  const onBcMsg = (e) => {
    if (e.data?.type === 'logout') {
      redirectToLogin(e.data.reason || 'session_expired');
    }
  };
  bc?.addEventListener('message', onBcMsg);

  // Throttled cross-tab persisted activity tracking
  let lastWrite = 0;
  let warned = false;
  const bumpActivity = () => {
    const now = Date.now();
    warned = false;
    if (now - lastWrite >= 5000) {
      lastWrite = now;
      localStorage.setItem('rentiq_last_activity', String(now));
    }
  };
  ['mousemove', 'keydown', 'click', 'scroll', 'input', 'touchstart'].forEach((evt) =>
    window.addEventListener(evt, bumpActivity, { passive: true })
  );

  // Gate page visibility behind loader until Firebase Auth + backend confirm session & admin role.
  showAuthGateLoader();
  verifyFirebaseSessionMatches()
    .then((ok) => (ok ? sendSessionHeartbeat() : false))
    .then((ok) => {
      if (ok) {
        hideAuthGateLoader();
        watchCurrentSessionDoc();
      }
    });

  const checkTimer = setInterval(async () => {
    const validity = getSessionValidity();
    if (!validity.valid) {
      clearInterval(checkTimer);
      clearInterval(heartbeatTimer);
      await logoutAndRedirect(validity.reason || 'session_expired');
      return;
    }
    const idleMs = getIdleTimeoutMs();
    const warnMs = Math.max(60 * 1000, idleMs - 60 * 1000);
    const lastAct = Number(localStorage.getItem('rentiq_last_activity') || Date.now());
    if (Date.now() - lastAct >= warnMs && !warned) {
      warned = true;
      showSessionWarningModal(() => {
        localStorage.setItem('rentiq_last_activity', String(Date.now()));
        lastWrite = Date.now();
        warned = false;
      });
    }
  }, 15000);

  const heartbeatTimer = setInterval(() => {
    if (document.visibilityState === 'visible') {
      sendSessionHeartbeat({ force: true });
    }
  }, HEARTBEAT_MS);

  window.addEventListener('pagehide', () => {
    clearInterval(checkTimer);
    clearInterval(heartbeatTimer);
    window.removeEventListener('storage', onStorage);
    bc?.removeEventListener('message', onBcMsg);
    if (currentSessionUnsub) {
      currentSessionUnsub();
      currentSessionUnsub = null;
    }
  });
}

export function requireAuth() {
  const validity = getSessionValidity();
  if (!validity.valid) {
    document.documentElement.style.visibility = 'hidden';
    logoutAndRedirect(validity.reason || 'session_expired');
    return false;
  }
  initSessionGuards();
  return true;
}

async function getFreshToken() {
  const stored = getAuthToken();
  if (stored === 'demo-admin-token') return stored;
  try {
    const auth = await getFirebaseAuth();
    if (auth) {
      await auth.authStateReady();
      if (auth.currentUser) {
        const fresh = await auth.currentUser.getIdToken();
        if (fresh) {
          inMemoryToken = fresh;
          sessionStorage.setItem('rentiq_token', fresh);
          localStorage.removeItem('rentiq_token');
          return fresh;
        }
      }
      return '';
    }
  } catch {
    // Fallback to stored token only if Firebase SDK transiently fails to load
  }
  return stored;
}

const responseCache = new Map();
const CACHE_TTL_MS = 60000; // 60s client cache to reduce Firestore reads on free tier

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

const QUOTA_BACKOFF_MS = [60000, 120000, 300000, 600000];
const QUOTA_BLOCK_KEY = 'rentiq_quota_blocked_until';
const QUOTA_FAILS_KEY = 'rentiq_quota_failures';

function getQuotaBlockedRemainingSec() {
  const until = Number(sessionStorage.getItem(QUOTA_BLOCK_KEY) || 0);
  const rem = Math.ceil((until - Date.now()) / 1000);
  return rem > 0 ? rem : 0;
}

function tripQuotaCircuit(retryAfterSec = 0) {
  const fails = Number(sessionStorage.getItem(QUOTA_FAILS_KEY) || 0);
  const idx = Math.min(fails, QUOTA_BACKOFF_MS.length - 1);
  const waitMs = Math.max(QUOTA_BACKOFF_MS[idx], Number(retryAfterSec || 0) * 1000);
  sessionStorage.setItem(QUOTA_FAILS_KEY, String(Math.min(fails + 1, QUOTA_BACKOFF_MS.length)));
  sessionStorage.setItem(QUOTA_BLOCK_KEY, String(Date.now() + waitMs));
  return Math.ceil(waitMs / 1000);
}

function clearQuotaCircuit() {
  sessionStorage.removeItem(QUOTA_BLOCK_KEY);
  sessionStorage.removeItem(QUOTA_FAILS_KEY);
}

export async function apiFetch(path, options = {}) {
  const method = (options.method || 'GET').toUpperCase();
  const skipCache = Boolean(options.skipCache || options.noCache);
  const useCache = method === 'GET' && !skipCache;

  if (useCache) {
    const hit = responseCache.get(path);
    if (hit && Date.now() - hit.ts < CACHE_TTL_MS) {
      return hit.data;
    }
  } else if (method !== 'GET') {
    responseCache.clear();
  }

  const quotaRem = getQuotaBlockedRemainingSec();
  if (quotaRem > 0) {
    throw new Error(
      `Firestore daily free-tier quota exceeded (429). Requests paused for ${quotaRem}s to protect quota (resets 1:30 PM IST).`
    );
  }

  const validity = getSessionValidity();
  if (!validity.valid) {
    await logoutAndRedirect(validity.reason || 'session_expired');
    throw new Error('Session expired. Please sign in again.');
  }

  const token = await getFreshToken();
  if (!token) {
    await logoutAndRedirect('session_expired');
    throw new Error('Session expired. Please sign in again.');
  }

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
        // Do not retry Firestore quota exhaustion (429 surfaced as 503).
        if (res.status === 503) {
          try {
            const peek = (await res.clone().text()).toLowerCase();
            if (peek.includes('quota') || peek.includes('429')) {
              const retryHdr = Number(res.headers.get('Retry-After') || 0);
              tripQuotaCircuit(retryHdr);
              break;
            }
          } catch {
            // fall through to normal retry
          }
        }
        await new Promise((r) => setTimeout(r, retryDelays[attempt]));
        continue;
      }
      if (res.status === 503) {
        try {
          const peek = (await res.clone().text()).toLowerCase();
          if (peek.includes('quota') || peek.includes('429')) {
            tripQuotaCircuit(Number(res.headers.get('Retry-After') || 0));
          }
        } catch {
          // ignore
        }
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

  if (res.status === 401) {
    await logoutAndRedirect('session_expired');
    throw new Error('Session expired, please log in again.');
  }
  if (res.status === 403) {
    let permMsg = 'You do not have permission for this action.';
    try {
      const errBody = await res.json();
      permMsg = errBody.detail || errBody.message || permMsg;
    } catch {
      // ignore non-json
    }
    throw new Error(permMsg);
  }

  if (!res.ok) {
    let msg = `Request failed (${res.status})`;
    try {
      const err = await res.json();
      if (Array.isArray(err.detail)) {
        msg = err.detail.map((d) => (typeof d === 'string' ? d : d?.msg || JSON.stringify(d))).join('; ');
      } else {
        msg = err.detail || err.message || msg;
      }
    } catch {
      // ignore non-json
    }
    throw new Error(msg);
  }

  clearQuotaCircuit();
  const contentType = res.headers.get('content-type') || '';
  const data = contentType.includes('text/csv') ? await res.text() : await res.json();
  if (useCache) {
    responseCache.set(path, { ts: Date.now(), data });
  }
  return data;
}
