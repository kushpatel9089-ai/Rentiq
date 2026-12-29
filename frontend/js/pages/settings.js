import { apiFetch, getFirebaseAuth, requireAuth } from '../services/api.js';
import { renderSidebar } from '../components/sidebar.js';
import { renderHeader } from '../components/header.js';
import { DEFAULT_PAGE_SIZE, paginateArray, renderPagination } from '../components/pagination.js';
import { isModalOpen, openModal } from '../components/modal.js';
import { showToast } from '../components/toast.js';
import { escapeHtml, formatDateIST } from '../utils/format.js';
import { buildCityOptionsHtml, fetchActiveCities } from '../utils/validation.js';

if (!requireAuth()) throw new Error('Unauthorized');

let audience = 'all_users';
let sessionsUnsub = null;
let sessionsPollTimer = null;
let pendingSessionsItems = null;
let sessionsPage = 1;
let lastActiveSessions = [];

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

const DEFAULT_MAINT_MSG =
  'We are performing scheduled maintenance to improve Rentiq. Please try again shortly.';

function updateHeaderMaintenancePill(enabled) {
  const pill = document.querySelector('.header-left .badge, .page-header .badge, header .badge');
  if (!pill) return;
  if (enabled) {
    pill.className = 'badge badge-warning';
    pill.textContent = '• Under Maintenance';
  } else {
    pill.className = 'badge badge-success';
    pill.textContent = '• All Systems Operational';
  }
}

async function loadSettings() {
  try {
    const data = await apiFetch('/settings');
    const c = data.settings?.platformControls || {};
    const maintEl = document.getElementById('ctrlMaint');
    const msgEl = document.getElementById('ctrlMaintMsg');
    const hintEl = document.getElementById('ctrlMaintCharHint');
    if (maintEl) maintEl.checked = !!c.emergencyMaintenance;
    if (msgEl) {
      msgEl.value = c.maintenanceMessage || '';
      if (hintEl) hintEl.textContent = `${msgEl.value.length} / 240 characters`;
    }
    updateHeaderMaintenancePill(!!c.emergencyMaintenance);

    initRealtimeSessions();
    loadBroadcastCities();
  } catch (err) {
    showToast(err.message, 'error');
  }
}

async function loadBroadcastCities() {
  const sel = document.getElementById('bcCityInput');
  if (!sel) return;
  const prev = sel.value;
  const cities = await fetchActiveCities();
  sel.innerHTML = buildCityOptionsHtml(cities, prev, 'Select city...');
}

window.addEventListener('rentiq:cities-updated', loadBroadcastCities);

function renderSessionRows(items) {
  const tbody = document.getElementById('sessionsTableBody');
  if (!tbody) return;
  if (isModalOpen()) {
    pendingSessionsItems = items;
    return;
  }
  const now = Date.now();
  const activeItems = items
    .filter((s) => !s.revoked && (!s.expiresAt || Date.parse(s.expiresAt) > now))
    .sort((a, b) => String(b.lastActiveAt || '').localeCompare(String(a.lastActiveAt || '')));
  lastActiveSessions = activeItems;

  if (!activeItems.length) {
    tbody.innerHTML = `<tr><td colspan="6" class="empty-state">No active sessions recorded.</td></tr>`;
    renderPagination(document.getElementById('sessionsFooter'), {
      page: 1,
      totalPages: 1,
      total: 0,
      label: 'sessions',
      onPageChange: () => {},
    });
    return;
  }
  const paged = paginateArray(activeItems, sessionsPage, DEFAULT_PAGE_SIZE);
  sessionsPage = paged.page;
  const currentSid = localStorage.getItem('rentiq_session_id');
  tbody.innerHTML = paged.items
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
  renderPagination(document.getElementById('sessionsFooter'), {
    page: paged.page,
    totalPages: paged.totalPages,
    total: paged.total,
    label: 'sessions',
    onPageChange: (next) => {
      sessionsPage = next;
      renderSessionRows(lastActiveSessions);
    },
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
        const qRef = mod.query
          ? mod.query(mod.collection(db, 'admin_sessions'), mod.where('revoked', '==', false), mod.limit(20))
          : mod.collection(db, 'admin_sessions');
        sessionsUnsub = mod.onSnapshot(
          qRef,
          (snap) => {
            if (statusEl) statusEl.textContent = 'Live • Real-time Firestore session monitoring';
            renderSessionRows(snap.docs.map((d) => ({ id: d.id, ...d.data() })));
          },
          () => {
            if (statusEl) statusEl.textContent = 'Live • Auto-refreshing every 60s';
            loadSessionsApi();
            if (!sessionsPollTimer) {
              sessionsPollTimer = setInterval(() => {
                if (document.visibilityState === 'visible') loadSessionsApi();
              }, 60000);
            }
          }
        );
        return;
      }
    }
  } catch {
    // fallback below
  }
  if (statusEl) statusEl.textContent = 'Live • Auto-refreshing every 60s';
  loadSessionsApi();
  sessionsPollTimer = setInterval(() => {
    if (document.visibilityState === 'visible') loadSessionsApi();
  }, 60000);
}

window.addEventListener('rentiq:modal-closed', () => {
  if (pendingSessionsItems) {
    const queued = pendingSessionsItems;
    pendingSessionsItems = null;
    renderSessionRows(queued);
  }
});

window.addEventListener('pagehide', () => {
  if (sessionsUnsub) sessionsUnsub();
  if (sessionsPollTimer) clearInterval(sessionsPollTimer);
});

function getControlsPayload() {
  const rawMsg = (document.getElementById('ctrlMaintMsg')?.value || '').trim().slice(0, 240);
  return {
    emergencyMaintenance: Boolean(document.getElementById('ctrlMaint')?.checked),
    maintenanceMessage: rawMsg || DEFAULT_MAINT_MSG,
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
    const now = new Date().toISOString();
    await setDoc(
      doc(db, 'settings', 'global'),
      {
        platformControls: payload,
        lastModifiedBy: auth.currentUser?.displayName || auth.currentUser?.email || 'Super Admin',
        lastModifiedText: 'just now',
      },
      { merge: true }
    );
    await setDoc(
      doc(db, 'app_config', 'public'),
      {
        emergencyMaintenance: payload.emergencyMaintenance,
        maintenanceMessage: payload.maintenanceMessage,
        updatedAt: now,
      },
      { merge: true }
    );
  }
  updateHeaderMaintenancePill(payload.emergencyMaintenance);
  showToast(
    payload.emergencyMaintenance
      ? 'Maintenance Mode enabled'
      : 'Global platform controls saved'
  );
  if (reload) loadSettings();
}

const maintToggle = document.getElementById('ctrlMaint');
if (maintToggle) {
  maintToggle.addEventListener('change', async () => {
    const turningOn = maintToggle.checked;
    if (turningOn) {
      // Revert visual switch until admin confirms in modal.
      maintToggle.checked = false;
      let confirmed = false;
      const previewMsg = (document.getElementById('ctrlMaintMsg')?.value || '').trim() || DEFAULT_MAINT_MSG;
      openModal({
        title: 'Enable Maintenance Mode?',
        bodyHtml: `
          <p style="margin-bottom:10px;">Turning Maintenance Mode <strong>ON</strong> will immediately show a full-screen <em>Under Maintenance</em> page to all User and Provider apps, and pause new bookings, extensions, payment orders, and withdrawals.</p>
          <div style="background:var(--bg-input);border:1px solid var(--border-subtle);border-radius:10px;padding:10px 12px;font-size:12.5px;">
            <strong>Message shown:</strong> ${escapeHtml(previewMsg)}
          </div>
          <p class="ctrl-sub" style="margin-top:10px;">In-flight payment callbacks and the Admin Panel will keep working so you can turn it off anytime.</p>
        `,
        confirmLabel: 'Turn On Maintenance',
        confirmVariant: 'btn-danger-soft',
        onConfirm: async () => {
          confirmed = true;
          maintToggle.checked = true;
          try {
            await savePlatformControls({ reload: false });
            return true;
          } catch (err) {
            maintToggle.checked = false;
            showToast(err.message || 'Failed to enable Maintenance Mode', 'error');
            return false;
          }
        },
      });
      // Keep unchecked if cancelled (no-op since we already reverted).
      void confirmed;
      return;
    }

    try {
      await savePlatformControls({ reload: false });
    } catch (err) {
      maintToggle.checked = true;
      showToast(err.message || 'Failed to disable Maintenance Mode', 'error');
    }
  });
}

const maintMsgInput = document.getElementById('ctrlMaintMsg');
const maintCharHint = document.getElementById('ctrlMaintCharHint');
maintMsgInput?.addEventListener('input', () => {
  if (maintCharHint) maintCharHint.textContent = `${maintMsgInput.value.length} / 240 characters`;
});

document.getElementById('saveMaintMsgBtn')?.addEventListener('click', async (e) => {
  const btn = e.currentTarget;
  btn.disabled = true;
  try {
    await savePlatformControls({ reload: false });
  } catch (err) {
    showToast(err.message || 'Failed to save message', 'error');
  } finally {
    btn.disabled = false;
  }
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

let isBroadcasting = false;

async function dispatchBroadcast(scheduleAt = null) {
  if (isBroadcasting) return false;
  const title = document.getElementById('bcTitle').value.trim();
  const body = document.getElementById('bcBody').value.trim();
  const city = document.getElementById('bcCityInput')?.value.trim() || '';
  const pushOn = Boolean(document.getElementById('chPush')?.checked);
  const emailOn = Boolean(document.getElementById('chEmail')?.checked);
  if (title.length < 2 || body.length < 2) {
    showToast('Title and message body must be at least 2 characters', 'error');
    return false;
  }
  if (audience === 'city' && !city) {
    showToast('Please select a target city', 'error');
    return false;
  }
  if (!pushOn && !emailOn) {
    showToast('Select at least one channel (App Push or Email Newsletter)', 'error');
    return false;
  }
  if (scheduleAt) {
    const schedMs = Date.parse(scheduleAt);
    if (Number.isNaN(schedMs) || schedMs <= Date.now() + 30000) {
      showToast('Scheduled time must be in the future (at least 1 minute from now)', 'error');
      return false;
    }
  }
  const sendBtn = document.getElementById('sendBroadcastBtn');
  const schedBtn = document.getElementById('scheduleBroadcastBtn');
  const prevSendText = sendBtn?.textContent || 'Send Broadcast →';
  const prevSchedText = schedBtn?.textContent || 'Schedule for Later';
  isBroadcasting = true;
  if (sendBtn) {
    sendBtn.disabled = true;
    if (!scheduleAt) sendBtn.textContent = 'Sending...';
  }
  if (schedBtn) {
    schedBtn.disabled = true;
    if (scheduleAt) schedBtn.textContent = 'Scheduling...';
  }

  const payload = {
    audience,
    city: audience === 'city' ? city : '',
    title,
    body,
    channels: {
      push: pushOn,
      sms: false,
      email: emailOn,
    },
    scheduleAt,
  };

  try {
    const res = await apiFetch('/notifications/broadcast', {
      method: 'POST',
      body: JSON.stringify(payload),
    });
    document.getElementById('bcTitle').value = '';
    document.getElementById('bcBody').value = '';
    if (document.getElementById('bcCityInput')) document.getElementById('bcCityInput').value = '';
    if (scheduleAt) {
      showToast(`Broadcast scheduled for ${formatDateIST(scheduleAt, true)}`);
    } else {
      const recipCount = Number(res?.recipientCount ?? 0);
      const emailSent = Number(res?.emailSent ?? 0);
      const details = [];
      if (pushOn) details.push(`${recipCount} push target${recipCount === 1 ? '' : 's'}`);
      if (emailOn) details.push(`${emailSent} email${emailSent === 1 ? '' : 's'} sent`);
      showToast(`Broadcast sent (${details.join(', ') || 'completed'})`);
    }
    loadSettings();
    return true;
  } catch (err) {
    showToast(err.message || 'Failed to send broadcast', 'error');
    return false;
  } finally {
    isBroadcasting = false;
    if (sendBtn) {
      sendBtn.disabled = false;
      sendBtn.textContent = prevSendText;
    }
    if (schedBtn) {
      schedBtn.disabled = false;
      schedBtn.textContent = prevSchedText;
    }
  }
}

function getAudienceLabel() {
  if (audience === 'all_users') return 'All Users';
  if (audience === 'all_providers') return 'All Providers';
  if (audience === 'both') return 'All Users & Providers';
  const city = document.getElementById('bcCityInput')?.value.trim() || 'selected city';
  return `City: ${city}`;
}

document.getElementById('sendBroadcastBtn').onclick = () => {
  const title = document.getElementById('bcTitle').value.trim();
  const body = document.getElementById('bcBody').value.trim();
  const city = document.getElementById('bcCityInput')?.value.trim() || '';
  const pushOn = Boolean(document.getElementById('chPush')?.checked);
  const emailOn = Boolean(document.getElementById('chEmail')?.checked);
  if (title.length < 2 || body.length < 2) {
    showToast('Title and message body must be at least 2 characters', 'error');
    return;
  }
  if (audience === 'city' && !city) {
    showToast('Please select a target city', 'error');
    return;
  }
  if (!pushOn && !emailOn) {
    showToast('Select at least one channel (App Push or Email Newsletter)', 'error');
    return;
  }
  const channels = [pushOn ? 'App Push' : '', emailOn ? 'Email Newsletter' : ''].filter(Boolean).join(' + ');
  openModal({
    title: 'Confirm Live Broadcast',
    bodyHtml: `
      <p style="margin-bottom:8px;">Send this announcement immediately to <strong>${escapeHtml(getAudienceLabel())}</strong>?</p>
      <div style="background:var(--bg-page);border:1px solid var(--border-subtle);border-radius:10px;padding:10px 12px;font-size:12.5px;display:flex;flex-direction:column;gap:4px;">
        <div><strong>Channels:</strong> ${escapeHtml(channels)}</div>
        <div><strong>Title:</strong> ${escapeHtml(title)}</div>
        <div><strong>Body:</strong> ${escapeHtml(body)}</div>
      </div>
    `,
    confirmLabel: 'Send Now',
    onConfirm: async () => await dispatchBroadcast(null),
  });
};
document.getElementById('scheduleBroadcastBtn').onclick = () => {
  const title = document.getElementById('bcTitle').value.trim();
  const body = document.getElementById('bcBody').value.trim();
  const city = document.getElementById('bcCityInput')?.value.trim() || '';
  const pushOn = Boolean(document.getElementById('chPush')?.checked);
  const emailOn = Boolean(document.getElementById('chEmail')?.checked);
  if (title.length < 2 || body.length < 2) {
    showToast('Enter a title and message body first', 'error');
    return;
  }
  if (audience === 'city' && !city) {
    showToast('Please select a target city', 'error');
    return;
  }
  if (!pushOn && !emailOn) {
    showToast('Select at least one channel (App Push or Email Newsletter)', 'error');
    return;
  }
  const minIst = new Date(Date.now() + 2 * 60000 + 5.5 * 3600000).toISOString().slice(0, 16);
  const tomorrow = new Date(Date.now() + 86400000 + 5.5 * 3600000);
  const defaultIst = tomorrow.toISOString().slice(0, 16);
  openModal({
    title: `Schedule Broadcast — ${escapeHtml(getAudienceLabel())}`,
    bodyHtml: `
      <div class="form-group">
        <label class="form-label">Send Date &amp; Time (IST)</label>
        <input class="form-control" id="bcScheduleAt" type="datetime-local" min="${minIst}" value="${defaultIst}">
      </div>
      <div class="ctrl-sub" style="margin-top:6px;">Scheduled announcements are dispatched automatically by the server job once due.</div>
    `,
    confirmLabel: 'Schedule Broadcast',
    onConfirm: async (modal) => {
      const val = modal.querySelector('#bcScheduleAt').value;
      if (!val) {
        showToast('Please pick a date and time', 'error');
        return false;
      }
      const iso = new Date(`${val}:00+05:30`).toISOString();
      if (Date.parse(iso) <= Date.now() + 30000) {
        showToast('Please pick a future date and time', 'error');
        return false;
      }
      return await dispatchBroadcast(iso);
    },
  });
};
document.getElementById('clearBroadcastBtn').onclick = () => {
  document.getElementById('bcTitle').value = '';
  document.getElementById('bcBody').value = '';
  if (document.getElementById('bcCityInput')) document.getElementById('bcCityInput').value = '';
  document.getElementById('chPush').checked = true;
  document.getElementById('chEmail').checked = false;
  document.getElementById('bcTitle')?.focus();
};

loadSettings();
