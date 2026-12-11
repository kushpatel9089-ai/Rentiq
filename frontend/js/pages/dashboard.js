import { apiFetch, createRequestController, requireAuth } from '../services/api.js';
import { renderSidebar } from '../components/sidebar.js';
import { renderHeader } from '../components/header.js';
import { renderPagination } from '../components/pagination.js';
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
