import { apiFetch } from '../services/api.js';

export const PHONE_10_REGEX = /^[0-9]{10}$/;
export const PRICE_6_REGEX = /^[0-9]{1,6}$/;
export const MAX_PRICE_VALUE = 999999;

/** Strip non-digits and optional +91 / 0 prefix for pre-filling 10-digit inputs. */
export function normalizePhone10(raw = '') {
  let digits = String(raw || '').replace(/\D/g, '');
  if (digits.length === 12 && digits.startsWith('91')) digits = digits.slice(2);
  else if (digits.length === 11 && digits.startsWith('0')) digits = digits.slice(1);
  return digits.slice(0, 10);
}

export function isValidPhone10(val = '') {
  return PHONE_10_REGEX.test(String(val || ''));
}

export function isValidPrice6(val, { min = 0 } = {}) {
  const s = String(val ?? '').trim();
  if (!PRICE_6_REGEX.test(s)) return false;
  const n = Number(s);
  return Number.isInteger(n) && n >= min && n <= MAX_PRICE_VALUE;
}

/** Attach live numeric-only input guard with hard character cap. */
export function bindDigitsOnly(el, maxLen) {
  if (!el || el.dataset.digitsBound === String(maxLen)) return;
  el.dataset.digitsBound = String(maxLen);
  el.setAttribute('inputmode', 'numeric');
  el.setAttribute('maxlength', String(maxLen));
  const sanitize = () => {
    const cleaned = String(el.value || '').replace(/\D/g, '').slice(0, maxLen);
    if (el.value !== cleaned) el.value = cleaned;
  };
  el.addEventListener('input', sanitize);
  el.addEventListener('paste', () => setTimeout(sanitize, 0));
  sanitize();
}

export async function fetchActiveCities() {
  try {
    const res = await apiFetch('/cities', { noCache: true });
    return (res?.items || [])
      .filter((c) => c && c.active !== false && String(c.name || '').trim())
      .sort((a, b) => String(a.name).localeCompare(String(b.name)));
  } catch {
    return [];
  }
}

export async function fetchActiveCategories() {
  try {
    const res = await apiFetch('/categories?limit=100', { noCache: true });
    return (res?.items || [])
      .filter((c) => c && String(c.status || 'active').toLowerCase() === 'active' && String(c.name || '').trim())
      .sort((a, b) => String(a.name).localeCompare(String(b.name)));
  } catch {
    return [];
  }
}

export function escapeOptionText(s = '') {
  return String(s).replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;').replace(/"/g, '&quot;');
}

export function buildCityOptionsHtml(cities, selected = '', placeholder = 'Select city...') {
  const sel = String(selected || '').trim();
  const names = cities.map((c) => (typeof c === 'string' ? c : c.name)).filter(Boolean);
  const opts = names.map((n) => `<option value="${escapeOptionText(n)}" ${n.toLowerCase() === sel.toLowerCase() ? 'selected' : ''}>${escapeOptionText(n)}</option>`);
  return `<option value="">${escapeOptionText(placeholder)}</option>${opts.join('')}`;
}

export function buildCategoryOptionsHtml(categories, selected = '', { valueKey = 'name', placeholder = '' } = {}) {
  const sel = String(selected || '').trim();
  const head = placeholder ? `<option value="">${escapeOptionText(placeholder)}</option>` : '';
  return (
    head +
    categories
      .map((c) => {
        const val = c[valueKey] || c.name;
        const isSel = String(val).toLowerCase() === sel.toLowerCase() || String(c.name).toLowerCase() === sel.toLowerCase();
        return `<option value="${escapeOptionText(val)}" data-name="${escapeOptionText(c.name)}" ${isSel ? 'selected' : ''}>${escapeOptionText(c.name)}</option>`;
      })
      .join('')
  );
}
