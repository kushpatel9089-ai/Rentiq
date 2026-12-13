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
  return localStorage.getItem('rentlux_token') || '';
}

export function getAdminProfile() {
  try {
    return JSON.parse(localStorage.getItem('rentlux_admin') || 'null');
  } catch {
    return null;
  }
}

export function setSession(token, admin) {
  localStorage.setItem('rentlux_token', token);
  localStorage.setItem('rentlux_admin', JSON.stringify(admin));
}

export function clearSession() {
  localStorage.removeItem('rentlux_token');
  localStorage.removeItem('rentlux_admin');
}

export function requireAuth() {
  const token = getAuthToken();
  if (!token) {
    const inPages = window.location.pathname.includes('/pages/');
    window.location.href = inPages ? '../index.html' : 'index.html';
    return false;
  }
  return true;
}

async function getFreshToken() {
  const stored = getAuthToken();
  if (!stored || stored === 'demo-admin-token') return stored;
  try {
    const auth = await getFirebaseAuth();
    if (auth && auth.currentUser) {
      const fresh = await auth.currentUser.getIdToken();
      if (fresh) {
        localStorage.setItem('rentlux_token', fresh);
        return fresh;
      }
    }
  } catch {
    // Fallback to stored token if Firebase SDK not ready yet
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
  const headers = { ...(options.headers || {}) };
  if (!(options.body instanceof FormData) && !headers['Content-Type']) {
    headers['Content-Type'] = 'application/json';
  }
  if (token) {
    headers.Authorization = `Bearer ${token}`;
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

  if (res.status === 401) {
    clearSession();
    const inPages = window.location.pathname.includes('/pages/');
    window.location.href = inPages ? '../index.html' : 'index.html';
    throw new Error('Session expired. Please sign in again.');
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
