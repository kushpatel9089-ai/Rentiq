import { apiFetch, requireAuth } from '../services/api.js';
import { renderSidebar } from '../components/sidebar.js';
import { renderHeader } from '../components/header.js';
import { DEFAULT_PAGE_SIZE, renderPagination } from '../components/pagination.js';
import { openModal } from '../components/modal.js';
import { showToast } from '../components/toast.js';
import { escapeHtml, formatDateIST, formatINR } from '../utils/format.js';

if (!requireAuth()) throw new Error('Unauthorized');

const _ordParams = new URLSearchParams(window.location.search);
let currentTab = 'all';
let currentSearch = '';
let currentPage = 1;
let currentUserFilter = _ordParams.get('user') || '';
let currentUserFilterName = _ordParams.get('userName') || '';
let ordersList = [];
let selectedId = _ordParams.get('id');

renderSidebar('orders');
renderHeader({
  breadcrumb: 'Admin / Operations',
  title: 'Live Orders & Delivery Control',
  searchPlaceholder: 'Search Order ID #RLX, renter, provider, courier...',
  actionsHtml: `
    <button type="button" class="btn btn-dark" id="dispatchOverrideBtn">+ Dispatch Override</button>
    <span class="badge badge-success" style="height:32px;padding:0 12px;">System: Live</span>
  `,
  onSearch: (q) => {
    currentSearch = q;
    currentPage = 1;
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
  const [cls, label] = map[stage] || ['badge-neutral', escapeHtml(stage || 'Unknown')];
  return `<span class="badge ${cls}">${label}</span>`;
}

function resolveOrderLocation(o) {
  const num = (v) => (v !== undefined && v !== null && v !== '' && Number.isFinite(Number(v)) ? Number(v) : null);
  const coordPairs = [
    [o.deliveryLat, o.deliveryLng],
    [o.courierLat, o.courierLng],
    [o.lat, o.lng],
    [o.latitude, o.longitude],
    [o.deliveryLocation?.lat, o.deliveryLocation?.lng],
    [o.deliveryLocation?.latitude, o.deliveryLocation?.longitude],
    [o.deliveryLocation?._latitude, o.deliveryLocation?._longitude],
    [o.location?.lat, o.location?.lng],
    [o.location?.latitude, o.location?.longitude],
    [o.location?._latitude, o.location?._longitude],
    [o.coordinates?.lat, o.coordinates?.lng],
  ];
  let lat = null;
  let lng = null;
  for (const [a, b] of coordPairs) {
    const na = num(a);
    const nb = num(b);
    if (na !== null && nb !== null) {
      lat = na;
      lng = nb;
      break;
    }
  }

  const rawAddress = (
    o.deliveryAddress ||
    o.shippingAddress ||
    o.address ||
    o.deliveryLocation?.address ||
    o.location?.address ||
    o.userLocation ||
    o.locationName ||
    o.city ||
    ''
  ).toString().trim();

  const city = (o.userCity || o.city || '').toString().trim();
  const fullAddress = rawAddress
    ? (city && !rawAddress.toLowerCase().includes(city.toLowerCase()) ? `${rawAddress}, ${city}` : rawAddress)
    : (lat !== null && lng !== null ? `${lat.toFixed(5)}, ${lng.toFixed(5)}` : 'Location not provided');

  const query = lat !== null && lng !== null ? `${lat},${lng}` : fullAddress;
  return {
    lat,
    lng,
    label: rawAddress || fullAddress,
    fullAddress,
    query,
    embedUrl: `https://maps.google.com/maps?q=${encodeURIComponent(query)}&z=15&output=embed`,
    externalUrl: `https://www.google.com/maps/search/?api=1&query=${encodeURIComponent(query)}`,
  };
}

function openOrderMapModal(o) {
  const loc = resolveOrderLocation(o);
  const isCancelled = o.stage === 'cancelled';
  const coordsText = loc.lat !== null && loc.lng !== null
    ? `${loc.lat.toFixed(6)}, ${loc.lng.toFixed(6)}`
    : 'Geocoded from delivery address';

  openModal({
    title: `Live Location — ${o.orderCode}`,
    confirmLabel: 'Open in Google Maps ↗',
    cancelLabel: 'Close',
    bodyHtml: `
      <div style="border-radius:10px;overflow:hidden;border:1px solid var(--border-subtle);background:#EEF2F6;margin-bottom:12px;">
        <iframe
          src="${escapeHtml(loc.embedUrl)}"
          title="Order Location Map"
          style="width:100%;height:320px;border:0;display:block;"
          loading="lazy"
          referrerpolicy="no-referrer-when-downgrade"
          allowfullscreen
        ></iframe>
      </div>
      <div style="display:grid;grid-template-columns:1fr 1fr;gap:10px;font-size:12.5px;">
        <div style="border:1px solid var(--border-subtle);border-radius:8px;padding:10px;">
          <div class="sub-line" style="margin-bottom:3px;">Delivery / Drop Location</div>
          <div style="font-weight:600;">${escapeHtml(loc.fullAddress)}</div>
          <div class="sub-line" style="margin-top:4px;">Coords: ${escapeHtml(coordsText)}</div>
        </div>
        <div style="border:1px solid var(--border-subtle);border-radius:8px;padding:10px;">
          <div class="sub-line" style="margin-bottom:3px;">Courier &amp; Route</div>
          <div style="font-weight:600;">${isCancelled ? 'Order Cancelled • Escrow Refunded' : `${escapeHtml(o.courierName || 'Unassigned')} (${o.courierEtaMins || 12} mins)`}</div>
          <div class="sub-line" style="margin-top:4px;">${escapeHtml(o.userName)} → ${escapeHtml(o.providerName)}</div>
        </div>
      </div>
    `,
    onConfirm: async () => {
      window.open(loc.externalUrl, '_blank', 'noopener,noreferrer');
      return false;
    },
  });
}

function renderControlPanel(o) {
  const panel = document.getElementById('orderControlPanel');
  if (!o) {
    panel.innerHTML = `<div style="color:var(--text-muted);">Select an order to inspect.</div>`;
    return;
  }

  const isCancelled = o.stage === 'cancelled';
  const loc = resolveOrderLocation(o);
  const steps = isCancelled
    ? [
        { key: 'booked', label: 'Booked' },
        { key: 'qr_verified', label: 'QR Verified' },
        { key: 'in_transit', label: 'In Transit' },
        { key: 'cancelled', label: 'Cancelled', cancelled: true },
      ]
    : [
        { key: 'booked', label: 'Booked' },
        { key: 'qr_verified', label: 'QR Verified' },
        { key: 'in_transit', label: 'In Transit' },
        { key: 'delivered', label: 'Delivered' },
      ];
  const timeline = o.timeline || [];

  panel.innerHTML = `
    <div style="display:flex;align-items:center;justify-content:space-between;gap:8px;">
      <strong style="font-size:13.5px;">Order Control ${escapeHtml(o.orderCode)}</strong>
      ${isCancelled
        ? `<span class="badge badge-rejected">Cancelled</span>`
        : `<span class="badge badge-success">Active • ${escapeHtml(String(o.stage || 'requested').replaceAll('_', ' '))}</span>`}
    </div>

    <div class="map-card" id="orderMapCard" role="button" tabindex="0" title="Click to open full map">
      <iframe src="${escapeHtml(loc.embedUrl)}" title="Delivery Location Preview" loading="lazy" referrerpolicy="no-referrer-when-downgrade"></iframe>
      <button type="button" class="map-open-btn" id="openMapBtn">Open Map ↗</button>
      <div class="map-pill">${isCancelled ? '✕ Order Cancelled • Escrow Refunded' : `📍 ${escapeHtml(loc.label)}${o.courierName ? ` • ${escapeHtml(o.courierName)}` : ''}${o.courierEtaMins ? ` (${o.courierEtaMins}m)` : ''}`}</div>
    </div>

    <div style="border:1px solid var(--border-subtle);border-radius:10px;padding:10px;font-size:12px;">
      <div>User: <strong>${escapeHtml(o.userName || 'Customer')}</strong>${o.renterKycVerified ? ' (KYC Verified)' : ''} → Provider: <strong>${escapeHtml(o.providerName || 'Provider')}</strong></div>
      <div class="sub-line" style="margin-top:4px;">
        <a href="products.html?id=${encodeURIComponent(o.productId || '')}&from=orders" style="font-weight:600;color:var(--accent-mint-text);text-decoration:underline;">${escapeHtml(o.productTitle)}</a> • ${o.days} Days • ${formatINR(o.totalAmount)}
      </div>
      ${isCancelled ? `
        <div style="margin-top:6px;padding:6px 8px;border-radius:6px;background:rgba(239,68,68,0.08);color:var(--status-rejected-text);">
          <strong>Reason:</strong> ${escapeHtml(o.cancellationReason || 'Cancelled')} •
          <strong>Refund:</strong> ${escapeHtml((o.refundStatus || 'not_applicable').replaceAll('_', ' '))}
          ${o.refundAmount ? `(${formatINR(o.refundAmount)})` : ''}
        </div>
      ` : ''}
    </div>

    <div class="timeline">
      ${steps.map((s) => {
        if (s.cancelled) {
          return `<div class="t-step done" style="color:var(--status-rejected-text);"><div class="t-dot" style="background:var(--status-rejected);">✕</div>${s.label}</div>`;
        }
        const done = timeline.includes(s.key);
        return `<div class="t-step ${done ? 'done' : ''}"><div class="t-dot">${done ? '✓' : ''}</div>${s.label}</div>`;
      }).join('')}
    </div>

    <div style="font-weight:700;font-size:12.5px;margin-bottom:8px;">Admin Override Controls</div>
    <div style="display:flex;flex-direction:column;gap:8px;">
      <button type="button" class="btn btn-dark btn-block btn-sm" id="overrideQrBtn" ${isCancelled ? 'disabled' : ''}>Override QR / Force Handover</button>
      <div style="display:grid;grid-template-columns:1fr 1fr;gap:8px;">
        <button type="button" class="btn btn-outline btn-sm" id="extendBtn" ${isCancelled ? 'disabled' : ''}>Extend Rental Dates</button>
        <button type="button" class="btn btn-danger-outline btn-sm" id="forceCancelBtn" ${isCancelled ? 'disabled' : ''}>${isCancelled ? 'Cancelled' : 'Force Cancel &amp; Refund'}</button>
      </div>
    </div>
    <div class="sub-line" style="margin-top:10px;">Updated ${escapeHtml(o.updatedAt ? (String(o.updatedAt).includes('T') ? formatDateIST(o.updatedAt, true) : String(o.updatedAt)) : '—')}</div>
  `;

  const mapCard = panel.querySelector('#orderMapCard');
  if (mapCard) {
    mapCard.onclick = () => openOrderMapModal(o);
    mapCard.onkeydown = (e) => {
      if (e.key === 'Enter' || e.key === ' ') {
        e.preventDefault();
        openOrderMapModal(o);
      }
    };
  }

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
      bodyHtml: `<p>Cancel rental and release full deposit held of <strong>${formatINR(o.escrowAmount)}</strong> back to ${escapeHtml(o.userName)}?</p>`,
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
  if (!ordersList.length) {
    tbody.innerHTML = `<tr><td colspan="5" class="empty-state">No orders found.</td></tr>`;
    return;
  }
  tbody.innerHTML = ordersList
    .map((o) => `
      <tr class="${o.id === selectedId ? 'selected-mint' : ''}" data-id="${o.id}">
        <td>
          <div style="display:flex;align-items:center;gap:10px;">
            <a href="products.html?id=${encodeURIComponent(o.productId || '')}&from=orders" onclick="event.stopPropagation();">
              <img src="${escapeHtml(o.productImage || '../assets/images/products/macbook.svg')}" loading="lazy" width="38" height="28" style="border-radius:6px;object-fit:cover;" onerror="this.src='../assets/images/products/macbook.svg'">
            </a>
            <div>
              <strong>${escapeHtml(o.orderCode)}</strong>
              <div class="sub-line">
                <a href="products.html?id=${encodeURIComponent(o.productId || '')}&from=orders" onclick="event.stopPropagation();" style="color:var(--accent-mint-text);text-decoration:underline;">
                  ${escapeHtml(o.productTitle)}
                </a>
              </div>
            </div>
          </div>
        </td>
        <td>
          <div>${escapeHtml(o.userName)} →</div>
          <div class="sub-line">${escapeHtml(o.providerName)}</div>
        </td>
        <td>
          <div>${escapeHtml(String(o.startDate || '—').split(',')[0])} – ${escapeHtml(o.endDate || '—')}</div>
          <div class="sub-line">${o.days || 1} Days</div>
        </td>
        <td class="tabular-nums">
          <strong>${formatINR(o.totalAmount)}</strong>
          <div class="sub-line">Escrow: ${formatINR(o.escrowAmount)}</div>
        </td>
        <td>${stageBadge(o.stage)}</td>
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
    const userParam = currentUserFilter ? `&userId=${encodeURIComponent(currentUserFilter)}` : '';
    const data = await apiFetch(
      `/bookings?tab=${currentTab}&search=${encodeURIComponent(currentSearch)}${userParam}&page=${currentPage}&limit=${DEFAULT_PAGE_SIZE}`
    );
    let filterBanner = document.getElementById('ordersUserFilterBanner');
    if (currentUserFilter) {
      if (!filterBanner) {
        filterBanner = document.createElement('div');
        filterBanner.id = 'ordersUserFilterBanner';
        filterBanner.style.cssText = 'display:flex;align-items:center;justify-content:space-between;gap:10px;padding:8px 12px;margin-bottom:10px;border-radius:10px;background:var(--accent-lavender-soft);border:1px solid #DEC8FA;font-size:12px;';
        document.getElementById('orderFilterTabs')?.parentElement?.after(filterBanner);
      }
      filterBanner.innerHTML = `<span>Showing rental history for <strong>${escapeHtml(currentUserFilterName || currentUserFilter)}</strong></span><button type="button" class="btn btn-outline btn-sm" id="clearUserFilterBtn">Show All Orders</button>`;
      filterBanner.querySelector('#clearUserFilterBtn').onclick = () => {
        currentUserFilter = '';
        currentUserFilterName = '';
        currentPage = 1;
        filterBanner.remove();
        loadOrders();
      };
    } else if (filterBanner) {
      filterBanner.remove();
    }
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
  if (!target) {
    showToast('Select an order first', 'error');
    return;
  }
  const btn = document.getElementById('overrideQrBtn');
  if (!btn || btn.disabled) {
    showToast('Dispatch override is unavailable for this order', 'error');
    return;
  }
  btn.click();
};

loadOrders();
