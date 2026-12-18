import { apiFetch, createRequestController, getFirebaseAuth, requireAuth } from '../services/api.js';
import { renderSidebar } from '../components/sidebar.js';
import { renderHeader } from '../components/header.js';
import { renderPagination } from '../components/pagination.js';
import { openDocViewer } from '../components/doc-viewer.js';
import { openModal } from '../components/modal.js';
import { showToast } from '../components/toast.js';
import { escapeHtml, formatINR, getLastNMonths } from '../utils/format.js';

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

function renderChart(chartData) {
  if (!window.Chart) return;
  const chartBox = document.querySelector('.chart-box');
  const totalSum = [...(chartData.userRevenue || []), ...(chartData.providerPayouts || []), ...(chartData.escrowHeld || [])]
    .reduce((a, b) => a + Number(b || 0), 0);

  let emptyEl = document.getElementById('chartEmptyState');
  if (totalSum === 0) {
    if (chartInstance) {
      chartInstance.destroy();
      chartInstance = null;
    }
    if (!emptyEl && chartBox) {
      emptyEl = document.createElement('div');
      emptyEl.id = 'chartEmptyState';
      emptyEl.className = 'empty-state';
      emptyEl.style.paddingTop = '85px';
      emptyEl.textContent = 'No data yet for this period.';
      chartBox.appendChild(emptyEl);
    }
    if (emptyEl) emptyEl.style.display = 'block';
    return;
  }
  if (emptyEl) emptyEl.style.display = 'none';

  const ctx = document.getElementById('revenueChart').getContext('2d');
  if (chartInstance) {
    chartInstance.data.labels = chartData.labels;
    chartInstance.data.datasets[0].data = chartData.userRevenue;
    chartInstance.data.datasets[1].data = chartData.providerPayouts;
    chartInstance.data.datasets[2].data = chartData.escrowHeld;
    chartInstance.data.datasets[3].data = chartData.userRevenue;
    chartInstance.data.datasets[4].data = chartData.providerPayouts;
    chartInstance.update();
    return;
  }

  chartInstance = new window.Chart(ctx, {
    data: {
      labels: chartData.labels,
      datasets: [
        {
          type: 'bar',
          label: 'User Revenue',
          data: chartData.userRevenue,
          backgroundColor: '#18191B',
          borderRadius: 4,
          barPercentage: 0.65,
        },
        {
          type: 'bar',
          label: 'Provider Payouts',
          data: chartData.providerPayouts,
          backgroundColor: '#86EFAC',
          borderRadius: 4,
          barPercentage: 0.65,
        },
        {
          type: 'bar',
          label: 'Escrow Held',
          data: chartData.escrowHeld,
          backgroundColor: '#C4B5FD',
          borderRadius: 4,
          barPercentage: 0.65,
        },
        {
          type: 'line',
          label: 'Revenue Trend',
          data: chartData.userRevenue,
          borderColor: '#18191B',
          borderWidth: 2,
          tension: 0.4,
          pointRadius: 0,
        },
        {
          type: 'line',
          label: 'Payout Trend',
          data: chartData.providerPayouts,
          borderColor: '#6EE7B7',
          borderWidth: 2,
          tension: 0.4,
          pointRadius: 0,
        },
      ],
    },
    options: {
      responsive: true,
      maintainAspectRatio: false,
      plugins: { legend: { display: false } },
      scales: {
        x: { grid: { display: false }, border: { display: false } },
        y: {
          beginAtZero: true,
          grid: { color: '#F1F5F9' },
          border: { display: false },
          ticks: { display: false },
        },
      },
    },
  });
}

async function loadSummary() {
  try {
    const data = await apiFetch(`/dashboard/summary?range=${currentRange}&month=${currentMonth}`);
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
    actionsEl.innerHTML = data.pendingActions
      .map(
        (act) => `
        <div class="action-row">
          <span>${escapeHtml(act.label)}</span>
          <a href="${act.route}" class="btn btn-sm ${act.variant === 'dark' ? 'btn-dark' : 'btn-outline'}">${escapeHtml(act.cta)}</a>
        </div>`
      )
      .join('');
  } catch (err) {
    showToast(err.message, 'error');
  }
}

async function loadActivity() {
  try {
    const data = await apiFetch(
      `/dashboard/activity?filter=${currentFilter}&month=${currentMonth}&search=${encodeURIComponent(currentSearch)}&page=${currentPage}&limit=5`,
      { signal: nextActivitySignal() }
    );
    const tbody = document.getElementById('activityTableBody');
    if (!data.items.length) {
      tbody.innerHTML = `<tr><td colspan="6" style="text-align:center;color:var(--text-muted);padding:24px;">No activity found for this filter.</td></tr>`;
    } else {
      tbody.innerHTML = data.items
        .map((row) => {
          let badgeCls = 'badge-success';
          if (row.status === 'Pending Handover') badgeCls = 'badge-pending';
          if (row.status === 'Completed') badgeCls = 'badge-neutral';
          return `
            <tr>
              <td><strong>${escapeHtml(row.orderLabel)}</strong></td>
              <td>${escapeHtml(row.userName)}</td>
              <td>${escapeHtml(row.providerName)}</td>
              <td class="tabular-nums">${escapeHtml(row.amountLabel)}</td>
              <td><span class="badge ${badgeCls}">${escapeHtml(row.status)}</span></td>
              <td style="text-align:right;">
                <a href="orders.html?id=${encodeURIComponent(row.id)}" class="btn btn-sm btn-dark">Manage</a>
              </td>
            </tr>
          `;
        })
        .join('');
    }
    const footer = document.querySelector('.table-footer');
    renderPagination(footer, {
      page: data.page || 1,
      totalPages: Math.max(1, Math.ceil((data.total || 0) / (data.limit || 5))),
      total: data.total || 0,
      label: 'live events',
      onPageChange: (next) => {
        currentPage = next;
        loadActivity();
      },
    });
  } catch (err) {
    showToast(err.message, 'error');
  }
}

document.getElementById('dashboardMonthSelect').addEventListener('change', (e) => {
  currentMonth = e.target.value;
  currentPage = 1;
  loadSummary();
  loadActivity();
});

document.getElementById('rangeTabs').addEventListener('click', (e) => {
  const btn = e.target.closest('.pill-tab');
  if (!btn) return;
  document.querySelectorAll('#rangeTabs .pill-tab').forEach((b) => b.classList.remove('active'));
  btn.classList.add('active');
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
loadCarouselBanners();

let carouselBanners = [];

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
    carouselBanners.sort((a, b) => Number(a.sortOrder ?? 0) - Number(b.sortOrder ?? 0));
    renderCarouselTable();
  } catch (err) {
    tbody.innerHTML = `<tr><td colspan="6" class="empty-state">Failed to load carousel: ${escapeHtml(err.message)}</td></tr>`;
  }
}

function renderCarouselTable() {
  const tbody = document.getElementById('carouselTableBody');
  if (!tbody) return;
  if (!carouselBanners.length) {
    tbody.innerHTML = `<tr><td colspan="6" class="empty-state">No carousel slides yet. Click "+ Add Slide" to create one.</td></tr>`;
    return;
  }

  tbody.innerHTML = carouselBanners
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
        <td class="tabular-nums"><strong>${b.sortOrder ?? 0}</strong></td>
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
            <option value="url" ${banner?.targetType === 'url' ? 'selected' : ''}>External Link</option>
          </select>
        </div>
        <div class="form-group">
          <label class="form-label">Target ID / URL</label>
          <input class="form-control" id="bnrTargetId" value="${escapeHtml(banner?.targetId || banner?.productId || banner?.targetCategoryName || banner?.ctaUrl || '')}" placeholder="e.g. Electronics, PRD-MBP-M3, or https://...">
        </div>
      </div>
      <div style="display:grid;grid-template-columns:1fr 1fr 1fr;gap:8px;">
        <div class="form-group">
          <label class="form-label">Category Name</label>
          <input class="form-control" id="bnrCatName" value="${escapeHtml(banner?.targetCategoryName || '')}" placeholder="Electronics">
        </div>
        <div class="form-group">
          <label class="form-label">Product ID</label>
          <input class="form-control" id="bnrProdId" value="${escapeHtml(banner?.productId || '')}" placeholder="PRD-MBP-M3">
        </div>
        <div class="form-group">
          <label class="form-label">Sort Order</label>
          <input class="form-control tabular-nums" id="bnrOrder" type="number" min="0" value="${banner?.sortOrder ?? carouselBanners.length}">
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
        ctaUrl: targetType === 'url' ? targetId : '',
        sortOrder: Number(modal.querySelector('#bnrOrder').value || 0),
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
