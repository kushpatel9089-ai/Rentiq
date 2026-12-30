import { apiFetch, clearApiCache, requireAuth } from '../services/api.js';
import { renderSidebar } from '../components/sidebar.js';
import { renderHeader } from '../components/header.js';
import { DEFAULT_PAGE_SIZE, renderPagination } from '../components/pagination.js';
import { openModal } from '../components/modal.js';
import { showToast } from '../components/toast.js';
import { debounce, downloadCsvText, escapeHtml, formatDateIST, formatINR, getLastNMonths } from '../utils/format.js';

if (!requireAuth()) throw new Error('Unauthorized');

const _finParams = new URLSearchParams(window.location.search);
const _allowedFinTabs = new Set(['provider_payouts', 'user_refunds', 'all', 'tax_invoices']);
let currentTab = _allowedFinTabs.has(_finParams.get('tab')) ? _finParams.get('tab') : 'provider_payouts';
let currentStatus = _finParams.get('status') || 'all';
let currentSearch = '';
let currentMonth = 'all';
let currentPage = 1;
let lastLoadedRules = null;
const autoOpenBatch = _finParams.get('openBatch') === '1';

const monthOptions = getLastNMonths(12)
  .map((m) => `<option value="${m.value}">${m.label}</option>`)
  .join('');

renderSidebar('finance');
if (currentTab !== 'provider_payouts') {
  document.querySelectorAll('#financeTabs .pill-tab').forEach((b) => {
    b.classList.toggle('active', b.dataset.tab === currentTab);
  });
}
if (currentStatus !== 'all') {
  const stSel = document.getElementById('txStatusSelect');
  if (stSel) stSel.value = currentStatus;
}
renderHeader({
  breadcrumb: 'Rentiq Admin Panel • Finance & Deposit held',
  title: 'Finance, Deposit held & Money request Control',
  searchPlaceholder: '',
  actionsHtml: `
    <select class="form-control" id="financeMonthSelect" style="width:136px;height:36px;font-size:12px;">
      <option value="all">All Months</option>
      ${monthOptions}
    </select>
    <button type="button" class="btn btn-outline" id="gstReportBtn">↓ Download Monthly tax report</button>
    <button type="button" class="btn btn-dark" id="batchPayoutBtn">Review Money request Batch →</button>
  `,
});

function statusBadge(s) {
  if (s === 'ready' || s === 'approved' || s === 'released' || s === 'completed') {
    const label = s === 'ready' ? 'Ready' : s === 'approved' ? 'Approved' : s === 'completed' ? 'Completed' : 'Released';
    return `<span class="badge badge-success">${label}</span>`;
  }
  if (s === 'approved_processing' || s === 'processing') {
    return `<span class="badge badge-pending">Approved • Processing</span>`;
  }
  if (s === 'under_review' || s === 'pending' || s === 'held') {
    const label = s === 'under_review' ? 'Under Review' : (s === 'held' ? 'Held' : 'Pending');
    return `<span class="badge badge-pending">${label}</span>`;
  }
  return `<span class="badge badge-danger">${escapeHtml(String(s || '').replaceAll('_', ' '))}</span>`;
}

function actionButtons(tx) {
  if (tx.status === 'released' || tx.status === 'completed') {
    return `<span class="sub-line">Settled</span>`;
  }
  if (tx.status === 'approved_processing' || tx.status === 'processing') {
    return `<span class="sub-line" title="Awaiting backend/gateway settlement verification">Awaiting Settlement</span>`;
  }
  if (tx.type === 'user_refund' && tx.status === 'approved') {
    return `<button type="button" class="btn btn-dark btn-sm tx-act" data-id="${tx.id}" data-act="refund">Refund Now</button>`;
  }
  if (tx.status === 'under_review') {
    return `<button type="button" class="btn btn-outline btn-sm tx-act" data-id="${tx.id}" data-act="inspect">Inspect</button>`;
  }
  if (tx.type === 'provider_payout') {
    return `
      <div style="display:flex;gap:6px;">
        <button type="button" class="btn btn-dark btn-sm tx-approve-payout" data-id="${tx.id}">Approve</button>
        <button type="button" class="btn btn-outline btn-sm tx-act" data-id="${tx.id}" data-act="hold">Hold</button>
      </div>
    `;
  }
  return `
    <div style="display:flex;gap:6px;">
      <button type="button" class="btn btn-dark btn-sm tx-act" data-id="${tx.id}" data-act="release">Release</button>
      <button type="button" class="btn btn-outline btn-sm tx-act" data-id="${tx.id}" data-act="hold">Hold</button>
    </div>
  `;
}

async function loadTransactions() {
  try {
    const data = await apiFetch(
      `/finance/transactions?tab=${currentTab}&status=${currentStatus}&month=${currentMonth}&search=${encodeURIComponent(currentSearch)}&page=${currentPage}&limit=${DEFAULT_PAGE_SIZE}`
    );
    const tbody = document.getElementById('financeTableBody');
    if (!data.items.length) {
      tbody.innerHTML = `<tr><td colspan="6" style="text-align:center;color:var(--text-muted);padding:24px;">No transactions found.</td></tr>`;
    } else {
      tbody.innerHTML = data.items
        .map((tx) => `
          <tr>
            <td><strong>${escapeHtml(tx.refCode)}</strong></td>
            <td>
              <strong>${escapeHtml(tx.recipientName)}</strong>
              <div class="sub-line">(${escapeHtml(tx.recipientRole)})</div>
            </td>
            <td>
              <div>${escapeHtml(tx.orderCode)}</div>
              <div class="sub-line">${(tx.breakdown || []).map((b) => `• ${escapeHtml(b)}`).join(' &nbsp; ')}</div>
            </td>
            <td class="tabular-nums"><strong>${formatINR(tx.netAmount)}</strong></td>
            <td>${statusBadge(tx.status)}</td>
            <td>${actionButtons(tx)}</td>
          </tr>
        `)
        .join('');

      tbody.querySelectorAll('.tx-approve-payout').forEach((btn) => {
        btn.onclick = async () => {
          btn.disabled = true;
          try {
            await apiFetch(`/finance/payouts/${encodeURIComponent(btn.dataset.id)}/approve`, {
              method: 'POST',
            });
            clearApiCache();
            showToast('Money request approved (waiting for bank transfer).');
            loadSummary();
            loadTransactions();
          } catch (err) {
            showToast(err.message, 'error');
            btn.disabled = false;
          }
        };
      });

      tbody.querySelectorAll('.tx-act').forEach((btn) => {
        btn.onclick = async () => {
          btn.disabled = true;
          try {
            await apiFetch(`/finance/transactions/${btn.dataset.id}/action`, {
              method: 'POST',
              body: JSON.stringify({ action: btn.dataset.act }),
            });
            showToast(`Transaction ${btn.dataset.id} updated`);
            loadSummary();
            loadTransactions();
          } catch (err) {
            showToast(err.message, 'error');
            btn.disabled = false;
          }
        };
      });
    }

    let footer = document.getElementById('financePagination');
    if (!footer) {
      footer = document.createElement('div');
      footer.id = 'financePagination';
      footer.className = 'table-footer';
      document.querySelector('.table-wrap').after(footer);
    }
    renderPagination(footer, {
      page: data.page || 1,
      totalPages: data.totalPages || 1,
      total: data.total || 0,
      label: 'transactions',
      onPageChange: (next) => {
        currentPage = next;
        loadTransactions();
      },
    });
  } catch (err) {
    showToast(err.message, 'error');
  }
}

async function loadSummary() {
  try {
    const summary = await apiFetch(`/finance/summary?month=${currentMonth}`);
    const k = summary.kpis || {};
    document.getElementById('finCommission').textContent = formatINR(k.commissionEarned);
    document.getElementById('finCommissionSub').textContent = k.commissionGrowth || '12% system fee';
    document.getElementById('finEscrow').textContent = formatINR(k.escrowHeld);
    document.getElementById('finHoldsSub').textContent = `${k.activeHolds || 0} active holds`;
    document.getElementById('finPending').textContent = formatINR(k.pendingPayouts);
    document.getElementById('finReadySub').textContent = `${k.readyToRelease || 0} ready to release`;
    document.getElementById('finRefunds').textContent = formatINR(k.refundsQueue);
    document.getElementById('finAwaitSub').textContent = `${k.awaitingRefunds || 0} deposits awaiting`;

    const r = summary.rules || {};
    lastLoadedRules = { ...r };
    if (r.defaultCommission != null) document.getElementById('ruleComm').value = r.defaultCommission;
    if (r.userServiceFee != null) document.getElementById('ruleFee').value = r.userServiceFee;
    if (r.latePenaltyPerDay != null) document.getElementById('rulePenalty').value = r.latePenaltyPerDay;
    if (r.gstRate != null) document.getElementById('ruleGst').value = r.gstRate;
    if (r.autoReleaseDeposit24h != null) document.getElementById('ruleAutoRel').checked = r.autoReleaseDeposit24h;
    if (r.instantPayoutThreshold != null) document.getElementById('ruleThresh').value = r.instantPayoutThreshold;
    if (summary.nextBatch) document.getElementById('nextBatchText').textContent = summary.nextBatch;
  } catch (err) {
    showToast(err.message, 'error');
  }
}

document.getElementById('financeMonthSelect').onchange = (e) => {
  currentMonth = e.target.value;
  currentPage = 1;
  loadSummary();
  loadTransactions();
};

document.getElementById('financeTabs').addEventListener('click', (e) => {
  const btn = e.target.closest('.pill-tab');
  if (!btn) return;
  document.querySelectorAll('#financeTabs .pill-tab').forEach((b) => b.classList.remove('active'));
  btn.classList.add('active');
  currentTab = btn.dataset.tab;
  currentPage = 1;
  loadTransactions();
});

document.getElementById('txStatusSelect').onchange = (e) => {
  currentStatus = e.target.value;
  currentPage = 1;
  loadTransactions();
};

document.getElementById('txSearchInput').oninput = debounce((e) => {
  currentSearch = e.target.value.trim();
  currentPage = 1;
  loadTransactions();
}, 250);

document.getElementById('updateRulesBtn').onclick = () => {
  const commRaw = document.getElementById('ruleComm').value.trim();
  const feeRaw = document.getElementById('ruleFee').value.trim();
  const penRaw = document.getElementById('rulePenalty').value.trim();
  const gstRaw = document.getElementById('ruleGst').value.trim();
  const threshRaw = document.getElementById('ruleThresh').value.trim();
  const autoRel = Boolean(document.getElementById('ruleAutoRel').checked);

  const parsed = {
    defaultCommission: Number(commRaw),
    userServiceFee: Number(feeRaw),
    latePenaltyPerDay: Number(penRaw),
    gstRate: Number(gstRaw),
    autoReleaseDeposit24h: autoRel,
    instantPayoutThreshold: Number(threshRaw),
  };

  if (commRaw === '' || !Number.isInteger(parsed.defaultCommission) || parsed.defaultCommission < 0 || parsed.defaultCommission > 50) {
    showToast('Default Platform Commission must be a whole number between 0% and 50%.', 'error');
    return;
  }
  if (feeRaw === '' || !Number.isInteger(parsed.userServiceFee) || parsed.userServiceFee < 0 || parsed.userServiceFee > 30) {
    showToast('User Service Fee must be a whole number between 0% and 30%.', 'error');
    return;
  }
  if (gstRaw === '' || !Number.isInteger(parsed.gstRate) || parsed.gstRate < 0 || parsed.gstRate > 30) {
    showToast('Tax rate must be a whole number between 0% and 30%.', 'error');
    return;
  }
  if (penRaw === '' || !Number.isInteger(parsed.latePenaltyPerDay) || parsed.latePenaltyPerDay < 0 || parsed.latePenaltyPerDay > 999999) {
    showToast('Late Return Penalty must be a whole number between ₹0 and ₹9,99,999.', 'error');
    return;
  }
  if (threshRaw === '' || !Number.isInteger(parsed.instantPayoutThreshold) || parsed.instantPayoutThreshold < 0 || parsed.instantPayoutThreshold > 999999) {
    showToast('Instant Money request Threshold must be a whole number between ₹0 and ₹9,99,999.', 'error');
    return;
  }

  const prev = lastLoadedRules || {};
  const diffRow = (label, oldVal, newVal) => `
    <div style="display:flex;justify-content:space-between;gap:12px;padding:4px 0;border-bottom:1px solid var(--border-subtle);font-size:12px;">
      <span style="color:var(--text-muted);">${escapeHtml(label)}</span>
      <span class="tabular-nums" style="font-weight:600;">${escapeHtml(String(oldVal))} → <strong>${escapeHtml(String(newVal))}</strong></span>
    </div>
  `;

  openModal({
    title: 'Confirm Global Financial Rules Update',
    bodyHtml: `
      <p style="margin-bottom:8px;font-size:12.5px;">These rules immediately apply to all new bookings, quotes, and money request schedules:</p>
      <div style="background:var(--bg-page);border:1px solid var(--border-subtle);border-radius:10px;padding:10px 12px;">
        ${diffRow('Platform Commission', `${prev.defaultCommission ?? '—'}%`, `${parsed.defaultCommission}%`)}
        ${diffRow('User Service Fee', `${prev.userServiceFee ?? '—'}%`, `${parsed.userServiceFee}%`)}
        ${diffRow('Late Return Penalty', `₹${prev.latePenaltyPerDay ?? '—'}/day`, `₹${parsed.latePenaltyPerDay}/day`)}
        ${diffRow('GST Rate', `${prev.gstRate ?? '—'}%`, `${parsed.gstRate}%`)}
        ${diffRow('Auto-Release Deposit (24h)', prev.autoReleaseDeposit24h ? 'ON' : 'OFF', parsed.autoReleaseDeposit24h ? 'ON' : 'OFF')}
        <div style="display:flex;justify-content:space-between;gap:12px;padding:4px 0 0;font-size:12px;">
          <span style="color:var(--text-muted);">Instant Money request Threshold</span>
          <span class="tabular-nums" style="font-weight:600;">₹${escapeHtml(String(prev.instantPayoutThreshold ?? '—'))} → <strong>₹${escapeHtml(String(parsed.instantPayoutThreshold))}</strong></span>
        </div>
      </div>
    `,
    confirmLabel: 'Apply Financial Rules',
    onConfirm: async () => {
      const btn = document.getElementById('updateRulesBtn');
      if (btn) btn.disabled = true;
      try {
        await apiFetch('/finance/rules', {
          method: 'PATCH',
          body: JSON.stringify(parsed),
        });
        clearApiCache();
        showToast('Global financial rules updated');
        await loadSummary();
        return true;
      } catch (err) {
        showToast(err.message, 'error');
        return false;
      } finally {
        if (btn) btn.disabled = false;
      }
    },
  });
};

async function openPayoutBatchModal() {
  try {
    const batch = await apiFetch('/finance/pending-batch', { skipCache: true });
    const items = batch.items || [];
    const rowsHtml = !items.length
      ? `<div class="empty-state" style="padding:18px 8px;">No pending or processing provider money requests right now.</div>`
      : items
          .map(
            (it) => `
          <div style="display:flex;justify-content:space-between;align-items:flex-start;gap:12px;padding:10px 12px;border:1px solid var(--border-subtle);border-radius:10px;margin-bottom:8px;">
            <div style="min-width:0;">
              <div style="font-weight:700;font-size:13px;">${escapeHtml(it.recipientName)} <span class="sub-line tabular-nums">• ${escapeHtml(it.refCode)}</span></div>
              <div class="sub-line">Order: ${escapeHtml(it.orderCode)} • Booking: ${escapeHtml(it.bookingStatus || 'unlinked')} • Payment: ${escapeHtml(it.paymentStatus || '—')}</div>
              ${it.approvedAt ? `<div class="sub-line">Approved by ${escapeHtml(it.approvedBy || 'Admin')} at ${escapeHtml(formatDateIST(it.approvedAt, true))}</div>` : ''}
              ${!it.eligible && it.blockReason ? `<div class="sub-line" style="color:var(--status-rejected-text);">Blocked: ${escapeHtml(it.blockReason)}</div>` : ''}
            </div>
            <div style="text-align:right;flex-shrink:0;">
              <div class="tabular-nums" style="font-weight:800;font-size:13.5px;">${formatINR(it.amount)}</div>
              <div style="margin-top:4px;">${statusBadge(it.status)}</div>
            </div>
          </div>`
          )
          .join('');

    openModal({
      title: `Payout Batch Details (${batch.eligibleCount || 0} Eligible • ${formatINR(batch.eligibleTotal || 0)})`,
      confirmLabel: batch.eligibleCount > 0 ? `Approve ${batch.eligibleCount} Eligible Payouts` : 'Close',
      bodyHtml: `
        <div style="padding:9px 12px;border-radius:10px;background:var(--status-pending-bg);color:var(--status-pending-text);font-size:11.5px;margin-bottom:12px;line-height:1.45;">
          <strong>Important:</strong> Approving transitions eligible provider money requests to <strong>Approved • Processing</strong> for bank transfer. Money requests are <strong>never</strong> marked completed solely from clicking Approve. Duplicate approvals are blocked automatically.
        </div>
        <div style="max-height:300px;overflow-y:auto;">${rowsHtml}</div>
      `,
      onConfirm: async () => {
        if (!batch.eligibleCount) return true;
        try {
          const res = await apiFetch('/finance/batch-payout', { method: 'POST' });
          clearApiCache();
          showToast(
            `Approved ${res.approved || 0} payout(s) (${formatINR(res.totalAmount || 0)}) for settlement. Skipped ${res.skipped || 0}.`
          );
          await loadSummary();
          await loadTransactions();
          return true;
        } catch (err) {
          showToast(err.message, 'error');
          return false;
        }
      },
    });
  } catch (err) {
    showToast(err.message || 'Could not load payout batch details', 'error');
  }
}

document.getElementById('batchPayoutBtn').onclick = () => openPayoutBatchModal();

document.getElementById('gstReportBtn').onclick = async () => {
  try {
    const csv = await apiFetch(`/finance/gst-report?month=${currentMonth}`);
    downloadCsvText(`rentiq_gst_report_${currentMonth}.csv`, csv);
    showToast('Monthly tax report downloaded');
  } catch (err) {
    showToast(err.message, 'error');
  }
};

loadSummary();
loadTransactions();
if (autoOpenBatch) {
  openPayoutBatchModal();
}
