import { requireAuth, apiFetch, getAdminProfile } from '../services/api.js';
import { renderSidebar } from '../components/sidebar.js';
import { renderHeader } from '../components/header.js';
import { escapeHtml } from '../utils/format.js';
import {
  formatPlainDate,
  formatRupees,
  loadStrings,
  maybeShowFirstTimeTour,
  plainError,
  t,
} from '../utils/i18n.js';

requireAuth();
renderSidebar('dashboard');

const admin = getAdminProfile() || { name: 'Admin' };
const hour = new Date().getHours();
const firstName = String(admin.name || 'Admin').split(' ')[0];

renderHeader({
  breadcrumb: 'Rentiq Admin',
  title: `${hour < 12 ? 'Good morning' : hour < 17 ? 'Good afternoon' : 'Good evening'}, ${firstName}`,
});

let chartInstance = null;

function isSameLocalDay(iso) {
  if (!iso) return false;
  const d = new Date(iso);
  if (Number.isNaN(d.getTime())) return false;
  const now = new Date();
  return d.getFullYear() === now.getFullYear() &&
    d.getMonth() === now.getMonth() &&
    d.getDate() === now.getDate();
}

function renderAttentionCards({ productsWaiting, idChecksWaiting, moneyWaiting, openTickets, returnsDue, goingOut }) {
  const host = document.getElementById('attentionGrid');
  if (!host) return;
  const items = [
    { count: productsWaiting, label: t('home.productsWaiting', 'Products waiting for approval'), btn: t('home.reviewBtn', 'Review'), href: 'approvals.html?tab=products' },
    { count: idChecksWaiting, label: t('home.idChecksWaiting', 'ID checks waiting'), btn: t('home.checkBtn', 'Check'), href: 'approvals.html?tab=ids' },
    { count: moneyWaiting, label: t('home.moneyWaiting', 'Money requests waiting'), btn: t('home.viewBtn', 'View'), href: 'approvals.html?tab=money' },
    { count: openTickets, label: t('home.openTickets', 'Open help requests'), btn: t('home.replyBtn', 'Reply'), href: 'disputes.html' },
    { count: returnsDue, label: t('home.returnsDue', 'Returns due today'), btn: t('home.trackBtn', 'Track'), href: 'orders.html?filter=return_due' },
    { count: goingOut, label: t('home.ordersGoingOut', 'Orders going out today'), btn: t('home.seeOrdersBtn', 'See orders'), href: 'orders.html?filter=active' },
  ];
  host.innerHTML = items.map((it) => `
    <div class="attention-card ${it.count > 0 ? 'has-items' : ''}">
      <div class="attention-count tabular-nums">${it.count}</div>
      <div class="attention-label">${escapeHtml(it.label)}</div>
      <a class="btn ${it.count > 0 ? 'btn-primary' : 'btn-outline'} btn-sm" href="${it.href}" style="align-self:flex-start;margin-top:auto;">${escapeHtml(it.btn)} →</a>
    </div>
  `).join('');
}

function renderSevenDayBarChart(bookings) {
  const canvas = document.getElementById('sevenDayChart');
  if (!canvas || typeof window.Chart === 'undefined') return;
  const days = [];
  const counts = [];
  const today = new Date();
  const months = ['Jan','Feb','Mar','Apr','May','Jun','Jul','Aug','Sep','Oct','Nov','Dec'];
  for (let i = 6; i >= 0; i--) {
    const d = new Date(today.getFullYear(), today.getMonth(), today.getDate() - i);
    days.push(d);
    counts.push(0);
  }
  bookings.forEach((b) => {
    const raw = b.createdAt || b.bookedAt;
    if (!raw) return;
    const bd = new Date(raw);
    if (Number.isNaN(bd.getTime())) return;
    for (let i = 0; i < days.length; i++) {
      if (bd.getFullYear() === days[i].getFullYear() &&
          bd.getMonth() === days[i].getMonth() &&
          bd.getDate() === days[i].getDate()) {
        counts[i] += 1;
        break;
      }
    }
  });
  if (chartInstance) chartInstance.destroy();
  chartInstance = new window.Chart(canvas.getContext('2d'), {
    type: 'bar',
    data: {
      labels: days.map((d) => `${d.getDate()} ${months[d.getMonth()]}`),
      datasets: [{
        label: 'Orders',
        data: counts,
        backgroundColor: '#1945E6',
        borderRadius: 8,
        maxBarThickness: 36,
      }],
    },
    options: {
      responsive: true,
      maintainAspectRatio: false,
      plugins: { legend: { display: false } },
      scales: {
        y: { beginAtZero: true, ticks: { precision: 0, font: { size: 13 } }, grid: { color: '#ECEEF2' } },
        x: { grid: { display: false }, ticks: { font: { size: 13 } } },
      },
    },
  });
}

async function loadHome() {
  await loadStrings().catch(() => {});
  const setText = (id, key, fb) => {
    const el = document.getElementById(id);
    if (el) el.textContent = t(key, fb);
  };
  setText('attnTitle', 'home.attentionTitle', 'Needs your attention');
  setText('attnSub', 'home.attentionSub', 'Tap any card to review and finish the task');
  setText('todayTitle', 'home.todayTitle', 'Today at a glance');
  setText('trendTitle', 'home.trendTitle', 'Orders in the last 7 days');
  setText('recentActTitle', 'home.recentActivityTitle', 'Recent activity');
  setText('seeAllActLink', 'home.seeAllActivity', 'See full history');

  try {
    const [productsRes, usersRes, providersRes, withdrawalsRes, ticketsRes, ordersRes, activityRes] = await Promise.all([
      apiFetch('/products?limit=200').catch(() => ({ items: [] })),
      apiFetch('/users?limit=200').catch(() => ({ items: [] })),
      apiFetch('/providers?limit=200').catch(() => ({ items: [] })),
      apiFetch('/admin/withdrawals?status=pending').catch(() => ({ items: [] })),
      apiFetch('/admin/support-tickets').catch(() => ({ items: [] })),
      apiFetch('/bookings?limit=200').catch(() => ({ items: [] })),
      apiFetch('/admin/activity-history?limit=4').catch(() => ({ items: [] })),
    ]);

    const products = productsRes.items || [];
    const users = usersRes.items || [];
    const providers = providersRes.items || [];
    const withdrawals = withdrawalsRes.items || [];
    const tickets = ticketsRes.items || [];
    const orders = ordersRes.items || [];
    const activity = activityRes.items || [];

    const productsWaiting = products.filter((p) => ['pending', 'pending_review'].includes(String(p.status || '').toLowerCase())).length;
    const userIdsWaiting = users.filter((u) => String(u.kycStatus || '').toLowerCase() === 'pending').length;
    const provIdsWaiting = providers.filter((p) => ['pending', 'kyc_pending'].includes(String(p.kycStatus || '').toLowerCase())).length;
    const moneyWaiting = withdrawals.filter((w) => ['pending', 'requested'].includes(String(w.status || '').toLowerCase())).length;
    const openTickets = tickets.filter((tk) => ['open', 'in_progress', 'investigating'].includes(String(tk.status || '').toLowerCase())).length;
    const returnsDue = orders.filter((o) => isSameLocalDay(o.endDate || o.returnDate) && !['completed', 'returned', 'cancelled'].includes(String(o.status || '').toLowerCase())).length;
    const goingOut = orders.filter((o) => isSameLocalDay(o.startDate || o.deliveryDate) && !['cancelled'].includes(String(o.status || '').toLowerCase())).length;

    renderAttentionCards({
      productsWaiting,
      idChecksWaiting: userIdsWaiting + provIdsWaiting,
      moneyWaiting,
      openTickets,
      returnsDue,
      goingOut,
    });

    const ordersTodayList = orders.filter((o) => isSameLocalDay(o.createdAt || o.bookedAt));
    const moneyToday = ordersTodayList.reduce((acc, o) => acc + Number(o.totalAmount || 0), 0);
    const activeRentals = orders.filter((o) => !['completed', 'returned', 'cancelled', 'rejected'].includes(String(o.status || '').toLowerCase())).length;
    const newPeople = users.filter((u) => isSameLocalDay(u.createdAt)).length;

    document.getElementById('gOrdersToday').textContent = String(ordersTodayList.length);
    document.getElementById('gMoneyToday').textContent = formatRupees(moneyToday);
    document.getElementById('gDeliveriesToday').textContent = String(goingOut);
    document.getElementById('gReturnsToday').textContent = String(returnsDue);
    document.getElementById('gNewPeople').textContent = String(newPeople);
    document.getElementById('gActiveRentals').textContent = String(activeRentals);

    renderSevenDayBarChart(orders);

    const actHost = document.getElementById('recentActivityList');
    if (!activity.length) {
      actHost.innerHTML = `<div style="color:var(--text-muted);font-size:15px;">${escapeHtml(t('home.noActivity', 'No actions recorded yet.'))}</div>`;
    } else {
      actHost.innerHTML = activity.map((a) => `
        <div style="padding:10px 12px;border:1px solid var(--border-card);border-radius:12px;background:#F8FAFC;">
          <div style="font-size:14.5px;font-weight:600;color:var(--text-primary);">${escapeHtml(a.message)}</div>
          <div style="font-size:12.5px;color:var(--text-muted);margin-top:2px;">${escapeHtml(formatPlainDate(a.createdAt))}</div>
        </div>
      `).join('');
    }
    maybeShowFirstTimeTour();
  } catch (err) {
    document.getElementById('attentionGrid').innerHTML =
      `<div style="color:var(--status-rejected-text);font-size:15px;">${escapeHtml(plainError(err))}</div>`;
  }
}

loadHome();
