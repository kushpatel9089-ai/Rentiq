import { requireAuth, apiFetch } from '../services/api.js';
import { renderSidebar } from '../components/sidebar.js';
import { renderHeader } from '../components/header.js';
import { escapeHtml } from '../utils/format.js';
import { formatPlainDate, loadStrings, plainError, t } from '../utils/i18n.js';

requireAuth();
renderSidebar('settings');
renderHeader({
  breadcrumb: 'Settings / Activity history',
  title: 'Activity history',
});

const body = document.getElementById('activityHistoryBody');

async function loadActivity() {
  await loadStrings().catch(() => {});
  body.innerHTML = '<div style="color:var(--text-muted);padding:14px;">Loading, please wait...</div>';
  try {
    const res = await apiFetch('/admin/activity-history?limit=120', { noCache: true });
    const items = res.items || [];
    if (!items.length) {
      body.innerHTML = `<div style="padding:24px;text-align:center;color:var(--text-secondary);">${escapeHtml(t('activity.empty', 'No activity has been recorded yet.'))}</div>`;
      return;
    }
    body.innerHTML = items.map((a) => `
      <div style="display:flex;flex-wrap:wrap;justify-content:space-between;align-items:center;gap:8px;padding:12px 14px;border:1px solid var(--border-card);border-radius:12px;background:#F8FAFC;">
        <div style="font-size:15px;font-weight:600;color:var(--text-primary);">${escapeHtml(a.message)}</div>
        <div style="font-size:13px;color:var(--text-muted);">${escapeHtml(formatPlainDate(a.createdAt) !== '—' ? formatPlainDate(a.createdAt) : a.ago || '')}</div>
      </div>
    `).join('');
  } catch (err) {
    body.innerHTML = `<div style="color:var(--status-rejected-text);padding:14px;">${escapeHtml(plainError(err))}</div>`;
  }
}

document.getElementById('refreshActivityBtn').onclick = () => loadActivity();
loadActivity();
