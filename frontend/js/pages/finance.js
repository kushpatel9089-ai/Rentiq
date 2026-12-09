import { apiFetch, requireAuth } from '../services/api.js';
import { renderSidebar } from '../components/sidebar.js';
import { renderHeader } from '../components/header.js';
import { showToast } from '../components/toast.js';
import { downloadCsvText, escapeHtml, formatINR } from '../utils/format.js';

if (!requireAuth()) throw new Error('Unauthorized');

let currentTab = 'provider_payouts';
let currentStatus = 'all';
let currentSearch = '';

renderSidebar('finance');
renderHeader({
  breadcrumb: 'RentLux Admin Panel • Finance & Escrow',
  title: 'Finance, Escrow & Payout Control',
  searchPlaceholder: '',
  actionsHtml: `
    <button type="button" class="btn btn-outline">Dec 2026 ▾</button>
    <button type="button" class="btn btn-outline" id="gstReportBtn">↓ Download GST Report</button>
    <button type="button" class="btn btn-dark" id="batchPayoutBtn">Process Batch Payouts →</button>
  `,
});

function statusBadge(s) {
  if (s === 'ready' || s === 'approved' || s === 'released') {
    const label = s === 'ready' ? 'Ready' : s === 'approved' ? 'Approved' : 'Released';
    return `<span class="badge badge-success">${label}</span>`;
  }
  if (s === 'under_review') return `<span class="badge badge-pending">Under Review</span>`;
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
    const data = await apiFetch(`/finance/transactions?tab=${currentTab}&status=${currentStatus}&search=${encodeURIComponent(currentSearch)}`);
    const tbody = document.getElementById('financeTableBody');
    if (!data.items.length) {
      tbody.innerHTML = `<tr><td colspan="6" style="text-align:center;color:var(--text-muted);padding:24px;">No transactions found.</td></tr>`;
      return;
    }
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
        await apiFetch(`/finance/transactions/${btn.dataset.id}/action`, {
          method: 'POST',
          body: JSON.stringify({ action: btn.dataset.act }),
        });
        showToast(`Transaction ${btn.dataset.id} updated`);
        loadTransactions();
      };
    });
  } catch (err) {
    showToast(err.message, 'error');
  }
}

async function loadRules() {
  try {
    const summary = await apiFetch('/finance/summary');
    const r = summary.rules || {};
    if (r.defaultCommission != null) document.getElementById('ruleComm').value = r.defaultCommission;
    if (r.userServiceFee != null) document.getElementById('ruleFee').value = r.userServiceFee;
    if (r.latePenaltyPerDay != null) document.getElementById('rulePenalty').value = r.latePenaltyPerDay;
    if (r.gstRate != null) document.getElementById('ruleGst').value = r.gstRate;
    if (r.autoReleaseDeposit24h != null) document.getElementById('ruleAutoRel').checked = r.autoReleaseDeposit24h;
    if (r.instantPayoutThreshold != null) document.getElementById('ruleThresh').value = r.instantPayoutThreshold;
  } catch (err) {
    showToast(err.message, 'error');
  }
}

document.getElementById('financeTabs').addEventListener('click', (e) => {
  const btn = e.target.closest('.pill-tab');
  if (!btn) return;
  document.querySelectorAll('#financeTabs .pill-tab').forEach((b) => b.classList.remove('active'));
  btn.classList.add('active');
  currentTab = btn.dataset.tab;
  loadTransactions();
});

document.getElementById('txStatusSelect').onchange = (e) => {
  currentStatus = e.target.value;
  loadTransactions();
};

document.getElementById('txSearchInput').oninput = (e) => {
  currentSearch = e.target.value.trim();
  loadTransactions();
};

document.getElementById('updateRulesBtn').onclick = async () => {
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
};

document.getElementById('batchPayoutBtn').onclick = async () => {
  const res = await apiFetch('/finance/batch-payout', { method: 'POST' });
  showToast(`Released ${res.released} ready payouts`);
  loadTransactions();
};

document.getElementById('gstReportBtn').onclick = async () => {
  const csv = await apiFetch('/finance/gst-report');
  downloadCsvText('rentlux_gst_report_dec_2026.csv', csv);
  showToast('GST report downloaded');
};

loadRules();
loadTransactions();
