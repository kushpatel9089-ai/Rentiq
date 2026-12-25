import { apiFetch, requireAuth } from '../services/api.js';
import { renderSidebar } from '../components/sidebar.js';
import { renderHeader } from '../components/header.js';
import { DEFAULT_PAGE_SIZE, renderPagination } from '../components/pagination.js';
import { showToast } from '../components/toast.js';
import { debounce, downloadCsvText, escapeHtml, formatINR, getLastNMonths } from '../utils/format.js';

if (!requireAuth()) throw new Error('Unauthorized');

let currentTab = 'provider_payouts';
let currentStatus = 'all';
let currentSearch = '';
let currentMonth = 'all';
let currentPage = 1;

const monthOptions = getLastNMonths(12)
  .map((m) => `<option value="${m.value}">${m.label}</option>`)
  .join('');

renderSidebar('finance');
renderHeader({
  breadcrumb: 'Rentiq Admin Panel • Finance & Escrow',
  title: 'Finance, Escrow & Payout Control',
  searchPlaceholder: '',
  actionsHtml: `
    <select class="form-control" id="financeMonthSelect" style="width:136px;height:36px;font-size:12px;">
      <option value="all">All Months</option>
      ${monthOptions}
    </select>
    <button type="button" class="btn btn-outline" id="gstReportBtn">↓ Download GST Report</button>
    <button type="button" class="btn btn-dark" id="batchPayoutBtn">Process Batch Payouts →</button>
  `,
});

function statusBadge(s) {
  if (s === 'ready' || s === 'approved' || s === 'released') {
    const label = s === 'ready' ? 'Ready' : s === 'approved' ? 'Approved' : 'Released';
    return `<span class="badge badge-success">${label}</span>`;
  }
  if (s === 'under_review' || s === 'pending' || s === 'held') {
    const label = s === 'under_review' ? 'Under Review' : (s === 'held' ? 'Held' : 'Pending');
    return `<span class="badge badge-pending">${label}</span>`;
  }
  return `<span class="badge badge-danger">${escapeHtml(s)}</span>`;
}

function actionButtons(tx) {
  if (tx.status === 'released') {
    return `<span class="sub-line">Completed</span>`;
  }
  if (tx.type === 'user_refund' && tx.status === 'approved') {
    return `<button type="button" class="btn btn-dark btn-sm tx-act" data-id="${tx.id}" data-act="refund">Refund Now</button>`;
  }
  if (tx.status === 'under_review') {
    return `<button type="button" class="btn btn-outline btn-sm tx-act" data-id="${tx.id}" data-act="inspect">Inspect</button>`;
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

document.getElementById('updateRulesBtn').onclick = async (e) => {
  const btn = e.currentTarget;
  btn.disabled = true;
  try {
    await apiFetch('/finance/rules', {
      method: 'PATCH',
      body: JSON.stringify({
        defaultCommission: Number(document.getElementById('ruleComm').value),
        userServiceFee: Number(document.getElementById('ruleFee').value),
        latePenaltyPerDay: Number(document.getElementById('rulePenalty').value),
        gstRate: Number(document.getElementById('ruleGst').value),
        autoReleaseDeposit24h: document.getElementById('ruleAutoRel').checked,
        instantPayoutThreshold: Number(document.getElementById('ruleThresh').value),
      }),
    });
    showToast('Global financial rules updated');
    loadSummary();
  } catch (err) {
    showToast(err.message, 'error');
  } finally {
    btn.disabled = false;
  }
};

document.getElementById('batchPayoutBtn').onclick = async (e) => {
  const btn = e.currentTarget;
  btn.disabled = true;
  try {
    const res = await apiFetch('/finance/batch-payout', { method: 'POST' });
    showToast(`Released ${res.released} ready payouts`);
    loadSummary();
    loadTransactions();
  } catch (err) {
    showToast(err.message, 'error');
  } finally {
    btn.disabled = false;
  }
};

document.getElementById('gstReportBtn').onclick = async () => {
  try {
    const csv = await apiFetch(`/finance/gst-report?month=${currentMonth}`);
    downloadCsvText(`rentiq_gst_report_${currentMonth}.csv`, csv);
    showToast('GST report downloaded');
  } catch (err) {
    showToast(err.message, 'error');
  }
};

loadSummary();
loadTransactions();
