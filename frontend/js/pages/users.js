import { apiFetch, getFirebaseAuth, requireAuth } from '../services/api.js';
import { renderSidebar } from '../components/sidebar.js';
import { renderHeader } from '../components/header.js';
import { renderPagination } from '../components/pagination.js';
import { renderKycBadge, renderStatusBadge } from '../components/badge.js';
import { openDocViewer } from '../components/doc-viewer.js';
import { openModal } from '../components/modal.js';
import { showToast } from '../components/toast.js';
import { downloadCsvText, escapeHtml, formatINR } from '../utils/format.js';

if (!requireAuth()) throw new Error('Unauthorized');

let currentTab = 'all';
let currentSearch = '';
let currentSort = 'recent';
let currentPage = 1;
let usersList = [];
let selectedUserId = null;

renderSidebar('users');
renderHeader({
  breadcrumb: 'Admin / Users Control',
  title: 'User Management & Control',
  searchPlaceholder: 'Search by name, mobile, email, KYC ID...',
  actionsHtml: `
    <button type="button" class="btn btn-outline" id="exportCsvBtn">↓ Export CSV</button>
    <button type="button" class="btn btn-dark" id="addUserBtn">+ Add User</button>
  `,
  onSearch: (q) => {
    currentSearch = q;
    currentPage = 1;
    loadUsers();
  },
});

function trustColor(score) {
  if (score >= 90) return 'var(--status-verified)';
  if (score >= 75) return 'var(--accent-lavender-text)';
  if (score >= 55) return 'var(--status-pending)';
  return 'var(--status-rejected)';
}

function openEditUserModal(user) {
  openModal({
    title: `Edit User — ${user.name}`,
    bodyHtml: `
      <div class="form-group">
        <label class="form-label">Full Name *</label>
        <input class="form-control" id="euName" value="${escapeHtml(user.name || '')}" required>
        <div class="sub-line" id="euNameErr" style="color:var(--status-rejected-text);"></div>
      </div>
      <div class="form-group">
        <label class="form-label">Email *</label>
        <input class="form-control" id="euEmail" type="email" value="${escapeHtml(user.email || '')}" required>
        <div class="sub-line" id="euEmailErr" style="color:var(--status-rejected-text);"></div>
      </div>
      <div class="form-group">
        <label class="form-label">Mobile Number (10 digits) *</label>
        <input class="form-control" id="euPhone" value="${escapeHtml(user.phone || '')}" required>
        <div class="sub-line" id="euPhoneErr" style="color:var(--status-rejected-text);"></div>
      </div>
      <div class="form-group">
        <label class="form-label">City</label>
        <input class="form-control" id="euCity" value="${escapeHtml(user.city || '')}">
      </div>
    `,
    confirmLabel: 'Save Changes',
    onConfirm: async (modal) => {
      const name = modal.querySelector('#euName').value.trim();
      const email = modal.querySelector('#euEmail').value.trim();
      const phoneRaw = modal.querySelector('#euPhone').value.trim();
      const digits = phoneRaw.replace(/\D/g, '');
      const city = modal.querySelector('#euCity').value.trim();

      let valid = true;
      if (name.length < 2) {
        modal.querySelector('#euNameErr').textContent = 'Name must be at least 2 characters.';
        valid = false;
      }
      if (!/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(email)) {
        modal.querySelector('#euEmailErr').textContent = 'Enter a valid email address.';
        valid = false;
      }
      if (digits.length < 10 || digits.length > 13) {
        modal.querySelector('#euPhoneErr').textContent = 'Enter a valid 10-digit mobile number.';
        valid = false;
      }
      if (!valid) return false;

      try {
        const updated = await apiFetch(`/users/${user.id}`, {
          method: 'PATCH',
          body: JSON.stringify({ name, email, phone: phoneRaw, city }),
        });
        Object.assign(user, updated);
        renderTable();
        renderControlPanel(user);
        showToast('User profile updated');
      } catch (err) {
        showToast(err.message, 'error');
        return false;
      }
    },
  });

  setTimeout(() => {
    const bindClear = (id, errId, check) => {
      const inp = document.getElementById(id);
      const err = document.getElementById(errId);
      if (inp && err) {
        inp.addEventListener('input', () => {
          if (check(inp.value.trim())) err.textContent = '';
        });
      }
    };
    bindClear('euName', 'euNameErr', (v) => v.length >= 2);
    bindClear('euEmail', 'euEmailErr', (v) => /^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(v));
    bindClear('euPhone', 'euPhoneErr', (v) => v.replace(/\D/g, '').length >= 10);
  }, 20);
}

function renderControlPanel(user) {
  const panel = document.getElementById('userControlPanel');
  if (!user) {
    panel.innerHTML = `<div class="empty-state">Select a user to inspect controls.</div>`;
    return;
  }
  const perms = user.permissions || {};
  const isSuspendedOrBanned = user.status === 'suspended' || user.status === 'banned';

  panel.innerHTML = `
    <div style="display:flex;justify-content:space-between;align-items:flex-start;gap:8px;margin-bottom:12px;">
      <div>
        <div class="card-title">User Control Panel — ${escapeHtml(user.name)}</div>
        <div class="sub-line">ID: ${escapeHtml(user.id)}</div>
      </div>
      <button type="button" class="btn btn-outline btn-sm" id="editUserBtn">Edit</button>
    </div>
    <div style="display:flex;align-items:center;gap:12px;margin-bottom:12px;">
      <img src="${escapeHtml(user.avatar || '../assets/images/avatars/farhan.svg')}" alt="" width="44" height="44" style="border-radius:50%;" onerror="this.src='../assets/images/avatars/farhan.svg'">
      <div>
        <div style="font-weight:700;font-size:14px;">${escapeHtml(user.name)}</div>
        <div class="sub-line">${escapeHtml(user.email)}</div>
        <div class="sub-line">${escapeHtml(user.phone)}</div>
        <div style="margin-top:4px;display:flex;gap:6px;flex-wrap:wrap;">
          ${renderKycBadge(user.kycStatus, user.status)}
          ${renderStatusBadge(user.status)}
        </div>
      </div>
    </div>

    ${user.statusReason ? `<div class="sub-line" style="margin-bottom:8px;color:var(--status-rejected-text);">Reason: ${escapeHtml(user.statusReason)}</div>` : ''}

    <div class="panel-box">
      <div style="font-weight:600;margin-bottom:6px;display:flex;justify-content:space-between;align-items:center;">
        <span>KYC Verification &amp; Docs</span>
        ${renderKycBadge(user.kycStatus, user.status)}
      </div>
      <div id="userKycDocsBox" class="sub-line" style="margin-bottom:8px;">Loading KYC documents...</div>
      <div style="display:grid;grid-template-columns:1fr 1fr;gap:8px;">
        <button type="button" class="btn btn-dark btn-sm" id="approveKycBtn">✓ Approve KYC</button>
        <button type="button" class="btn btn-outline btn-sm" id="flagKycBtn">✕ Reject KYC</button>
      </div>
    </div>

    <div class="panel-box">
      <div style="font-weight:600;margin-bottom:8px;">Deposit Held: <span class="tabular-nums">${formatINR(user.depositHeld)}</span></div>
      <div style="display:grid;grid-template-columns:1fr 1fr;gap:8px;">
        <button type="button" class="btn btn-outline btn-sm" id="refundDepositBtn">Refund</button>
        <button type="button" class="btn btn-outline btn-sm" id="adjustDepositBtn">Adjust</button>
      </div>
    </div>

    <div class="stat-row"><span style="color:var(--text-muted);">Active Rentals:</span><strong>${user.activeRentalsCount || 0}</strong></div>
    <div class="stat-row"><span style="color:var(--text-muted);">Trust Score:</span><strong>${user.trustScore ?? 0}/100</strong></div>

    <div style="margin-top:12px;font-weight:600;font-size:12.5px;">Granular Permissions</div>
    <div class="perm-row"><span>Allow New Bookings</span><label class="toggle"><input type="checkbox" data-perm="allowBookings" ${perms.allowBookings ? 'checked' : ''}><span class="toggle-slider"></span></label></div>
    <div class="perm-row"><span>Instant Checkout</span><label class="toggle"><input type="checkbox" data-perm="instantCheckout" ${perms.instantCheckout ? 'checked' : ''}><span class="toggle-slider"></span></label></div>
    <div class="perm-row"><span>Promo Eligibility</span><label class="toggle"><input type="checkbox" data-perm="promoEligible" ${perms.promoEligible ? 'checked' : ''}><span class="toggle-slider"></span></label></div>
    <div class="perm-row"><span>Chat Access</span><label class="toggle"><input type="checkbox" data-perm="chatAccess" ${perms.chatAccess ? 'checked' : ''}><span class="toggle-slider"></span></label></div>

    <div style="display:flex;flex-direction:column;gap:8px;margin-top:14px;">
      <a href="orders.html" class="btn btn-dark btn-block">View Full Rental History →</a>
      <button type="button" class="btn btn-outline btn-block" id="resetOtpBtn">Force Logout / Revoke Session</button>
      ${isSuspendedOrBanned
        ? `<button type="button" class="btn btn-dark btn-block" id="unsuspendUserBtn">✓ Unsuspend / Unban User</button>`
        : `<button type="button" class="btn btn-danger-soft btn-block" id="suspendUserBtn">Suspend / Ban User</button>`
      }
      <button type="button" class="btn btn-danger-outline btn-block" id="deleteUserBtn">Delete User &amp; Account</button>
    </div>
  `;

  panel.querySelector('#editUserBtn').onclick = () => openEditUserModal(user);

  // Load KYC documents from backend
  (async () => {
    const box = panel.querySelector('#userKycDocsBox');
    if (!box) return;
    try {
      let data = null;
      try {
        data = await apiFetch(`/admin/kyc/${user.id}/docs`, { skipCache: true });
      } catch {
        data = await apiFetch(`/users/${user.id}/kyc-docs`, { skipCache: true });
      }
      const docs = data?.docs || data || {};
      const fullAadhaar = docs.aadhaarNumber || user.aadhaarNumber || '';
      const last4 = docs.aadhaarLast4 || user.aadhaarLast4 || (fullAadhaar ? String(fullAadhaar).slice(-4) : '');
      const maskedAadhaar = last4 ? `XXXX-XXXX-${last4}` : (user.kycDocId || 'Not uploaded');
      const frontUrl = docs.frontUrl || docs.aadhaarFront || '';
      const selfieUrl = docs.selfieUrl || docs.selfie || '';
      const backUrl = docs.backUrl || '';

      const renderThumb = (label, url) => {
        if (url && String(url).startsWith('http')) {
          return `
            <button type="button" class="doc-thumb-btn" data-title="${escapeHtml(label)}" data-url="${escapeHtml(url)}" style="display:block;width:100%;border:1px solid var(--border-subtle);border-radius:8px;overflow:hidden;text-align:center;background:var(--bg-page);padding:0;">
              <img src="${escapeHtml(url)}" alt="${escapeHtml(label)}" loading="lazy" style="width:100%;height:74px;object-fit:cover;display:block;">
              <div style="font-size:10.5px;font-weight:600;padding:4px;color:var(--text-primary);">View ${escapeHtml(label)}</div>
            </button>
          `;
        }
        return `
          <div style="border:1px dashed var(--border-subtle);border-radius:8px;padding:12px 6px;text-align:center;background:var(--bg-input);color:var(--text-muted);font-size:10.5px;">
            <div style="font-weight:600;color:var(--text-secondary);margin-bottom:2px;">${escapeHtml(label)}</div>
            <div>Not uploaded</div>
          </div>
        `;
      };

      box.innerHTML = `
        <div style="margin-bottom:8px;">
          <div style="display:flex;align-items:center;gap:6px;">
            <strong>Aadhaar No:</strong>
            <span class="tabular-nums" id="aadhaarText">${escapeHtml(maskedAadhaar)}</span>
            ${last4 ? `
              <button type="button" id="toggleAadhaarEye" title="Show/Hide Aadhaar Number" style="display:inline-flex;align-items:center;padding:2px;color:var(--text-secondary);border-radius:4px;">
                <svg width="14" height="14" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2">
                  <path d="M1 12s4-8 11-8 11 8 11 8-4 8-11 8-11-8-11-8z"/><circle cx="12" cy="12" r="3"/>
                </svg>
              </button>
            ` : ''}
          </div>
          ${user.kycSubmittedAt ? `<div><strong>Submitted:</strong> ${escapeHtml(String(user.kycSubmittedAt).slice(0, 10))}</div>` : ''}
          ${user.kycRejectedReason ? `<div style="color:var(--status-rejected-text);"><strong>Reason:</strong> ${escapeHtml(user.kycRejectedReason)}</div>` : ''}
        </div>
        <div style="display:grid;grid-template-columns:${backUrl ? '1fr 1fr 1fr' : '1fr 1fr'};gap:8px;">
          ${renderThumb('Aadhaar Front', frontUrl)}
          ${backUrl ? renderThumb('Aadhaar Back', backUrl) : ''}
          ${renderThumb('Selfie', selfieUrl)}
        </div>
      `;

      box.querySelectorAll('.doc-thumb-btn').forEach((btn) => {
        btn.onclick = () => openDocViewer({ title: `${user.name} — ${btn.dataset.title}`, url: btn.dataset.url });
      });

      const eyeBtn = box.querySelector('#toggleAadhaarEye');
      if (eyeBtn) {
        let revealed = false;
        eyeBtn.onclick = () => {
          const textEl = box.querySelector('#aadhaarText');
          if (!fullAadhaar) {
            showToast('Only last 4 digits are stored in Firestore (check Aadhaar Front photo for full number)', 'error');
            return;
          }
          revealed = !revealed;
          textEl.textContent = revealed ? fullAadhaar : maskedAadhaar;
        };
      }
    } catch {
      box.innerHTML = `<div><strong>Aadhaar No:</strong> ${escapeHtml(user.kycDocId || 'Not uploaded')}</div>`;
    }
  })();

  panel.querySelector('#approveKycBtn').onclick = async () => {
    try {
      let updated = null;
      try {
        updated = await apiFetch(`/admin/kyc/${user.id}`, {
          method: 'PATCH',
          body: JSON.stringify({ kycStatus: 'verified', status: 'active' }),
        });
      } catch {
        updated = await apiFetch(`/users/${user.id}`, {
          method: 'PATCH',
          body: JSON.stringify({ kycStatus: 'verified', status: 'active' }),
        });
      }
      Object.assign(user, updated || { kycStatus: 'verified', status: 'active' });
      renderTable();
      renderControlPanel(user);
      showToast(`KYC approved for ${user.name}`);
    } catch (err) {
      showToast(err.message, 'error');
    }
  };

  panel.querySelector('#flagKycBtn').onclick = () => {
    openModal({
      title: `Reject KYC — ${user.name}`,
      bodyHtml: `
        <div class="form-group">
          <label class="form-label">Rejection Reason *</label>
          <input class="form-control" id="kycRejReason" placeholder="e.g. Blurry Aadhaar photo or face mismatch" required>
        </div>
      `,
      confirmLabel: 'Reject KYC',
      confirmVariant: 'btn-danger-soft',
      onConfirm: async (modal) => {
        const reason = modal.querySelector('#kycRejReason').value.trim();
        if (!reason) {
          showToast('Please enter a rejection reason', 'error');
          return false;
        }
        try {
          let updated = null;
          try {
            updated = await apiFetch(`/admin/kyc/${user.id}`, {
              method: 'PATCH',
              body: JSON.stringify({ kycStatus: 'rejected', kycRejectedReason: reason }),
            });
          } catch {
            updated = await apiFetch(`/users/${user.id}`, {
              method: 'PATCH',
              body: JSON.stringify({ kycStatus: 'rejected', statusReason: reason }),
            });
          }
          Object.assign(user, updated || { kycStatus: 'rejected', kycRejectedReason: reason });
          renderTable();
          renderControlPanel(user);
          showToast(`KYC rejected for ${user.name}`);
        } catch (err) {
          showToast(err.message, 'error');
          return false;
        }
      },
    });
  };

  panel.querySelectorAll('input[data-perm]').forEach((input) => {
    input.addEventListener('change', async () => {
      const updatedPerms = { ...perms, [input.dataset.perm]: input.checked };
      try {
        const updated = await apiFetch(`/users/${user.id}`, {
          method: 'PATCH',
          body: JSON.stringify({ permissions: updatedPerms }),
        });
        Object.assign(user, updated);
        showToast('Permissions updated');
      } catch (err) {
        showToast(err.message, 'error');
        input.checked = !input.checked;
      }
    });
  });

  panel.querySelector('#refundDepositBtn').onclick = async () => {
    try {
      const updated = await apiFetch(`/users/${user.id}/deposit-adjust`, {
        method: 'POST',
        body: JSON.stringify({ action: 'refund', amount: 0 }),
      });
      Object.assign(user, updated);
      renderTable();
      renderControlPanel(user);
      showToast('Security deposit refunded');
    } catch (err) {
      showToast(err.message, 'error');
    }
  };

  panel.querySelector('#adjustDepositBtn').onclick = () => {
    openModal({
      title: `Adjust Deposit — ${user.name}`,
      bodyHtml: `
        <div class="form-group">
          <label class="form-label">New Deposit Held (₹)</label>
          <input class="form-control" id="newDepositInput" type="number" value="${user.depositHeld || 0}" min="0">
        </div>
      `,
      confirmLabel: 'Save Deposit',
      onConfirm: async (modal) => {
        const amount = Number(modal.querySelector('#newDepositInput').value || 0);
        const updated = await apiFetch(`/users/${user.id}/deposit-adjust`, {
          method: 'POST',
          body: JSON.stringify({ action: 'adjust', amount }),
        });
        Object.assign(user, updated);
        renderTable();
        renderControlPanel(user);
        showToast('Deposit updated');
      },
    });
  };

  panel.querySelector('#resetOtpBtn').onclick = async () => {
    try {
      await apiFetch(`/users/${user.id}/force-logout`, { method: 'POST' });
      showToast(`Forced logout & revoked tokens for ${user.name}`);
    } catch (err) {
      showToast(err.message, 'error');
    }
  };

  async function runUserStatusAction(actionPath, patchData, postBody) {
    try {
      return await apiFetch(`/users/${user.id}/${actionPath}`, {
        method: 'POST',
        body: JSON.stringify(postBody),
      });
    } catch (apiErr) {
      const msg = String(apiErr.message || '');
      if (!msg.includes('404') && !msg.includes('Not Found') && !msg.includes('405') && !msg.includes('Method Not Allowed')) {
        throw apiErr;
      }
      try {
        return await apiFetch(`/users/${user.id}`, {
          method: 'PATCH',
          body: JSON.stringify(patchData),
        });
      } catch (patchErr) {
        const pMsg = String(patchErr.message || '');
        if (!pMsg.includes('404') && !pMsg.includes('Not Found') && !pMsg.includes('405') && !pMsg.includes('Method Not Allowed')) {
          throw patchErr;
        }
        const auth = await getFirebaseAuth();
        if (!auth) throw patchErr;
        const { getFirestore, doc, updateDoc } = await import('https://www.gstatic.com/firebasejs/10.14.1/firebase-firestore.js');
        const db = getFirestore(auth.app);
        await updateDoc(doc(db, 'users', user.id), {
          ...patchData,
          updatedAt: new Date().toISOString(),
        });
        return { ...user, ...patchData };
      }
    }
  }

  const suspendBtn = panel.querySelector('#suspendUserBtn');
  if (suspendBtn) {
    suspendBtn.onclick = () => {
      openModal({
        title: `Suspend / Ban — ${user.name}`,
        bodyHtml: `
          <div class="form-group">
            <label class="form-label">Action</label>
            <select class="form-control" id="suspType">
              <option value="suspended">Suspend (Temporary)</option>
              <option value="banned">Ban (Permanent)</option>
            </select>
          </div>
          <div class="form-group">
            <label class="form-label">Reason</label>
            <input class="form-control" id="suspReason" placeholder="Optional reason for audit log & user screen">
          </div>
        `,
        confirmLabel: 'Confirm Action',
        confirmVariant: 'btn-danger-soft',
        onConfirm: async (modal) => {
          const status = modal.querySelector('#suspType').value;
          const reason = modal.querySelector('#suspReason').value.trim();
          try {
            const updated = await runUserStatusAction(
              'suspend',
              { status, statusReason: reason },
              { status, reason }
            );
            Object.assign(user, updated);
            renderTable();
            renderControlPanel(user);
            showToast(`${user.name} ${status}`);
          } catch (err) {
            showToast(err.message || 'Failed to update user status', 'error');
            return false;
          }
        },
      });
    };
  }

  const unsuspendBtn = panel.querySelector('#unsuspendUserBtn');
  if (unsuspendBtn) {
    unsuspendBtn.onclick = () => {
      openModal({
        title: `Unsuspend / Unban — ${user.name}`,
        bodyHtml: `
          <p style="margin-bottom:10px;">Restore access for <strong>${escapeHtml(user.name)}</strong>?</p>
          <div class="form-group">
            <label class="form-label">Reason (optional)</label>
            <input class="form-control" id="unsuspReason" placeholder="e.g. Issue resolved">
          </div>
        `,
        confirmLabel: 'Unsuspend / Unban',
        onConfirm: async (modal) => {
          const reason = modal.querySelector('#unsuspReason').value.trim();
          try {
            const updated = await runUserStatusAction(
              'unsuspend',
              { status: 'active', statusReason: reason },
              { status: 'active', reason }
            );
            Object.assign(user, updated);
            renderTable();
            renderControlPanel(user);
            showToast(`${user.name} reinstated`);
          } catch (err) {
            showToast(err.message || 'Failed to unsuspend user', 'error');
            return false;
          }
        },
      });
    };
  }

  panel.querySelector('#deleteUserBtn').onclick = () => {
    openModal({
      title: 'Delete User & Account',
      bodyHtml: `<p>Permanently delete <strong>${escapeHtml(user.name)}</strong> (${escapeHtml(user.email || user.id)})? This removes their Firestore profile and Firebase Auth account and cannot be undone.</p>`,
      confirmLabel: 'Delete Permanently',
      confirmVariant: 'btn-danger-soft',
      onConfirm: async () => {
        try {
          try {
            await apiFetch(`/users/${user.id}`, { method: 'DELETE' });
          } catch (apiErr) {
            const msg = String(apiErr.message || '');
            if (!msg.includes('405') && !msg.includes('Method Not Allowed') && !msg.includes('404') && !msg.includes('Not Found')) {
              throw apiErr;
            }
            const auth = await getFirebaseAuth();
            if (!auth) throw apiErr;
            const { getFirestore, doc, deleteDoc } = await import('https://www.gstatic.com/firebasejs/10.14.1/firebase-firestore.js');
            const db = getFirestore(auth.app);
            await deleteDoc(doc(db, 'users', user.id));
          }
          usersList = usersList.filter((x) => x.id !== user.id);
          selectedUserId = usersList[0]?.id || null;
          renderTable();
          renderControlPanel(usersList.find((x) => x.id === selectedUserId));
          showToast(`${user.name} deleted`);
        } catch (err) {
          showToast(err.message, 'error');
          return false;
        }
      },
    });
  };
}

function renderTable() {
  const tbody = document.getElementById('usersTableBody');
  if (!usersList.length) {
    tbody.innerHTML = `<tr><td colspan="8" class="empty-state">No users match your filter.</td></tr>`;
    return;
  }
  tbody.innerHTML = usersList
    .map((u) => {
      const selected = u.id === selectedUserId ? 'selected-mint' : '';
      const score = u.trustScore ?? 0;
      return `
        <tr class="${selected}" data-id="${u.id}">
          <td>
            <div class="user-cell">
              <img src="${escapeHtml(u.avatar || '../assets/images/avatars/farhan.svg')}" alt="" loading="lazy" onerror="this.src='../assets/images/avatars/farhan.svg'">
              <div>
                <strong>${escapeHtml(u.name)}</strong>
                <div class="sub-line">${escapeHtml(u.email)}</div>
              </div>
            </div>
          </td>
          <td>
            <div>${escapeHtml(u.phone)}</div>
            <div class="sub-line">${escapeHtml(u.city)}</div>
          </td>
          <td>${renderKycBadge(u.kycStatus, u.status)}</td>
          <td>
            <strong>${u.activeRentalsCount || 0} Active</strong>
            ${u.activeRentalItems ? `<div class="sub-line">${escapeHtml(u.activeRentalItems)}</div>` : ''}
          </td>
          <td class="tabular-nums">${formatINR(u.depositHeld)}</td>
          <td>
            <div class="tabular-nums"><strong>${score}</strong>/100</div>
            <div class="trust-bar"><div class="trust-fill" style="width:${score}%;background:${trustColor(score)};"></div></div>
          </td>
          <td>${renderStatusBadge(u.status)}</td>
          <td><strong style="font-size:12px;">View</strong> &nbsp;···</td>
        </tr>
      `;
    })
    .join('');

  tbody.querySelectorAll('tr[data-id]').forEach((row) => {
    row.onclick = () => {
      selectedUserId = row.dataset.id;
      const user = usersList.find((x) => x.id === selectedUserId);
      renderTable();
      renderControlPanel(user);
    };
  });
}

async function loadUsers() {
  try {
    const data = await apiFetch(
      `/users?tab=${currentTab}&sort=${currentSort}&search=${encodeURIComponent(currentSearch)}&page=${currentPage}&limit=10`
    );
    usersList = data.items;
    const k = data.kpis || {};
    document.getElementById('kpiVerified').textContent = Number(k.verifiedKyc ?? 0).toLocaleString('en-IN');
    document.getElementById('kpiPending').textContent = Number(k.pendingKyc ?? 0).toLocaleString('en-IN');
    document.getElementById('kpiRestricted').textContent = Number(k.restricted ?? 0).toLocaleString('en-IN');
    document.getElementById('kpiBanned').textContent = Number(k.banned ?? 0).toLocaleString('en-IN');
    const allTab = document.querySelector('#userFilterTabs [data-tab="all"]');
    if (allTab && data.allCount != null) {
      allTab.textContent = `All Users (${data.allCount})`;
    }

    if (!selectedUserId || !usersList.some((u) => u.id === selectedUserId)) {
      selectedUserId = usersList[0]?.id || null;
    }
    renderTable();
    renderControlPanel(usersList.find((u) => u.id === selectedUserId));

    renderPagination(document.querySelector('.table-footer'), {
      page: data.page || 1,
      totalPages: data.totalPages || 1,
      total: data.total || 0,
      label: 'users',
      onPageChange: (next) => {
        currentPage = next;
        loadUsers();
      },
    });
  } catch (err) {
    showToast(err.message, 'error');
  }
}

document.getElementById('userSortSelect').addEventListener('change', (e) => {
  currentSort = e.target.value;
  currentPage = 1;
  loadUsers();
});

document.getElementById('userFilterTabs').addEventListener('click', (e) => {
  const btn = e.target.closest('.pill-tab');
  if (!btn) return;
  document.querySelectorAll('#userFilterTabs .pill-tab').forEach((b) => b.classList.remove('active'));
  btn.classList.add('active');
  currentTab = btn.dataset.tab;
  currentPage = 1;
  loadUsers();
});

document.getElementById('exportCsvBtn').addEventListener('click', async () => {
  try {
    const csv = await apiFetch('/users/export');
    downloadCsvText('rentiq_users.csv', csv);
    showToast('Users CSV exported');
  } catch (err) {
    showToast(err.message, 'error');
  }
});

document.getElementById('addUserBtn').addEventListener('click', () => {
  openModal({
    title: 'Add New User',
    bodyHtml: `
      <div class="form-group"><label class="form-label">Full Name</label><input class="form-control" id="uName" required></div>
      <div class="form-group"><label class="form-label">Email</label><input class="form-control" id="uEmail" type="email" required></div>
      <div class="form-group"><label class="form-label">Mobile</label><input class="form-control" id="uPhone" value="+91 " required></div>
      <div class="form-group"><label class="form-label">City</label><input class="form-control" id="uCity" required></div>
    `,
    confirmLabel: 'Create User',
    onConfirm: async (modal) => {
      const payload = {
        name: modal.querySelector('#uName').value.trim(),
        email: modal.querySelector('#uEmail').value.trim(),
        phone: modal.querySelector('#uPhone').value.trim(),
        city: modal.querySelector('#uCity').value.trim(),
      };
      if (!payload.name || !payload.email) {
        showToast('Name and email are required', 'error');
        return false;
      }
      await apiFetch('/users', { method: 'POST', body: JSON.stringify(payload) });
      showToast('User created');
      loadUsers();
    },
  });
});

loadUsers();
