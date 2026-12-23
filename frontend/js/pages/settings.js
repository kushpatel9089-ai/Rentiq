import { apiFetch, getFirebaseAuth, requireAuth } from '../services/api.js';
import { renderSidebar } from '../components/sidebar.js';
import { renderHeader } from '../components/header.js';
import { openModal } from '../components/modal.js';
import { showToast } from '../components/toast.js';
import { escapeHtml, formatDateIST } from '../utils/format.js';

if (!requireAuth()) throw new Error('Unauthorized');

let audience = 'all_users';
let allAuditLogs = [];
let sessionsUnsub = null;
let sessionsPollTimer = null;

renderSidebar('settings');
renderHeader({
  breadcrumb: 'System Control / Settings & Roles',
  title: 'System Control & Campaigns',
  statusPillHtml: `<span class="badge badge-success">• All Systems Operational</span>`,
  searchPlaceholder: 'Search settings, announcements...',
  actionsHtml: `
    <span style="font-size:12px;color:var(--text-muted);white-space:nowrap;">${formatDateIST(new Date().toISOString())}</span>
    <button type="button" class="btn btn-dark" id="saveAllBtn">✓ Save All Changes</button>
  `,
});

async function loadSettings() {
  try {
    const data = await apiFetch('/settings');
    const c = data.settings?.platformControls || {};
    document.getElementById('ctrlKyc').checked = !!c.mandatoryUserKyc;
    document.getElementById('ctrlAutoApprove').checked = !!c.providerAutoApprove;
    document.getElementById('ctrlUpi').checked = !!c.instantUpiCheckout;
    document.getElementById('ctrlQr').checked = !!c.qrOtpHandover;
    document.getElementById('ctrlMaint').checked = !!c.emergencyMaintenance;
    if (c.minSecurityDeposit) document.getElementById('ctrlMinDeposit').value = String(c.minSecurityDeposit);
    document.getElementById('lastModifiedText').textContent =
      `Last modified: ${data.settings?.lastModifiedText || '—'} by ${data.settings?.lastModifiedBy || 'Admin'}`;

    allAuditLogs = data.auditLogs || [];
    const auditList = document.getElementById('auditLogList');
    auditList.innerHTML = allAuditLogs.length
      ? allAuditLogs
          .slice(0, 6)
          .map((l) => `<div class="audit-item">• ${escapeHtml(l.message)} · <span style="color:var(--text-muted);">${escapeHtml(l.ago || formatDateIST(l.createdAt, true))}</span></div>`)
          .join('')
      : `<div class="audit-item" style="color:var(--text-muted);">No audit entries yet.</div>`;

    initRealtimeSessions();
  } catch (err) {
    showToast(err.message, 'error');
  }
}

function renderSessionRows(items) {
  const tbody = document.getElementById('sessionsTableBody');
  if (!tbody) return;
  const now = Date.now();
  const activeItems = items
    .filter((s) => !s.revoked && (!s.expiresAt || Date.parse(s.expiresAt) > now))
    .sort((a, b) => String(b.lastActiveAt || '').localeCompare(String(a.lastActiveAt || '')));

  if (!activeItems.length) {
    tbody.innerHTML = `<tr><td colspan="6" class="empty-state">No active sessions recorded.</td></tr>`;
    return;
  }
  const currentSid = localStorage.getItem('rentiq_session_id');
  tbody.innerHTML = activeItems
    .map((s) => `
      <tr>
        <td><strong>${escapeHtml(s.email || 'Admin')}</strong> ${s.id === currentSid ? '<span class="badge badge-success">Current</span>' : ''}</td>
        <td>${escapeHtml(s.device || 'Desktop')} • ${escapeHtml(s.browser || 'Browser')}</td>
        <td class="tabular-nums">${escapeHtml(s.ip || '—')}</td>
        <td>${formatDateIST(s.lastActiveAt, true)}</td>
        <td>${s.expiresAt ? formatDateIST(s.expiresAt, true) : '—'}</td>
        <td style="text-align:right;">
          <button type="button" class="btn btn-danger-outline btn-sm revoke-ses-btn" data-id="${escapeHtml(s.id)}">Revoke</button>
        </td>
      </tr>
    `)
    .join('');
  tbody.querySelectorAll('.revoke-ses-btn').forEach((btn) => {
    btn.onclick = async () => {
      try {
        await apiFetch(`/auth/sessions/${encodeURIComponent(btn.dataset.id)}/revoke`, { method: 'POST' });
        showToast('Session revoked');
        if (!sessionsUnsub) loadSessionsApi();
      } catch (err) {
        showToast(err.message, 'error');
      }
    };
  });
}

async function loadSessionsApi() {
  try {
    const res = await apiFetch('/auth/sessions', { skipCache: true });
    renderSessionRows(res.items || []);
  } catch {
    const tbody = document.getElementById('sessionsTableBody');
    if (tbody) tbody.innerHTML = `<tr><td colspan="6" class="empty-state">Unable to load active sessions.</td></tr>`;
  }
}

async function initRealtimeSessions() {
  const idleInput = document.getElementById('idleTimeoutInput');
  if (idleInput && !idleInput.dataset.bound) {
    idleInput.dataset.bound = '1';
    idleInput.value = localStorage.getItem('rentiq_idle_mins') || '30';
    idleInput.onchange = () => {
      const val = Math.max(5, Math.min(60, Number(idleInput.value || 30)));
      idleInput.value = String(val);
      localStorage.setItem('rentiq_idle_mins', String(val));
      showToast(`Inactivity auto-logout set to ${val} minutes`);
    };
  }
  if (sessionsUnsub || sessionsPollTimer) return;

  const statusEl = document.getElementById('sessionsLiveStatus');
  try {
    const auth = await getFirebaseAuth();
    if (auth) {
      await auth.authStateReady();
      if (auth.currentUser) {
        const mod = await import('https://www.gstatic.com/firebasejs/10.14.1/firebase-firestore.js');
        const db = mod.getFirestore(auth.app);
        const qRef = mod.collection(db, 'admin_sessions');
        sessionsUnsub = mod.onSnapshot(
          qRef,
          (snap) => {
            if (statusEl) statusEl.textContent = 'Live • Real-time Firestore session monitoring';
            renderSessionRows(snap.docs.map((d) => ({ id: d.id, ...d.data() })));
          },
          () => {
            if (statusEl) statusEl.textContent = 'Live • Auto-refreshing every 15s';
            loadSessionsApi();
            if (!sessionsPollTimer) sessionsPollTimer = setInterval(loadSessionsApi, 15000);
          }
        );
        return;
      }
    }
  } catch {
    // fallback below
  }
  if (statusEl) statusEl.textContent = 'Live • Auto-refreshing every 15s';
  loadSessionsApi();
  sessionsPollTimer = setInterval(loadSessionsApi, 15000);
}

window.addEventListener('pagehide', () => {
  if (sessionsUnsub) sessionsUnsub();
  if (sessionsPollTimer) clearInterval(sessionsPollTimer);
});

document.getElementById('viewAllLogsBtn').onclick = () => {
  openModal({
    title: 'Full Security Audit Log',
    bodyHtml: `
      <div style="max-height:300px;overflow-y:auto;">
        ${allAuditLogs.map((l) => `<div class="audit-item" style="border-bottom:1px solid var(--border-subtle);padding:8px 0;">• ${escapeHtml(l.message)} <span style="color:var(--text-muted);">(${escapeHtml(l.ago || formatDateIST(l.createdAt, true))})</span></div>`).join('') || '<div style="color:var(--text-muted);">No audit logs.</div>'}
      </div>
    `,
    confirmLabel: 'Close',
  });
};

function getControlsPayload() {
  return {
    mandatoryUserKyc: document.getElementById('ctrlKyc').checked,
    providerAutoApprove: document.getElementById('ctrlAutoApprove').checked,
    instantUpiCheckout: document.getElementById('ctrlUpi').checked,
    qrOtpHandover: document.getElementById('ctrlQr').checked,
    emergencyMaintenance: document.getElementById('ctrlMaint').checked,
    minSecurityDeposit: Number(document.getElementById('ctrlMinDeposit').value),
  };
}

async function savePlatformControls({ reload = false } = {}) {
  const payload = getControlsPayload();
  try {
    await apiFetch('/settings/controls', {
      method: 'PATCH',
      body: JSON.stringify(payload),
    });
  } catch (apiErr) {
    const msg = String(apiErr.message || '');
    if (!msg.includes('404') && !msg.includes('Not Found') && !msg.includes('405')) {
      throw apiErr;
    }
    const auth = await getFirebaseAuth();
    if (!auth) throw apiErr;
    const { getFirestore, doc, setDoc } = await import('https://www.gstatic.com/firebasejs/10.14.1/firebase-firestore.js');
    const db = getFirestore(auth.app);
    await setDoc(
      doc(db, 'settings', 'global'),
      {
        platformControls: payload,
        lastModifiedBy: auth.currentUser?.displayName || auth.currentUser?.email || 'Super Admin',
        lastModifiedText: 'just now',
      },
      { merge: true }
    );
  }
  const lm = document.getElementById('lastModifiedText');
  if (lm) lm.textContent = 'Last modified: just now by Super Admin';
  showToast('Global platform controls saved');
  if (reload) loadSettings();
}

['ctrlKyc', 'ctrlAutoApprove', 'ctrlUpi', 'ctrlQr', 'ctrlMaint', 'ctrlMinDeposit'].forEach((id) => {
  const el = document.getElementById(id);
  if (!el) return;
  el.addEventListener('change', async () => {
    const prev = el.type === 'checkbox' ? !el.checked : el.dataset.prevValue;
    try {
      await savePlatformControls({ reload: false });
      if (el.type !== 'checkbox') el.dataset.prevValue = el.value;
    } catch (err) {
      if (el.type === 'checkbox') el.checked = prev;
      else if (prev !== undefined) el.value = prev;
      showToast(err.message || 'Failed to save control', 'error');
    }
  });
  if (el.type !== 'checkbox') el.dataset.prevValue = el.value;
});

document.getElementById('saveAllBtn').onclick = async (e) => {
  const btn = e.currentTarget;
  btn.disabled = true;
  try {
    await savePlatformControls({ reload: true });
  } catch (err) {
    showToast(err.message, 'error');
  } finally {
    btn.disabled = false;
  }
};

document.getElementById('audienceTabs').addEventListener('click', (e) => {
  const btn = e.target.closest('.pill-tab');
  if (!btn) return;
  document.querySelectorAll('#audienceTabs .pill-tab').forEach((b) => b.classList.remove('active'));
  btn.classList.add('active');
  audience = btn.dataset.aud;
  document.getElementById('bcCityGroup').style.display = audience === 'city' ? 'block' : 'none';
});

async function dispatchBroadcast(scheduleAt = null) {
  const title = document.getElementById('bcTitle').value.trim();
  const body = document.getElementById('bcBody').value.trim();
  const city = document.getElementById('bcCityInput')?.value.trim() || '';
  if (title.length < 2 || body.length < 2) {
    showToast('Title and message body must be at least 2 characters', 'error');
    return false;
  }
  if (audience === 'city' && !city) {
    showToast('Please enter a target city', 'error');
    return false;
  }
  const sendBtn = document.getElementById('sendBroadcastBtn');
  const schedBtn = document.getElementById('scheduleBroadcastBtn');
  if (sendBtn) sendBtn.disabled = true;
  if (schedBtn) schedBtn.disabled = true;

  const payload = {
    audience,
    city,
    title,
    body,
    channels: {
      push: document.getElementById('chPush').checked,
      sms: false,
      email: document.getElementById('chEmail').checked,
    },
    scheduleAt,
  };

  try {
    try {
      await apiFetch('/notifications/broadcast', {
        method: 'POST',
        body: JSON.stringify(payload),
      });
    } catch (apiErr) {
      const msg = String(apiErr.message || '');
      if (!msg.includes('404') && !msg.includes('Not Found') && !msg.includes('405') && !msg.includes('Method Not Allowed')) {
        throw apiErr;
      }
      const auth = await getFirebaseAuth();
      if (!auth) throw apiErr;
      const { getFirestore, collection, addDoc } = await import('https://www.gstatic.com/firebasejs/10.14.1/firebase-firestore.js');
      const db = getFirestore(auth.app);
      const now = new Date().toISOString();
      await addDoc(collection(db, 'notifications'), {
        ...payload,
        type: 'broadcast',
        read: false,
        status: scheduleAt ? 'scheduled' : 'sent',
        createdAt: now,
      });
      await addDoc(collection(db, 'audit_logs'), {
        message: `Broadcast '${title}' (${scheduleAt ? 'scheduled' : 'sent'})`,
        createdAt: now,
      });
    }
    document.getElementById('bcTitle').value = '';
    document.getElementById('bcBody').value = '';
    if (document.getElementById('bcCityInput')) document.getElementById('bcCityInput').value = '';
    showToast(scheduleAt ? 'Broadcast scheduled' : 'Broadcast sent');
    loadSettings();
    return true;
  } catch (err) {
    showToast(err.message || 'Failed to send broadcast', 'error');
    return false;
  } finally {
    if (sendBtn) sendBtn.disabled = false;
    if (schedBtn) schedBtn.disabled = false;
  }
}

document.getElementById('sendBroadcastBtn').onclick = () => dispatchBroadcast(null);
document.getElementById('scheduleBroadcastBtn').onclick = () => {
  const title = document.getElementById('bcTitle').value.trim();
  const body = document.getElementById('bcBody').value.trim();
  if (title.length < 2 || body.length < 2) {
    showToast('Enter a title and message body first', 'error');
    return;
  }
  const tomorrow = new Date(Date.now() + 86400000);
  const defaultLocal = new Date(tomorrow.getTime() - tomorrow.getTimezoneOffset() * 60000).toISOString().slice(0, 16);
  openModal({
    title: 'Schedule Broadcast',
    bodyHtml: `
      <div class="form-group">
        <label class="form-label">Send Date &amp; Time</label>
        <input class="form-control" id="bcScheduleAt" type="datetime-local" value="${defaultLocal}">
      </div>
    `,
    confirmLabel: 'Schedule Broadcast',
    onConfirm: async (modal) => {
      const val = modal.querySelector('#bcScheduleAt').value;
      if (!val) {
        showToast('Please pick a date and time', 'error');
        return false;
      }
      return await dispatchBroadcast(new Date(val).toISOString());
    },
  });
};
document.getElementById('clearBroadcastBtn').onclick = () => {
  document.getElementById('bcTitle').value = '';
  document.getElementById('bcBody').value = '';
};

loadSettings();
