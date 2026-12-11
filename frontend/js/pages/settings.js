import { apiFetch, requireAuth } from '../services/api.js';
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
    promoGrid.innerHTML = (data.promos || [])
      .map((p) => `
        <div class="promo-tile">
          <div style="display:flex;justify-content:space-between;align-items:center;margin-bottom:4px;">
            <strong style="font-size:12.5px;">${escapeHtml(p.code)}</strong>
            <span class="badge badge-success" style="font-size:10px;padding:1px 6px;">Active</span>
          </div>
          <div style="font-size:11px;color:#9CA3AF;">${escapeHtml(p.discountText)} • ${p.usesCount} uses</div>
        </div>
      `)
      .join('');

    allAuditLogs = data.auditLogs || [];
    const auditList = document.getElementById('auditLogList');
    auditList.innerHTML = allAuditLogs
      .slice(0, 4)
      .map((l) => `<div class="audit-item">• ${escapeHtml(l.message)} · <span style="color:var(--text-muted);">${escapeHtml(l.ago || formatDateIST(l.createdAt, true))}</span></div>`)
      .join('');
  } catch (err) {
    showToast(err.message, 'error');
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

document.getElementById('saveAllBtn').onclick = async (e) => {
  const btn = e.currentTarget;
  btn.disabled = true;
  try {
    await apiFetch('/settings/controls', {
      method: 'PATCH',
      body: JSON.stringify({
        mandatoryUserKyc: document.getElementById('ctrlKyc').checked,
        providerAutoApprove: document.getElementById('ctrlAutoApprove').checked,
        instantUpiCheckout: document.getElementById('ctrlUpi').checked,
        qrOtpHandover: document.getElementById('ctrlQr').checked,
        emergencyMaintenance: document.getElementById('ctrlMaint').checked,
        minSecurityDeposit: Number(document.getElementById('ctrlMinDeposit').value),
      }),
    });
    showToast('Global platform controls saved');
    loadSettings();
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
  if (!title || !body) {
    showToast('Title and message body are required', 'error');
    return;
  }
  if (audience === 'city' && !city) {
    showToast('Please enter a target city', 'error');
    return;
  }
  try {
    await apiFetch('/notifications/broadcast', {
      method: 'POST',
      body: JSON.stringify({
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
      }),
    });
    showToast(scheduleAt ? 'Broadcast scheduled' : 'Broadcast sent');
    loadSettings();
  } catch (err) {
    showToast(err.message, 'error');
  }
}

document.getElementById('sendBroadcastBtn').onclick = () => dispatchBroadcast(null);
document.getElementById('scheduleBroadcastBtn').onclick = () => dispatchBroadcast('2026-12-10T09:00:00Z');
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
