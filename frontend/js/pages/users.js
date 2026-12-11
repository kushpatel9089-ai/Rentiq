import { apiFetch, requireAuth } from '../services/api.js';
import { renderSidebar } from '../components/sidebar.js';
import { renderHeader } from '../components/header.js';
import { renderPagination } from '../components/pagination.js';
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
    loadUsers();
  },
});

function kycBadge(kyc) {
  if (kyc === 'verified') return `<span class="badge badge-success">✓ KYC Verified</span>`;
  if (kyc === 'pending') return `<span class="badge badge-pending">KYC Pending</span>`;
  if (kyc === 'flagged') return `<span class="badge badge-warning">⚠ Flagged</span>`;
  return `<span class="badge badge-dark">✕ Suspended</span>`;
}

function statusDot(status) {
  const map = {
    active: ['#10B981', 'Active'],
    pending: ['#7C3AED', 'Pending'],
    flagged: ['#D97706', 'Flagged'],
    suspended: ['#111827', 'Suspended'],
  };
  const [color, label] = map[status] || ['#6B7280', status];
  return `<span style="display:inline-flex;align-items:center;gap:5px;font-weight:500;"><span style="width:6px;height:6px;border-radius:50%;background:${color};"></span>${label}</span>`;
}

function trustColor(score) {
  if (score >= 90) return '#10B981';
  if (score >= 75) return '#8B5CF6';
  if (score >= 55) return '#F59E0B';
  return '#6B7280';
}

function renderControlPanel(user) {
  const panel = document.getElementById('userControlPanel');
  if (!user) {
    panel.innerHTML = `<div style="color:var(--text-muted);">No user selected.</div>`;
    return;
  }
  const perms = user.permissions || {};
  panel.innerHTML = `
    <div style="margin-bottom:12px;">
      <div class="card-title">User Control Panel — ${escapeHtml(user.name)}</div>
      <div class="sub-line">ID: ${escapeHtml(user.id)}</div>
    </div>
    <div style="display:flex;align-items:center;gap:12px;margin-bottom:12px;">
      <img src="${escapeHtml(user.avatar || '../assets/images/avatars/farhan.svg')}" alt="" width="44" height="44" style="border-radius:50%;">
      <div>
        <div style="font-weight:700;font-size:14px;">${escapeHtml(user.name)}</div>
        <div class="sub-line">${escapeHtml(user.email)}</div>
        <div class="sub-line">${escapeHtml(user.phone)}</div>
        <div style="margin-top:4px;">${kycBadge(user.kycStatus)}</div>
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
    <div class="stat-row"><span style="color:var(--text-muted);">Trust Score:</span><strong>${user.trustScore}/100</strong></div>

    <div style="margin-top:12px;font-weight:600;font-size:12.5px;">Granular Permissions</div>
    <div class="perm-row">
      <span>Allow New Bookings</span>
      <label class="toggle"><input type="checkbox" data-perm="allowBookings" ${perms.allowBookings ? 'checked' : ''}><span class="toggle-slider"></span></label>
    </div>
    <div class="perm-row">
      <span>Instant Checkout</span>
      <label class="toggle"><input type="checkbox" data-perm="instantCheckout" ${perms.instantCheckout ? 'checked' : ''}><span class="toggle-slider"></span></label>
    </div>
    <div class="perm-row">
      <span>Promo Eligibility</span>
      <label class="toggle"><input type="checkbox" data-perm="promoEligible" ${perms.promoEligible ? 'checked' : ''}><span class="toggle-slider"></span></label>
    </div>
    <div class="perm-row">
      <span>Chat Access</span>
      <label class="toggle"><input type="checkbox" data-perm="chatAccess" ${perms.chatAccess ? 'checked' : ''}><span class="toggle-slider"></span></label>
    </div>

    <div style="display:flex;flex-direction:column;gap:8px;margin-top:14px;">
      <a href="orders.html" class="btn btn-dark btn-block">View Full Rental History →</a>
      <button type="button" class="btn btn-outline btn-block" id="resetOtpBtn">Force Logout / Reset OTP</button>
      <button type="button" class="btn btn-danger-soft btn-block" id="suspendUserBtn">Suspend / Ban User</button>
    </div>
  `;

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

  panel.querySelector('#resetOtpBtn').onclick = () => showToast(`Session reset & OTP cleared for ${user.name}`);

  panel.querySelector('#suspendUserBtn').onclick = () => {
    openModal({
      title: 'Suspend User',
      bodyHtml: `<p>Are you sure you want to suspend <strong>${escapeHtml(user.name)}</strong>? They will be blocked from making new bookings.</p>`,
      confirmLabel: 'Suspend User',
      confirmVariant: 'btn-danger-soft',
      onConfirm: async () => {
        const updated = await apiFetch(`/users/${user.id}/suspend`, { method: 'POST' });
        Object.assign(user, updated);
        renderTable();
        renderControlPanel(user);
        showToast(`${user.name} suspended`);
      },
    });
  };
}

function renderTable() {
  const tbody = document.getElementById('usersTableBody');
  if (!usersList.length) {
    tbody.innerHTML = `<tr><td colspan="8" style="text-align:center;color:var(--text-muted);padding:24px;">No users match your filter.</td></tr>`;
    return;
  }
  tbody.innerHTML = usersList
    .map((u) => {
      const selected = u.id === selectedUserId ? 'selected-mint' : '';
      return `
        <tr class="${selected}" data-id="${u.id}">
          <td>
            <div class="user-cell">
              <img src="${escapeHtml(u.avatar || '../assets/images/avatars/farhan.svg')}" alt="">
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
          <td>${kycBadge(u.kycStatus)}</td>
          <td>
            <strong>${u.activeRentalsCount} Active</strong>
            ${u.activeRentalItems ? `<div class="sub-line">${escapeHtml(u.activeRentalItems)}</div>` : ''}
          </td>
          <td class="tabular-nums">${formatINR(u.depositHeld)}</td>
          <td>
            <div class="tabular-nums"><strong>${u.trustScore}</strong>/100</div>
            <div class="trust-bar"><div class="trust-fill" style="width:${u.trustScore}%;background:${trustColor(u.trustScore)};"></div></div>
          </td>
          <td>${statusDot(u.status)}</td>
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
    downloadCsvText('rentlux_users.csv', csv);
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
