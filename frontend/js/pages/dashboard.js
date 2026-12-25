import { apiFetch, createRequestController, getFirebaseAuth, requireAuth } from '../services/api.js';
import { renderSidebar } from '../components/sidebar.js';
import { renderHeader } from '../components/header.js';
import { DEFAULT_PAGE_SIZE, paginateArray, renderPagination } from '../components/pagination.js';
import { openDocViewer } from '../components/doc-viewer.js';
import { isModalOpen, openModal } from '../components/modal.js';
import { showToast } from '../components/toast.js';
import { escapeHtml, formatDateIST, formatINR, getLastNMonths } from '../utils/format.js';

if (!requireAuth()) throw new Error('Unauthorized');

let currentRange = '30d';
let currentMonth = 'all';
let currentFilter = 'all';
let currentSearch = '';
let currentPage = 1;
const nextActivitySignal = createRequestController();

const monthOptions = getLastNMonths(12)
  .map((m) => `<option value="${m.value}">${m.label}</option>`)
  .join('');

renderSidebar('dashboard');
renderHeader({
  breadcrumb: 'Overview / Dashboard',
  title: 'Executive Overview Dashboard',
  searchPlaceholder: 'Search users, providers, orders, GSTIN...',
  actionsHtml: `
    <select class="form-control" id="dashboardMonthSelect" style="width:136px;height:36px;font-size:12px;">
      <option value="all">All Months</option>
      ${monthOptions}
    </select>
    <a href="settings.html#broadcast" class="btn btn-dark">+ Broadcast Alert</a>
  `,
  onSearch: (q) => {
    currentSearch = q;
    currentPage = 1;
    loadActivity();
  },
});

let chartInstance = null;

function formatCompactINR(val) {
  const n = Number(val || 0);
  if (n >= 10000000) return `₹${(n / 10000000).toFixed(1).replace(/\.0$/, '')}Cr`;
  if (n >= 100000) return `₹${(n / 100000).toFixed(1).replace(/\.0$/, '')}L`;
  if (n >= 1000) return `₹${(n / 1000).toFixed(1).replace(/\.0$/, '')}k`;
  return `₹${n}`;
}

function renderChart(chartData) {
  if (!window.Chart) return;
  const chartBox = document.querySelector('.chart-box');
  const canvas = document.getElementById('revenueChart');
  if (!canvas) return;
  const totalSum = [
    ...(chartData.userRevenue || []),
    ...(chartData.providerPayouts || []),
    ...(chartData.escrowHeld || []),
  ].reduce((a, b) => a + Number(b || 0), 0);

  let emptyEl = document.getElementById('chartEmptyState');
  if (totalSum === 0) {
    if (chartInstance) {
      chartInstance.destroy();
      chartInstance = null;
    }
    canvas.style.visibility = 'hidden';
    if (!emptyEl && chartBox) {
      emptyEl = document.createElement('div');
      emptyEl.id = 'chartEmptyState';
      emptyEl.className = 'empty-state';
      emptyEl.style.cssText = 'position:absolute;inset:0;display:flex;align-items:center;justify-content:center;color:var(--text-muted);font-size:13px;';
      emptyEl.textContent = 'No booking or revenue data yet for this period.';
      chartBox.appendChild(emptyEl);
    }
    if (emptyEl) emptyEl.style.display = 'flex';
    return;
  }
  canvas.style.visibility = 'visible';
  if (emptyEl) emptyEl.style.display = 'none';

  const datasets = [
    {
      label: 'User Revenue',
      data: chartData.userRevenue || [],
      backgroundColor: '#1945E6',
      hoverBackgroundColor: '#087BFF',
      borderRadius: 6,
      borderSkipped: false,
      maxBarThickness: 22,
      categoryPercentage: 0.72,
      barPercentage: 0.86,
    },
    {
      label: 'Provider Payouts',
      data: chartData.providerPayouts || [],
      backgroundColor: '#169150',
      hoverBackgroundColor: '#1EA961',
      borderRadius: 6,
      borderSkipped: false,
      maxBarThickness: 22,
      categoryPercentage: 0.72,
      barPercentage: 0.86,
    },
    {
      label: 'Escrow Held',
      data: chartData.escrowHeld || [],
      backgroundColor: '#8A2BE1',
      hoverBackgroundColor: '#A04BFF',
      borderRadius: 6,
      borderSkipped: false,
      maxBarThickness: 22,
      categoryPercentage: 0.72,
      barPercentage: 0.86,
    },
  ];

  const ctx = canvas.getContext('2d');
  if (chartInstance) {
    chartInstance.data.labels = chartData.labels || [];
    chartInstance.data.datasets.forEach((ds, i) => {
      ds.data = datasets[i].data;
    });
    chartInstance.update();
    return;
  }

  chartInstance = new window.Chart(ctx, {
    type: 'bar',
    data: {
      labels: chartData.labels || [],
      datasets,
    },
    options: {
      responsive: true,
      maintainAspectRatio: false,
      interaction: {
        mode: 'index',
        intersect: false,
      },
      animation: {
        duration: 420,
      },
      plugins: {
        legend: { display: false },
        tooltip: {
          enabled: true,
          backgroundColor: '#080B35',
          titleColor: '#FFFFFF',
          bodyColor: '#F0F0FF',
          borderColor: 'rgba(8, 123, 255, 0.35)',
          borderWidth: 1,
          padding: 11,
          cornerRadius: 10,
          displayColors: true,
          boxPadding: 5,
          callbacks: {
            label(context) {
              return ` ${context.dataset.label}: ${formatINR(context.parsed.y || 0)}`;
            },
          },
        },
      },
      scales: {
        x: {
          grid: { display: false },
          border: { color: '#DDE1EB' },
          ticks: {
            color: '#6B6B73',
            font: { size: 11, weight: '500' },
            maxRotation: 0,
            autoSkip: true,
            maxTicksLimit: 12,
          },
        },
        y: {
          beginAtZero: true,
          grid: {
            color: '#ECEEF5',
            drawTicks: false,
          },
          border: { display: false, dash: [4, 4] },
          ticks: {
            color: '#6B6B73',
            font: { size: 11 },
            padding: 8,
            maxTicksLimit: 6,
            callback(value) {
              return formatCompactINR(value);
            },
          },
        },
      },
    },
  });
}

let summarySyncTimer = null;
let isSummarySyncing = false;

async function loadSummary({ skipCache = false, silent = false } = {}) {
  if (isSummarySyncing) return;
  isSummarySyncing = true;
  const chartBox = document.querySelector('.chart-box');
  if (chartBox && !silent) chartBox.style.opacity = '0.6';
  try {
    const data = await apiFetch(
      `/dashboard/summary?range=${currentRange}&month=${currentMonth}`,
      skipCache ? { skipCache: true } : undefined
    );
    const k = data.kpis;
    document.getElementById('kpiRevenue').textContent = formatINR(k.totalRevenue);
    document.getElementById('kpiMom').textContent = k.revenueGrowthMom;
    document.getElementById('kpiUsers').textContent = k.totalUsers.toLocaleString('en-IN');
    document.getElementById('kpiUsersSub').textContent = `${k.activeUsersToday.toLocaleString('en-IN')} active today`;
    document.getElementById('kpiProviders').textContent = k.verifiedProviders.toLocaleString('en-IN');
    document.getElementById('kpiProvidersSub').textContent = `${k.pendingKycProviders} pending KYC`;
    document.getElementById('kpiRentals').textContent = `${k.activeRentals.toLocaleString('en-IN')} Active`;
    document.getElementById('kpiEscrowSub').textContent = k.escrowHeldLabel;

    renderChart(data.chart);

    const actionsEl = document.getElementById('pendingActionsList');
    const pendingList = data.pendingActions || [];
    if (!pendingList.length) {
      actionsEl.innerHTML = `<div class="empty-state" style="padding:18px 8px;">All caught up — no pending admin actions.</div>`;
    } else {
      actionsEl.innerHTML = pendingList
        .map(
          (act) => `
          <div class="action-row" data-action-id="${escapeHtml(act.id || '')}">
            <span>${escapeHtml(act.label)}</span>
            <a href="${escapeHtml(act.route)}" class="btn btn-sm ${act.variant === 'dark' ? 'btn-dark' : 'btn-outline'}">${escapeHtml(act.cta)}</a>
          </div>`
        )
        .join('');
    }
    const lastEl = document.getElementById('dashLastUpdatedText');
    if (lastEl) {
      const nowStr = new Date().toLocaleTimeString('en-IN', {
        timeZone: 'Asia/Kolkata',
        hour: '2-digit',
        minute: '2-digit',
        second: '2-digit',
        hour12: true,
      });
      lastEl.textContent = `Last Updated: ${nowStr} IST`;
    }
  } catch (err) {
    const actionsEl = document.getElementById('pendingActionsList');
    if (actionsEl && !actionsEl.children.length) {
      actionsEl.innerHTML = `<div class="empty-state" style="color:var(--status-rejected-text);padding:16px 8px;">Could not load pending actions.</div>`;
    }
    if (!silent) showToast(err.message, 'error');
  } finally {
    if (chartBox) chartBox.style.opacity = '1';
    isSummarySyncing = false;
  }
}

let ordersUnsub = null;
let ordersPollTimer = null;
let liveBookingsCache = null;
let pendingOrdersRender = false;
let ordersError = '';
let ordersLoading = true;

function formatRelativeTime(iso) {
  if (!iso) return '—';
  const ts = Date.parse(iso);
  if (Number.isNaN(ts)) return '—';
  const diffSec = Math.max(0, Math.floor((Date.now() - ts) / 1000));
  if (diffSec < 60) return `${diffSec}s ago`;
  const diffMin = Math.floor(diffSec / 60);
  if (diffMin < 60) return `${diffMin}m ago`;
  const diffHr = Math.floor(diffMin / 60);
  if (diffHr < 24) return `${diffHr}h ago`;
  const diffDays = Math.floor(diffHr / 24);
  if (diffDays < 30) return `${diffDays}d ago`;
  return formatDateIST(iso, true);
}

const STAGE_LABELS = {
  requested: 'Requested',
  confirmed: 'Confirmed',
  qr_verified: 'Pending Handover',
  pending_handover: 'Pending Handover',
  out_for_delivery: 'Out for Delivery',
  in_transit: 'In Transit',
  in_use: 'Active',
  return_inspection: 'Return Check',
  overdue: 'Overdue',
  completed: 'Completed',
  cancelled: 'Cancelled',
};

function badgeClassForOrder(stage) {
  if (stage === 'cancelled' || stage === 'overdue') return 'badge-danger';
  if (['requested', 'confirmed', 'qr_verified', 'pending_handover', 'return_inspection'].includes(stage)) return 'badge-pending';
  if (stage === 'completed') return 'badge-neutral';
  return 'badge-success';
}

function renderRecentOrdersRows(items, total, page, limit) {
  const tbody = document.getElementById('activityTableBody');
  if (ordersLoading && !items.length) {
    tbody.innerHTML = `<tr><td colspan="7" style="text-align:center;color:var(--text-muted);padding:24px;">Loading recent orders...</td></tr>`;
  } else if (ordersError && !items.length) {
    tbody.innerHTML = `<tr><td colspan="7" style="text-align:center;color:var(--status-rejected-text);padding:24px;">${escapeHtml(ordersError)}</td></tr>`;
  } else if (!items.length) {
    tbody.innerHTML = `<tr><td colspan="7" style="text-align:center;color:var(--text-muted);padding:24px;">No orders yet.</td></tr>`;
  } else {
    tbody.innerHTML = items
      .map((row) => {
        const stage = String(row.stage || '').toLowerCase();
        const badgeCls = badgeClassForOrder(stage);
        return `
          <tr class="clickable-order-row" data-order-id="${escapeHtml(row.id)}" style="cursor:pointer;">
            <td><strong>${escapeHtml(row.orderLabel)}</strong></td>
            <td>${escapeHtml(row.userName)}</td>
            <td>${escapeHtml(row.providerName)}</td>
            <td class="tabular-nums">${escapeHtml(row.amountLabel)}</td>
            <td style="white-space:nowrap;font-size:11.5px;color:var(--text-muted);" title="${escapeHtml(formatDateIST(row.createdAt, true))}">${escapeHtml(formatRelativeTime(row.createdAt))}</td>
            <td><span class="badge ${badgeCls}">${escapeHtml(row.status)}</span></td>
            <td style="text-align:right;">
              <a href="orders.html?id=${encodeURIComponent(row.id)}" class="btn btn-sm btn-dark" onclick="event.stopPropagation();">Manage</a>
            </td>
          </tr>
        `;
      })
      .join('');
    tbody.querySelectorAll('tr.clickable-order-row').forEach((tr) => {
      tr.onclick = () => {
        window.location.href = `orders.html?id=${encodeURIComponent(tr.dataset.orderId)}`;
      };
    });
  }
  const footer = document.querySelector('.table-footer');
  renderPagination(footer, {
    page: page || 1,
    totalPages: Math.max(1, Math.ceil((total || 0) / (limit || 5))),
    total: total || 0,
    label: 'recent orders',
    onPageChange: (next) => {
      currentPage = next;
      if (liveBookingsCache) renderFilteredLiveOrders();
      else loadActivity();
    },
  });
}

function renderFilteredLiveOrders() {
  if (!liveBookingsCache) return;
  const q = currentSearch.toLowerCase().trim();
  const filtered = liveBookingsCache.filter((b) => {
    if (currentMonth !== 'all' && !String(b.createdAt || '').startsWith(currentMonth)) return false;
    const stage = String(b.stage || 'requested').toLowerCase();
    if (currentFilter === 'active' && !['in_use', 'out_for_delivery', 'in_transit', 'overdue'].includes(stage)) return false;
    if (currentFilter === 'pending' && !['requested', 'confirmed', 'qr_verified', 'pending_handover'].includes(stage)) return false;
    if (currentFilter === 'completed' && !['completed', 'return_inspection'].includes(stage)) return false;
    if (q) {
      const hay = `${b.orderCode || ''} ${b.productTitle || ''} ${b.userName || ''} ${b.providerName || ''}`.toLowerCase();
      if (!hay.includes(q)) return false;
    }
    return true;
  });

  const limit = DEFAULT_PAGE_SIZE;
  const maxPage = Math.max(1, Math.ceil(filtered.length / limit));
  if (currentPage > maxPage) currentPage = maxPage;
  const start = (currentPage - 1) * limit;
  const pageItems = filtered.slice(start, start + limit).map((b) => {
    const stage = String(b.stage || 'requested').toLowerCase();
    return {
      id: b.id,
      orderLabel: `${b.productTitle || 'Rental Order'} ${b.orderCode || b.id}`,
      userName: b.userName || 'Customer',
      providerName: b.providerName || 'Provider',
      amountLabel: `₹${Number(b.totalAmount || 0).toLocaleString('en-IN')} / ${b.days || 1} Days`,
      status: STAGE_LABELS[stage] || stage.replaceAll('_', ' '),
      stage,
      createdAt: b.createdAt || '',
    };
  });
  renderRecentOrdersRows(pageItems, filtered.length, currentPage, limit);
}

async function initRealtimeRecentOrders() {
  const statusEl = document.getElementById('recentOrdersStatus');
  try {
    const auth = await getFirebaseAuth();
    if (auth) {
      await auth.authStateReady();
      if (auth.currentUser) {
        const mod = await import('https://www.gstatic.com/firebasejs/10.14.1/firebase-firestore.js');
        const db = mod.getFirestore(auth.app);
        const qRef = mod.query(mod.collection(db, 'bookings'), mod.orderBy('createdAt', 'desc'), mod.limit(50));
        ordersUnsub = mod.onSnapshot(
          qRef,
          (snap) => {
            ordersLoading = false;
            ordersError = '';
            liveBookingsCache = snap.docs.map((d) => ({ id: d.id, ...d.data() }));
            if (statusEl) statusEl.textContent = 'Live • Real-time Firestore updates';
            if (isModalOpen()) {
              pendingOrdersRender = true;
              return;
            }
            renderFilteredLiveOrders();
          },
          () => {
            liveBookingsCache = null;
            ordersError = 'Live stream unavailable; refreshing via API.';
            if (statusEl) statusEl.textContent = 'Live • Auto-refreshing every 60s';
            loadActivity(true);
            if (!ordersPollTimer) {
              ordersPollTimer = setInterval(() => {
                if (document.visibilityState === 'visible') loadActivity(false);
              }, 60000);
            }
          }
        );
        return;
      }
    }
  } catch {
    // fallback to polling below
  }
  if (statusEl) statusEl.textContent = 'Live • Auto-refreshing every 60s';
  loadActivity(false);
  if (!ordersPollTimer) {
    ordersPollTimer = setInterval(() => {
      if (document.visibilityState === 'visible') loadActivity(false);
    }, 60000);
  }
}

async function loadActivity(skipCache = false) {
  if (isModalOpen()) {
    pendingOrdersRender = true;
    return;
  }
  if (liveBookingsCache) {
    renderFilteredLiveOrders();
    return;
  }
  try {
    ordersLoading = true;
    ordersError = '';
    const data = await apiFetch(
      `/dashboard/activity?filter=${currentFilter}&month=${currentMonth}&search=${encodeURIComponent(currentSearch)}&page=${currentPage}&limit=${DEFAULT_PAGE_SIZE}`,
      { signal: nextActivitySignal(), skipCache }
    );
    ordersLoading = false;
    renderRecentOrdersRows(data.items || [], data.total || 0, data.page || 1, data.limit || DEFAULT_PAGE_SIZE);
  } catch (err) {
    ordersLoading = false;
    ordersError = err.message || 'Unable to load orders.';
    renderRecentOrdersRows([], 0, 1, DEFAULT_PAGE_SIZE);
  }
}

window.addEventListener('rentiq:modal-closed', () => {
  if (pendingOrdersRender) {
    pendingOrdersRender = false;
    if (liveBookingsCache) renderFilteredLiveOrders();
    else loadActivity(true);
  }
});

window.addEventListener('pagehide', () => {
  if (ordersUnsub) ordersUnsub();
  if (ordersPollTimer) clearInterval(ordersPollTimer);
  if (summarySyncTimer) clearInterval(summarySyncTimer);
});

document.getElementById('dashboardMonthSelect').addEventListener('change', (e) => {
  currentMonth = e.target.value;
  currentPage = 1;
  loadSummary();
  loadActivity();
});

document.getElementById('rangeTabs').addEventListener('click', (e) => {
  const btn = e.target.closest('.pill-tab');
  if (!btn) return;
  document.querySelectorAll('#rangeTabs .pill-tab').forEach((b) => {
    b.classList.remove('active');
    b.setAttribute('aria-pressed', 'false');
  });
  btn.classList.add('active');
  btn.setAttribute('aria-pressed', 'true');
  currentRange = btn.dataset.range;
  loadSummary();
});

document.getElementById('activityTabs').addEventListener('click', (e) => {
  const btn = e.target.closest('.pill-tab');
  if (!btn) return;
  document.querySelectorAll('#activityTabs .pill-tab').forEach((b) => b.classList.remove('active'));
  btn.classList.add('active');
  currentFilter = btn.dataset.filter;
  currentPage = 1;
  loadActivity();
});

loadSummary();
loadActivity();
initRealtimeRecentOrders();
loadCarouselBanners();
summarySyncTimer = setInterval(() => {
  if (document.visibilityState === 'visible' && !isModalOpen()) {
    loadSummary({ silent: true });
  }
}, 5000);

let carouselBanners = [];
let carouselPage = 1;

async function getBannersCollection() {
  const auth = await getFirebaseAuth();
  if (!auth) return null;
  await auth.authStateReady();
  const mod = await import('https://www.gstatic.com/firebasejs/10.14.1/firebase-firestore.js');
  return { db: mod.getFirestore(auth.app), ...mod };
}

async function loadCarouselBanners() {
  const tbody = document.getElementById('carouselTableBody');
  if (!tbody) return;
  try {
    const fs = await getBannersCollection();
    if (fs) {
      const snap = await fs.getDocs(fs.collection(fs.db, 'banners'));
      carouselBanners = snap.docs.map((d) => ({ id: d.id, ...d.data() }));
    } else {
      const res = await apiFetch('/banners', { skipCache: true });
      carouselBanners = res.items || [];
    }
    // Automatic sorting: active slides first, then newest created first
    carouselBanners.sort((a, b) => {
      const aOn = a.active !== false ? 0 : 1;
      const bOn = b.active !== false ? 0 : 1;
      if (aOn !== bOn) return aOn - bOn;
      return String(b.createdAt || '').localeCompare(String(a.createdAt || ''));
    });
    renderCarouselTable();
  } catch (err) {
    tbody.innerHTML = `<tr><td colspan="5" class="empty-state">Failed to load carousel: ${escapeHtml(err.message)}</td></tr>`;
  }
}

function renderCarouselTable() {
  const tbody = document.getElementById('carouselTableBody');
  if (!tbody) return;
  if (!carouselBanners.length) {
    tbody.innerHTML = `<tr><td colspan="5" class="empty-state">No carousel slides yet. Click "+ Add Slide" to create one.</td></tr>`;
    renderPagination(document.getElementById('carouselFooter'), {
      page: 1,
      totalPages: 1,
      total: 0,
      label: 'slides',
      onPageChange: () => {},
    });
    return;
  }

  const paged = paginateArray(carouselBanners, carouselPage, DEFAULT_PAGE_SIZE);
  carouselPage = paged.page;

  tbody.innerHTML = paged.items
    .map((b) => `
      <tr>
        <td>
          <div style="display:flex;align-items:center;gap:10px;">
            <img src="${escapeHtml(b.imageUrl || '../assets/images/products/hero-camera.svg')}" data-title="${escapeHtml(b.title)}" data-url="${escapeHtml(b.imageUrl || '')}" class="bnr-zoom-img" loading="lazy" width="60" height="38" style="border-radius:8px;object-fit:cover;cursor:pointer;border:1px solid var(--border-subtle);" onerror="this.src='../assets/images/products/hero-camera.svg'">
            <div>
              <strong>${escapeHtml(b.title)}</strong>
              <div style="font-size:11px;color:var(--text-muted);">${escapeHtml(b.subtitle || '')}</div>
            </div>
          </div>
        </td>
        <td>
          <span class="badge badge-neutral">${escapeHtml(b.ctaLabel || 'Explore')}</span>
          <div style="font-size:11px;color:var(--text-muted);margin-top:3px;">${escapeHtml(b.pricePerDayLabel || '')}</div>
        </td>
        <td>
          <div>${escapeHtml(b.targetCategoryName || b.categoryId || '—')}</div>
          <div style="font-size:11px;color:var(--text-muted);">${escapeHtml(b.productId || '')}</div>
        </td>
        <td>
          <label class="toggle">
            <input type="checkbox" class="bnr-active-toggle" data-id="${escapeHtml(b.id)}" ${b.active !== false ? 'checked' : ''}>
            <span class="toggle-slider"></span>
          </label>
        </td>
        <td style="text-align:right;">
          <button type="button" class="btn btn-outline btn-sm bnr-edit-btn" data-id="${escapeHtml(b.id)}">Edit</button>
          <button type="button" class="btn btn-danger-outline btn-sm bnr-del-btn" data-id="${escapeHtml(b.id)}">Delete</button>
        </td>
      </tr>
    `)
    .join('');

  tbody.querySelectorAll('.bnr-zoom-img').forEach((im) => {
    im.onclick = () => {
      if (im.dataset.url) openDocViewer({ title: im.dataset.title, url: im.dataset.url });
    };
  });

  tbody.querySelectorAll('.bnr-active-toggle').forEach((tog) => {
    tog.onchange = async () => {
      try {
        const fs = await getBannersCollection();
        if (fs) {
          await fs.updateDoc(fs.doc(fs.db, 'banners', tog.dataset.id), { active: tog.checked });
        } else {
          await apiFetch(`/banners/${tog.dataset.id}`, { method: 'PATCH', body: JSON.stringify({ active: tog.checked }) });
        }
        showToast(`Slide ${tog.checked ? 'activated' : 'hidden'}`);
      } catch (err) {
        tog.checked = !tog.checked;
        showToast(err.message, 'error');
      }
    };
  });

  tbody.querySelectorAll('.bnr-edit-btn').forEach((btn) => {
    btn.onclick = () => {
      const b = carouselBanners.find((x) => x.id === btn.dataset.id);
      if (b) openBannerModal(b);
    };
  });

  tbody.querySelectorAll('.bnr-del-btn').forEach((btn) => {
    btn.onclick = () => {
      const b = carouselBanners.find((x) => x.id === btn.dataset.id);
      if (!b) return;
      openModal({
        title: `Delete Slide — ${b.title}`,
        bodyHtml: `<p>Remove <strong>${escapeHtml(b.title)}</strong> from the mobile app carousel?</p>`,
        confirmLabel: 'Delete Slide',
        confirmVariant: 'btn-danger-soft',
        onConfirm: async () => {
          const fs = await getBannersCollection();
          if (fs) await fs.deleteDoc(fs.doc(fs.db, 'banners', b.id));
          else await apiFetch(`/banners/${b.id}`, { method: 'DELETE' });
          showToast('Carousel slide deleted');
          loadCarouselBanners();
        },
      });
    };
  });

  renderPagination(document.getElementById('carouselFooter'), {
    page: paged.page,
    totalPages: paged.totalPages,
    total: paged.total,
    label: 'slides',
    onPageChange: (next) => {
      carouselPage = next;
      renderCarouselTable();
    },
  });
}

function openBannerModal(banner = null) {
  openModal({
    title: banner ? `Edit Slide — ${banner.title}` : 'Add Carousel Slide',
    bodyHtml: `
      <div class="form-group">
        <label class="form-label">Slide Title *</label>
        <input class="form-control" id="bnrTitle" value="${escapeHtml(banner?.title || '')}" placeholder="e.g. Rent Pro Tech From ₹399/day" required>
      </div>
      <div class="form-group">
        <label class="form-label">Subtitle</label>
        <input class="form-control" id="bnrSub" value="${escapeHtml(banner?.subtitle || '')}" placeholder="MacBooks, iPhones & Creator Kits">
      </div>
      <div class="form-group">
        <label class="form-label">Banner Image URL *</label>
        <input class="form-control" id="bnrImg" value="${escapeHtml(banner?.imageUrl || '')}" placeholder="https://images.unsplash.com/..." required>
      </div>
      <div style="display:grid;grid-template-columns:1fr 1fr;gap:10px;">
        <div class="form-group">
          <label class="form-label">CTA Button Label</label>
          <input class="form-control" id="bnrCta" value="${escapeHtml(banner?.ctaLabel || 'Explore Deals')}">
        </div>
        <div class="form-group">
          <label class="form-label">Price Label</label>
          <input class="form-control" id="bnrPrice" value="${escapeHtml(banner?.pricePerDayLabel || '')}" placeholder="From ₹399/day">
        </div>
      </div>
      <div style="display:grid;grid-template-columns:1fr 1fr;gap:10px;">
        <div class="form-group">
          <label class="form-label">Target Type</label>
          <select class="form-control" id="bnrTargetType">
            <option value="category" ${(banner?.targetType || (banner?.targetCategoryName ? 'category' : '')) === 'category' ? 'selected' : ''}>Category</option>
            <option value="product" ${(banner?.targetType || (banner?.productId ? 'product' : '')) === 'product' ? 'selected' : ''}>Product</option>
            <option value="sale" ${banner?.targetType === 'sale' ? 'selected' : ''}>Deals / Sale</option>
            <option value="external" ${(banner?.targetType === 'external' || banner?.targetType === 'url') ? 'selected' : ''}>External Link</option>
          </select>
        </div>
        <div class="form-group">
          <label class="form-label">Target ID / URL</label>
          <input class="form-control" id="bnrTargetId" value="${escapeHtml(banner?.targetId || banner?.productId || banner?.targetCategoryName || banner?.ctaUrl || '')}" placeholder="e.g. Electronics, PRD-MBP-M3, or https://...">
        </div>
      </div>
      <div style="display:grid;grid-template-columns:1fr 1fr;gap:8px;">
        <div class="form-group">
          <label class="form-label">Category Name</label>
          <input class="form-control" id="bnrCatName" value="${escapeHtml(banner?.targetCategoryName || '')}" placeholder="Electronics">
        </div>
        <div class="form-group">
          <label class="form-label">Product ID</label>
          <input class="form-control" id="bnrProdId" value="${escapeHtml(banner?.productId || '')}" placeholder="PRD-MBP-M3">
        </div>
      </div>
    `,
    confirmLabel: banner ? 'Save Slide' : 'Create Slide',
    onConfirm: async (modal) => {
      const title = modal.querySelector('#bnrTitle').value.trim();
      const imageUrl = modal.querySelector('#bnrImg').value.trim();
      if (!title || !imageUrl) {
        showToast('Title and Banner Image URL are required', 'error');
        return false;
      }
      const targetType = modal.querySelector('#bnrTargetType').value;
      const targetId = modal.querySelector('#bnrTargetId').value.trim();
      const catName = modal.querySelector('#bnrCatName').value.trim();
      const prodId = modal.querySelector('#bnrProdId').value.trim();
      const payload = {
        title,
        subtitle: modal.querySelector('#bnrSub').value.trim(),
        imageUrl,
        ctaLabel: modal.querySelector('#bnrCta').value.trim() || 'Explore',
        pricePerDayLabel: modal.querySelector('#bnrPrice').value.trim(),
        targetType,
        targetId,
        targetCategoryName: catName || (targetType === 'category' ? targetId : ''),
        productId: prodId || (targetType === 'product' ? targetId : ''),
        targetUrl: targetType === 'external' ? targetId : '',
        active: banner ? banner.active !== false : true,
      };
      try {
        const fs = await getBannersCollection();
        if (fs) {
          const id = banner?.id || `BNR-${String(Date.now()).slice(-4)}`;
          await fs.setDoc(fs.doc(fs.db, 'banners', id), {
            ...payload,
            id,
            createdAt: banner?.createdAt || new Date().toISOString(),
          }, { merge: true });
        } else if (banner) {
          await apiFetch(`/banners/${banner.id}`, { method: 'PATCH', body: JSON.stringify(payload) });
        } else {
          await apiFetch('/banners', { method: 'POST', body: JSON.stringify(payload) });
        }
        showToast(banner ? 'Carousel slide updated' : 'Carousel slide created');
        loadCarouselBanners();
      } catch (err) {
        showToast(err.message, 'error');
        return false;
      }
    },
  });
}

document.getElementById('addBannerBtn')?.addEventListener('click', () => openBannerModal(null));
