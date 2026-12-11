import { apiFetch, requireAuth } from '../services/api.js';
import { renderSidebar } from '../components/sidebar.js';
import { renderHeader } from '../components/header.js';
import { renderPagination } from '../components/pagination.js';
import { openModal } from '../components/modal.js';
import { showToast } from '../components/toast.js';
import { escapeHtml, formatINR } from '../utils/format.js';

if (!requireAuth()) throw new Error('Unauthorized');

let currentTab = 'all';
let currentSearch = '';
let currentPage = 1;
let ordersList = [];
let selectedId = new URLSearchParams(window.location.search).get('id');

renderSidebar('orders');
renderHeader({
  breadcrumb: 'Admin / Operations',
  title: 'Live Orders & Delivery Control',
  searchPlaceholder: 'Search Order ID #RLX, renter, provider, courier...',
  actionsHtml: `
    <button type="button" class="btn btn-dark" id="dispatchOverrideBtn">+ Dispatch Override</button>
    <span class="badge badge-success" style="height:32px;padding:0 12px;">System: Live • 99.8%</span>
  `,
  onSearch: (q) => {
    currentSearch = q;
    loadOrders();
  },
});

function stageBadge(stage) {
  const map = {
    out_for_delivery: ['badge-success', '• Out for Delivery'],
    return_inspection: ['badge-pending', '• Return Inspection'],
    overdue: ['badge-dark', '▲ Overdue'],
    qr_verified: ['badge-success', '• QR Verified'],
    in_use: ['badge-success', '• In Use'],
    cancelled: ['badge-danger', 'Cancelled'],
  };
  const [cls, label] = map[stage] || ['badge-neutral', stage];
  return `<span class="badge ${cls}">${label}</span>`;
}

function renderControlPanel(o) {
  const panel = document.getElementById('orderControlPanel');
  if (!o) {
    panel.innerHTML = `<div style="color:var(--text-muted);">Select an order to inspect.</div>`;
    return;
  }

  const steps = [
    { key: 'booked', label: 'Booked' },
    { key: 'qr_verified', label: 'QR Verified' },
    { key: 'in_transit', label: 'In Transit' },
    { key: 'delivered', label: 'Delivered' },
  ];
  const timeline = o.timeline || [];

  panel.innerHTML = `
    <div style="display:flex;align-items:center;justify-content:space-between;gap:8px;">
      <strong style="font-size:13.5px;">Order Control ${escapeHtml(o.orderCode)}</strong>
      <span class="badge badge-success">Active • ${escapeHtml(o.stage.replaceAll('_', ' '))}</span>
    </div>

    <div class="map-card">
      <img src="../assets/images/map-route.svg" alt="Delivery Route">
      <div class="map-pill">📍 Courier: ${escapeHtml(o.courierName)} • ${o.courierEtaMins || 12} mins away</div>
    </div>

    <div style="border:1px solid var(--border-subtle);border-radius:10px;padding:10px;font-size:12px;">
      <div>User: <strong>${escapeHtml(o.userName)}</strong> (Verified) → Provider: <strong>${escapeHtml(o.providerName)}</strong></div>
      <div class="sub-line" style="margin-top:4px;">${escapeHtml(o.productTitle)} • ${o.days} Days • ${formatINR(o.totalAmount)}</div>
    </div>

    <div class="timeline">
      ${steps.map((s) => {
        const done = timeline.includes(s.key);
        return `<div class="t-step ${done ? 'done' : ''}"><div class="t-dot">${done ? '✓' : ''}</div>${s.label}</div>`;
      }).join('')}
    </div>

    <div style="font-weight:700;font-size:12.5px;margin-bottom:8px;">Admin Override Controls</div>
    <div style="display:flex;flex-direction:column;gap:8px;">
      <button type="button" class="btn btn-dark btn-block btn-sm" id="overrideQrBtn">Override QR / Force Handover</button>
      <button type="button" class="btn btn-outline btn-block btn-sm" id="reassignBtn">Reassign Delivery Partner</button>
      <div style="display:grid;grid-template-columns:1fr 1fr;gap:8px;">
        <button type="button" class="btn btn-outline btn-sm" id="extendBtn">Extend Rental Dates</button>
        <button type="button" class="btn btn-danger-outline btn-sm" id="forceCancelBtn">Force Cancel &amp; Refund</button>
      </div>
    </div>
    <div class="sub-line" style="margin-top:10px;">Last activity: Courier en route • Updated ${escapeHtml(o.updatedAt || '2m ago')}</div>
  `;

  panel.querySelector('#overrideQrBtn').onclick = async () => {
    try {
      const updated = await apiFetch(`/bookings/${o.id}/override`, {
        method: 'POST',
        body: JSON.stringify({ action: 'override_qr' }),
      });
      Object.assign(o, updated);
      renderTable();
      renderControlPanel(o);
      showToast(`QR handover overridden for ${o.orderCode}`);
    } catch (err) {
      showToast(err.message, 'error');
    }
  };

  panel.querySelector('#reassignBtn').onclick = () => {
    openModal({
      title: `Reassign Courier — ${o.orderCode}`,
      bodyHtml: `<div class="form-group"><label class="form-label">Courier Partner Name</label><input class="form-control" id="cName" value="Vikram Singh"></div>`,
      confirmLabel: 'Assign Courier',
      onConfirm: async (modal) => {
        const courierName = modal.querySelector('#cName').value.trim();
        if (!courierName) {
          showToast('Courier name is required', 'error');
          return false;
        }
        const updated = await apiFetch(`/bookings/${o.id}/override`, {
          method: 'POST',
          body: JSON.stringify({ action: 'reassign_courier', courierName }),
        });
        Object.assign(o, updated);
        renderControlPanel(o);
        showToast('Delivery partner reassigned');
      },
    });
  };

  panel.querySelector('#extendBtn').onclick = async () => {
    try {
      const updated = await apiFetch(`/bookings/${o.id}/override`, {
        method: 'POST',
        body: JSON.stringify({ action: 'extend_dates', extendDays: 2 }),
      });
      Object.assign(o, updated);
      renderTable();
      renderControlPanel(o);
      showToast(`${o.orderCode} extended by +2 days`);
    } catch (err) {
      showToast(err.message, 'error');
    }
  };

  panel.querySelector('#forceCancelBtn').onclick = () => {
    openModal({
      title: `Force Cancel & Refund — ${o.orderCode}`,
      bodyHtml: `<p>Cancel rental and release full escrow of <strong>${formatINR(o.escrowAmount)}</strong> back to ${escapeHtml(o.userName)}?</p>`,
      confirmLabel: 'Force Cancel',
      confirmVariant: 'btn-danger-soft',
      onConfirm: async () => {
        const updated = await apiFetch(`/bookings/${o.id}/override`, {
          method: 'POST',
          body: JSON.stringify({ action: 'force_cancel' }),
        });
        Object.assign(o, updated);
        renderTable();
        renderControlPanel(o);
        showToast(`${o.orderCode} cancelled & refunded`);
      },
    });
  };
}

function renderTable() {
  const tbody = document.getElementById('ordersTableBody');
  tbody.innerHTML = ordersList
    .map((o) => `
      <tr class="${o.id === selectedId ? 'selected-mint' : ''}" data-id="${o.id}">
        <td>
          <div style="display:flex;align-items:center;gap:10px;">
            <img src="${escapeHtml(o.productImage || '../assets/images/products/macbook.svg')}" width="38" height="28" style="border-radius:6px;object-fit:cover;">
            <div>
              <strong>${escapeHtml(o.orderCode)}</strong>
              <div class="sub-line">${escapeHtml(o.productTitle)}</div>
            </div>
          </div>
        </td>
        <td>
          <div>${escapeHtml(o.userName)} →</div>
          <div class="sub-line">${escapeHtml(o.providerName)}</div>
        </td>
        <td>
          <div>${escapeHtml(o.startDate.split(',')[0])} – ${escapeHtml(o.endDate)}</div>
          <div class="sub-line">${o.days} Days</div>
        </td>
        <td class="tabular-nums">
          <strong>${formatINR(o.totalAmount)}</strong>
          <div class="sub-line">Escrow: ${formatINR(o.escrowAmount)}</div>
        </td>
        <td>${stageBadge(o.stage)}</td>
        <td><span class="icon-btn" style="width:28px;height:28px;">···</span></td>
      </tr>
    `)
    .join('');

  tbody.querySelectorAll('tr[data-id]').forEach((tr) => {
    tr.onclick = () => {
      selectedId = tr.dataset.id;
      renderTable();
      renderControlPanel(ordersList.find((x) => x.id === selectedId));
    };
  });
}

async function loadOrders() {
  try {
    const data = await apiFetch(
      `/bookings?tab=${currentTab}&search=${encodeURIComponent(currentSearch)}&page=${currentPage}&limit=10`
    );
    ordersList = data.items;
    const k = data.kpis || {};
    const kpiVals = document.querySelectorAll('.kpi-grid .kpi-value');
    if (kpiVals.length >= 4) {
      kpiVals[0].textContent = Number(k.activeRentals ?? 0).toLocaleString('en-IN');
      kpiVals[1].textContent = Number(k.outForDelivery ?? 0).toLocaleString('en-IN');
      kpiVals[2].textContent = Number(k.returnInspections ?? 0).toLocaleString('en-IN');
      kpiVals[3].textContent = Number(k.overdueAlerts ?? 0).toLocaleString('en-IN');
    }

    if (!selectedId || !ordersList.some((o) => o.id === selectedId)) {
      selectedId = ordersList[0]?.id || null;
    }
    renderTable();
    renderControlPanel(ordersList.find((o) => o.id === selectedId));

    renderPagination(document.querySelector('.table-footer'), {
      page: data.page || 1,
      totalPages: data.totalPages || 1,
      total: data.total || 0,
      label: 'orders',
      onPageChange: (next) => {
        currentPage = next;
        loadOrders();
      },
    });
  } catch (err) {
    showToast(err.message, 'error');
  }
}

document.getElementById('orderFilterTabs').addEventListener('click', (e) => {
  const btn = e.target.closest('.pill-tab');
  if (!btn) return;
  document.querySelectorAll('#orderFilterTabs .pill-tab').forEach((b) => b.classList.remove('active'));
  btn.classList.add('active');
  currentTab = btn.dataset.tab;
  currentPage = 1;
  loadOrders();
});

document.getElementById('dispatchOverrideBtn').onclick = () => {
  const target = ordersList.find((o) => o.id === selectedId);
  if (target) document.getElementById('overrideQrBtn')?.click();
};

loadOrders();
