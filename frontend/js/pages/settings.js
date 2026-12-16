import { apiFetch, getFirebaseAuth, requireAuth } from '../services/api.js';
import { renderSidebar } from '../components/sidebar.js';
import { renderHeader } from '../components/header.js';
import { openModal } from '../components/modal.js';
import { showToast } from '../components/toast.js';
import { escapeHtml, formatDateIST } from '../utils/format.js';

if (!requireAuth()) throw new Error('Unauthorized');

let audience = 'all_users';
let allAuditLogs = [];

renderSidebar('settings');
renderHeader({
  breadcrumb: 'System Control / Settings & Roles',
  title: 'System Control, Roles & Campaigns',
  statusPillHtml: `<span class="badge badge-success">• All Systems Operational</span>`,
  searchPlaceholder: 'Search settings, roles, promos...',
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
      `Last modified: ${data.settings?.lastModifiedText || '12 mins ago'} by ${data.settings?.lastModifiedBy || 'Aarav Shah'}`;

    const rolesBody = document.getElementById('rolesTableBody');
    const mark = (ok) => (ok ? '✓' : '🔒');
    rolesBody.innerHTML = (data.admins || [])
      .map((r) => `
        <tr>
          <td><strong>${escapeHtml(r.role)}</strong></td>
          <td>${mark(r.userControl)}</td>
          <td>${mark(r.providerKyc)}</td>
          <td>${mark(r.payouts)}</td>
          <td>${mark(r.disputes)}</td>
          <td>${mark(r.systemSettings)}</td>
          <td><span class="badge ${r.status === 'Full Access' ? 'badge-success' : 'badge-neutral'}">${escapeHtml(r.status)}</span></td>
        </tr>
      `)
      .join('');

    const promoGrid = document.getElementById('promoGrid');
    const promos = data.promos || [];
    promoGrid.innerHTML = promos.length
      ? promos
          .map((p) => `
            <div class="promo-tile">
              <div style="display:flex;justify-content:space-between;align-items:center;gap:6px;margin-bottom:4px;">
                <strong style="font-size:12.5px;overflow:hidden;text-overflow:ellipsis;white-space:nowrap;">${escapeHtml(p.code)}</strong>
                <div style="display:flex;align-items:center;gap:6px;flex-shrink:0;">
                  <span class="badge badge-success" style="font-size:10px;padding:1px 6px;">Active</span>
                  <button type="button" class="remove-promo-btn" data-id="${escapeHtml(p.id)}" data-code="${escapeHtml(p.code)}" title="Remove promo code" aria-label="Remove ${escapeHtml(p.code)}" style="background:transparent;border:1px solid rgba(255,255,255,0.16);color:#9CA3AF;border-radius:6px;width:20px;height:20px;line-height:18px;text-align:center;font-size:11px;cursor:pointer;padding:0;">✕</button>
                </div>
              </div>
              <div style="font-size:11px;color:#9CA3AF;">${escapeHtml(p.discountText || '')} • ${p.usesCount ?? 0} uses</div>
            </div>
          `)
          .join('')
      : `<div style="font-size:12px;color:#9CA3AF;">No active promo codes.</div>`;

    promoGrid.querySelectorAll('.remove-promo-btn').forEach((btn) => {
      btn.onclick = () => {
        const promoId = btn.dataset.id;
        const promoCode = btn.dataset.code;
        openModal({
          title: `Remove Promo Code — ${promoCode}`,
          bodyHtml: `<p>Are you sure you want to remove promo code <strong>${escapeHtml(promoCode)}</strong>? Users will no longer be able to apply it.</p>`,
          confirmLabel: 'Remove Promo',
          confirmVariant: 'btn-danger-soft',
          onConfirm: async () => {
            try {
              try {
                await apiFetch(`/promos/${encodeURIComponent(promoId)}`, { method: 'DELETE' });
              } catch (apiErr) {
                const msg = String(apiErr.message || '');
                if (!msg.includes('404') && !msg.includes('Not Found') && !msg.includes('405') && !msg.includes('Method Not Allowed')) {
                  throw apiErr;
                }
                const auth = await getFirebaseAuth();
                if (!auth) throw apiErr;
                const { getFirestore, doc, deleteDoc } = await import('https://www.gstatic.com/firebasejs/10.14.1/firebase-firestore.js');
                const db = getFirestore(auth.app);
                await deleteDoc(doc(db, 'promos', promoId));
              }
              showToast(`Promo code ${promoCode} removed`);
              loadSettings();
            } catch (err) {
              showToast(err.message || 'Failed to remove promo code', 'error');
              return false;
            }
          },
        });
      };
    });

    allAuditLogs = data.auditLogs || [];
    const auditList = document.getElementById('auditLogList');
    auditList.innerHTML = allAuditLogs
      .slice(0, 4)
      .map((l) => `<div class="audit-item">• ${escapeHtml(l.message)} · <span style="color:var(--text-muted);">${escapeHtml(l.ago || formatDateIST(l.createdAt, true))}</span></div>`)
      .join('');

    loadSessions();
  } catch (err) {
    showToast(err.message, 'error');
  }
}

async function loadSessions() {
  const tbody = document.getElementById('sessionsTableBody');
  if (!tbody) return;
  const idleInput = document.getElementById('idleTimeoutInput');
  if (idleInput) {
    idleInput.value = localStorage.getItem('rentiq_idle_mins') || '30';
    idleInput.onchange = () => {
      const val = Math.max(5, Math.min(120, Number(idleInput.value || 30)));
      localStorage.setItem('rentiq_idle_mins', String(val));
      showToast(`Inactivity auto-logout set to ${val} minutes`);
    };
  }
  try {
    const res = await apiFetch('/auth/sessions');
    const items = res.items || [];
    if (!items.length) {
      tbody.innerHTML = `<tr><td colspan="5" class="empty-state">No active sessions recorded.</td></tr>`;
      return;
    }
    const currentSid = localStorage.getItem('rentiq_session_id');
    tbody.innerHTML = items
      .map((s) => `
        <tr>
          <td><strong>${escapeHtml(s.email || 'Admin')}</strong> ${s.id === currentSid ? '<span class="badge badge-success">Current</span>' : ''}</td>
          <td>${escapeHtml(s.device || 'Desktop')} • ${escapeHtml(s.browser || 'Browser')}</td>
          <td class="tabular-nums">${escapeHtml(s.ip || '—')}</td>
          <td>${formatDateIST(s.lastActiveAt, true)}</td>
          <td style="text-align:right;">
            <button type="button" class="btn btn-danger-outline btn-sm revoke-ses-btn" data-id="${escapeHtml(s.id)}">Log out this session</button>
          </td>
        </tr>
      `)
      .join('');
    tbody.querySelectorAll('.revoke-ses-btn').forEach((btn) => {
      btn.onclick = async () => {
        try {
          await apiFetch(`/auth/sessions/${btn.dataset.id}/revoke`, { method: 'POST' });
          showToast('Session revoked');
          loadSessions();
        } catch (err) {
          showToast(err.message, 'error');
        }
      };
    });
  } catch {
    tbody.innerHTML = `<tr><td colspan="5" class="empty-state">Session tracking not enabled on backend.</td></tr>`;
  }
}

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
      sms: document.getElementById('chSms').checked,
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

document.getElementById('inviteAdminBtn').onclick = () => {
  openModal({
    title: 'Invite Admin Member',
    bodyHtml: `
      <div class="form-group"><label class="form-label">Name</label><input class="form-control" id="aName" required></div>
      <div class="form-group"><label class="form-label">Email</label><input class="form-control" id="aEmail" type="email" required></div>
      <div class="form-group">
        <label class="form-label">Role</label>
        <select class="form-control" id="aRole">
          <option value="kyc_officer">KYC Officer</option>
          <option value="finance_ops">Finance Ops</option>
          <option value="support_lead">Support Lead</option>
          <option value="super_admin">Super Admin</option>
        </select>
      </div>
    `,
    confirmLabel: 'Send Invite',
    onConfirm: async (modal) => {
      await apiFetch('/admins/invite', {
        method: 'POST',
        body: JSON.stringify({
          name: modal.querySelector('#aName').value.trim(),
          email: modal.querySelector('#aEmail').value.trim(),
          role: modal.querySelector('#aRole').value,
        }),
      });
      showToast('Admin invited');
      loadSettings();
    },
  });
};

document.getElementById('createPromoBtn').onclick = () => {
  openModal({
    title: 'Create Promo Code',
    bodyHtml: `
      <div class="form-group"><label class="form-label">Promo Code</label><input class="form-control" id="prCode" placeholder="LUX500" required></div>
      <div class="form-group"><label class="form-label">Display Text</label><input class="form-control" id="prText" placeholder="₹500 Off" required></div>
      <div class="form-group"><label class="form-label">Discount Value</label><input class="form-control" id="prVal" type="number" value="500"></div>
    `,
    confirmLabel: 'Create Promo',
    onConfirm: async (modal) => {
      await apiFetch('/promos', {
        method: 'POST',
        body: JSON.stringify({
          code: modal.querySelector('#prCode').value.trim(),
          discountText: modal.querySelector('#prText').value.trim(),
          discountValue: Number(modal.querySelector('#prVal').value),
        }),
      });
      showToast('Promo code created');
      loadSettings();
    },
  });
};

loadSettings();
