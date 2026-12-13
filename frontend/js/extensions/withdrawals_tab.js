import { apiFetch } from '../services/api.js';
import { openModal } from '../components/modal.js';
import { showToast } from '../components/toast.js';
import { escapeHtml, formatDateIST, formatINR } from '../utils/format.js';

export function mountWithdrawalsPanel({ mountId }) {
  const host = document.getElementById(mountId);
  if (!host) return;

  let activeFilter = 'all';

  host.innerHTML = `
    <div class="card" style="margin-top:16px;">
      <div class="card-header" style="flex-wrap:wrap;gap:10px;">
        <div>
          <h2 class="card-title">Provider Withdrawal Requests</h2>
          <div class="card-subtitle">Process IMPS/UPI payouts or refund failed withdrawals to provider wallet</div>
        </div>
        <div class="pill-tabs" id="wdFilterTabs">
          <button type="button" class="pill-tab active" data-st="all">All</button>
          <button type="button" class="pill-tab" data-st="pending">Pending</button>
          <button type="button" class="pill-tab" data-st="processing">Processing</button>
          <button type="button" class="pill-tab" data-st="completed">Completed</button>
          <button type="button" class="pill-tab" data-st="failed">Failed</button>
        </div>
      </div>
      <div class="table-wrap">
        <table class="data-table">
          <thead>
            <tr>
              <th>Txn ID</th>
              <th>Provider</th>
              <th>Destination</th>
              <th>Amount</th>
              <th>Status</th>
              <th>UTR / Note</th>
              <th style="text-align:right;">Control</th>
            </tr>
          </thead>
          <tbody id="withdrawalsQueueBody"></tbody>
        </table>
      </div>
    </div>
  `;

  async function loadWithdrawals() {
    const tbody = document.getElementById('withdrawalsQueueBody');
    try {
      const res = await apiFetch(`/admin/withdrawals?status=${encodeURIComponent(activeFilter)}`, { noCache: true });
      const items = res.items || [];
      if (!items.length) {
        tbody.innerHTML = '<tr><td colspan="7" style="color:var(--text-muted);">No withdrawal requests in this status.</td></tr>';
        return;
      }
      tbody.innerHTML = items.map((w) => {
        const badge = w.status === 'completed'
          ? 'badge-success'
          : (w.status === 'failed' ? 'badge-danger' : 'badge-warning');
        return `
          <tr>
            <td><strong>${escapeHtml(w.transactionId || w.id)}</strong><div class="sub-line">${escapeHtml(formatDateIST(w.createdAt, true))}</div></td>
            <td>${escapeHtml(w.providerName || w.providerId)}</td>
            <td>${escapeHtml(w.destination)}</td>
            <td class="tabular-nums"><strong>${formatINR(w.amount)}</strong></td>
            <td><span class="badge ${badge}">${escapeHtml(w.status)}</span></td>
            <td class="sub-line">${escapeHtml(w.utrNumber || w.failureReason || '—')}</td>
            <td style="text-align:right;">
              <button type="button" class="btn btn-dark btn-sm wd-proc-btn" data-id="${escapeHtml(w.id)}" data-tx="${escapeHtml(w.transactionId)}">Process</button>
            </td>
          </tr>
        `;
      }).join('');

      tbody.querySelectorAll('.wd-proc-btn').forEach((btn) => {
        btn.onclick = () => openProcessModal(btn.dataset.id, btn.dataset.tx);
      });
    } catch (err) {
      tbody.innerHTML = `<tr><td colspan="7" style="color:#DC2626;">${escapeHtml(err.message)}</td></tr>`;
    }
  }

  function openProcessModal(id, txCode) {
    openModal({
      title: `Process Withdrawal ${escapeHtml(txCode)}`,
      confirmLabel: 'Save Status',
      bodyHtml: `
        <div class="form-group">
          <label class="form-label">New Status</label>
          <select class="form-control" id="wdStatusSel">
            <option value="processing">Processing</option>
            <option value="completed">Completed (Paid)</option>
            <option value="failed">Failed (Auto-refund wallet)</option>
          </select>
        </div>
        <div class="form-group" style="margin-top:8px;">
          <label class="form-label">UTR / Reference Number</label>
          <input class="form-control" id="wdUtrInp" placeholder="e.g. HDFC529100394">
        </div>
        <div class="form-group" style="margin-top:8px;">
          <label class="form-label">Failure Reason (if marking Failed)</label>
          <input class="form-control" id="wdFailInp" placeholder="e.g. Beneficiary IFSC mismatch">
        </div>
      `,
      onConfirm: async (modal) => {
        const status = modal.querySelector('#wdStatusSel').value;
        const utrNumber = modal.querySelector('#wdUtrInp').value.trim();
        const failureReason = modal.querySelector('#wdFailInp').value.trim();
        await apiFetch(`/admin/withdrawals/${encodeURIComponent(id)}`, {
          method: 'PATCH',
          body: JSON.stringify({ status, utrNumber, failureReason }),
        });
        showToast(`Withdrawal ${txCode} updated to ${status}.`, 'success');
        await loadWithdrawals();
        return true;
      },
    });
  }

  document.querySelectorAll('#wdFilterTabs .pill-tab').forEach((tab) => {
    tab.onclick = () => {
      document.querySelectorAll('#wdFilterTabs .pill-tab').forEach((t) => t.classList.remove('active'));
      tab.classList.add('active');
      activeFilter = tab.dataset.st;
      loadWithdrawals();
    };
  });

  loadWithdrawals();
}
