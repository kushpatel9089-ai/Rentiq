// Plain-language localization & formatting helper shared conceptually with /admin_app
const LANG_KEY = 'rentiq_admin_lang';
const cache = {};
let activeLang = (localStorage.getItem(LANG_KEY) === 'hi' ? 'hi' : 'en');
let dict = null;

export function getLang() {
  return activeLang;
}

export async function loadStrings(lang = activeLang) {
  const chosen = lang === 'hi' ? 'hi' : 'en';
  if (cache[chosen]) {
    dict = cache[chosen];
    activeLang = chosen;
    return dict;
  }
  try {
    const res = await fetch(`../i18n/strings_${chosen}.json`, { cache: 'no-cache' });
    if (!res.ok) throw new Error('strings unavailable');
    cache[chosen] = await res.json();
    dict = cache[chosen];
    activeLang = chosen;
    return dict;
  } catch {
    return dict || {};
  }
}

export function setLang(lang) {
  const chosen = lang === 'hi' ? 'hi' : 'en';
  localStorage.setItem(LANG_KEY, chosen);
  activeLang = chosen;
  window.location.reload();
}

export function t(path, fallback = '') {
  const parts = String(path || '').split('.');
  let cur = dict;
  for (const p of parts) {
    if (cur && typeof cur === 'object' && p in cur) {
      cur = cur[p];
    } else {
      return fallback || path;
    }
  }
  return typeof cur === 'string' ? cur : (fallback || path);
}

export function formatRupees(value) {
  const num = Number(value || 0);
  if (Number.isNaN(num)) return '₹0';
  return '₹' + Math.round(num).toLocaleString('en-IN');
}

export function formatPlainDate(isoOrDate) {
  if (!isoOrDate) return '—';
  const d = isoOrDate instanceof Date ? isoOrDate : new Date(isoOrDate);
  if (Number.isNaN(d.getTime())) return '—';
  const months = ['Jan','Feb','Mar','Apr','May','Jun','Jul','Aug','Sep','Oct','Nov','Dec'];
  const day = d.getDate();
  const mon = months[d.getMonth()];
  const yr = d.getFullYear();
  let hr = d.getHours();
  const min = String(d.getMinutes()).padStart(2, '0');
  const ampm = hr >= 12 ? 'PM' : 'AM';
  hr = hr % 12 || 12;
  return `${day} ${mon} ${yr}, ${hr}:${min} ${ampm}`;
}

export function maskNumber(raw, visible = 4) {
  const s = String(raw || '').replace(/\s+/g, '');
  if (!s) return 'Not added';
  if (s.length <= visible) return '•'.repeat(4) + s;
  return '•••• ' + s.slice(-visible);
}

export function plainStatusMeta(rawStatus) {
  const key = String(rawStatus || '').trim().toLowerCase();
  const label = t(`status.${key}`, '');
  if (['verified', 'approved', 'live', 'active', 'resolved', 'completed'].includes(key)) {
    return { label: label || 'Done', cls: 'badge-success', icon: '✓' };
  }
  if (['pending', 'pending_review', 'open', 'investigating'].includes(key)) {
    return { label: label || 'Waiting', cls: 'badge-warning', icon: '◷' };
  }
  if (['rejected', 'blocked', 'suspended', 'banned', 'cancelled'].includes(key)) {
    return { label: label || 'Blocked', cls: 'badge-danger', icon: '!' };
  }
  return { label: label || 'Hidden', cls: 'badge-neutral', icon: '•' };
}

export function plainError(err) {
  const msg = String(err?.message || '').toLowerCase();
  if (msg.includes('network') || msg.includes('failed to fetch') || msg.includes('timeout')) {
    return t('errors.saveFailed', "We couldn't reach Rentiq. Check your internet and try again.");
  }
  if (msg.includes('401') || msg.includes('expired') || msg.includes('revoked')) {
    return t('errors.signedOut', 'You were signed out to keep your account safe. Please sign in again.');
  }
  if (msg.includes('403') || msg.includes('not allowed') || msg.includes('permission')) {
    return t('errors.notAllowed', 'This account is not allowed to do that.');
  }
  return t('errors.generic', 'Something went wrong. Please check your internet and try again.');
}

export function showHelpBubble(message) {
  const existing = document.getElementById('plainHelpBanner');
  if (existing) { existing.remove(); return; }
  const main = document.querySelector('.page-content');
  if (!main) return;
  const el = document.createElement('div');
  el.id = 'plainHelpBanner';
  el.className = 'plain-help-banner';
  el.innerHTML = `<span>${message}</span><button type="button" class="btn btn-outline btn-sm" id="closeHelpBannerBtn">Got it</button>`;
  main.prepend(el);
  el.querySelector('#closeHelpBannerBtn').onclick = () => el.remove();
}

export function maybeShowFirstTimeTour() {
  if (localStorage.getItem('rentiq_admin_tour_done') === '1') return;
  const steps = [
    [t('tour.step1Title', 'Welcome to your simpler Rentiq Admin'), t('tour.step1Body', 'Everything is grouped by daily jobs—no confusing technical words.')],
    [t('tour.step2Title', 'Start with Needs your attention'), t('tour.step2Body', 'Products, ID checks, money requests, and help requests waiting for you appear right on Home.')],
    [t('tour.step3Title', 'Need a quick hint?'), t('tour.step3Body', 'Tap the ? button on any page for a one-line explanation, or switch EN / हिं at the top.')],
  ];
  let idx = 0;
  const overlay = document.createElement('div');
  overlay.className = 'plain-tour-overlay';
  const render = () => {
    const [title, body] = steps[idx];
    const isLast = idx === steps.length - 1;
    overlay.innerHTML = `
      <div class="plain-tour-card" role="dialog" aria-modal="true">
        <div class="plain-tour-step">Step ${idx + 1} of ${steps.length}</div>
        <h3>${title}</h3>
        <p>${body}</p>
        <div class="plain-tour-actions">
          <button type="button" class="btn btn-outline" id="tourSkipBtn">${t('tour.skip', 'Skip tour')}</button>
          <button type="button" class="btn btn-primary" id="tourNextBtn">${isLast ? t('tour.done', "Got it, let's start") : t('tour.next', 'Next')}</button>
        </div>
      </div>`;
    overlay.querySelector('#tourSkipBtn').onclick = () => {
      localStorage.setItem('rentiq_admin_tour_done', '1');
      overlay.remove();
    };
    overlay.querySelector('#tourNextBtn').onclick = () => {
      if (isLast) {
        localStorage.setItem('rentiq_admin_tour_done', '1');
        overlay.remove();
      } else {
        idx += 1;
        render();
      }
    };
  };
  render();
  document.body.appendChild(overlay);
}
