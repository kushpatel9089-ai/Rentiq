import { apiFetch } from '../services/api.js';
import { openModal } from '../components/modal.js';
import { DEFAULT_PAGE_SIZE, paginateArray, renderPagination } from '../components/pagination.js';
import { showToast } from '../components/toast.js';
import { escapeHtml, formatDateIST, formatINR } from '../utils/format.js';

export function mountWithdrawalsPanel({ mountId }) {
  const host = document.getElementById(mountId);
  if (!host) return;

  let activeFilter = 'all';
  let wdPage = 1;
  let cachedWithdrawals = [];

  host.innerHTML = `
    <div class="card" style="margin-top:16px;">
      <div class="card-header" style="flex-wrap:wrap;gap:10px;">
        <div>
          <h2 class="card-title">Provider Money requests</h2>
          <div class="card-subtitle">Approve bank/UPI money requests or return failed ones to the wallet</div>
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
              <th style="text-align:right;">Control</th>
            </tr>
          </thead>
          <tbody id="withdrawalsQueueBody"></tbody>
        </table>
      </div>
      <div class="table-footer" id="withdrawalsFooter"></div>
    </div>
  `;

  function renderWithdrawals() {
    const tbody = document.getElementById('withdrawalsQueueBody');
    const footer = document.getElementById('withdrawalsFooter');
    if (!cachedWithdrawals.length) {
      tbody.innerHTML = '<tr><td colspan="6" style="color:var(--text-muted);">No money request requests in this status.</td></tr>';
      renderPagination(footer, { page: 1, totalPages: 1, total: 0, label: 'withdrawals', onPageChange: () => {} });
      return;
    }
    const paged = paginateArray(cachedWithdrawals, wdPage, DEFAULT_PAGE_SIZE);
    wdPage = paged.page;
    tbody.innerHTML = paged.items.map((w) => {
        const statusLower = String(w.status || '').toLowerCase();
        const isCompleted = statusLower === 'completed';
        const badge = isCompleted
          ? 'badge-success'
          : (statusLower === 'failed' ? 'badge-danger' : 'badge-warning');
        const actionHtml = isCompleted
          ? `<button type="button" class="btn btn-sm" disabled aria-disabled="true" title="Completed withdrawals are permanent and cannot be changed" style="cursor:not-allowed;opacity:0.68;background:var(--status-success-bg);color:var(--status-success-text);border:1px solid var(--status-success-bg);">Locked</button>`
          : `<button type="button" class="btn btn-dark btn-sm wd-proc-btn" data-id="${escapeHtml(w.id)}" data-tx="${escapeHtml(w.transactionId)}" data-status="${escapeHtml(statusLower)}" data-utr="${escapeHtml(w.utrNumber || w.utr || '')}">Process</button>`;
        return `
          <tr>
            <td><strong>${escapeHtml(w.transactionId || w.id)}</strong><div class="sub-line">${escapeHtml(formatDateIST(w.createdAt, true))}</div></td>
            <td>${escapeHtml(w.providerName || w.providerId)}</td>
            <td>${escapeHtml(w.destination)}</td>
            <td class="tabular-nums"><strong>${formatINR(w.amount)}</strong></td>
            <td><span class="badge ${badge}">${escapeHtml(w.status)}</span></td>
            <td style="text-align:right;">${actionHtml}</td>
          </tr>
        `;
      }).join('');

    tbody.querySelectorAll('.wd-proc-btn').forEach((btn) => {
      btn.onclick = () => openProcessModal(btn.dataset.id, btn.dataset.tx, btn.dataset.utr || '', btn.dataset.status || '');
    });
    renderPagination(footer, {
      page: paged.page,
      totalPages: paged.totalPages,
      total: paged.total,
      label: 'withdrawals',
      onPageChange: (next) => {
        wdPage = next;
        renderWithdrawals();
      },
    });
  }

  async function loadWithdrawals(force = false) {
    const tbody = document.getElementById('withdrawalsQueueBody');
    try {
      const res = await apiFetch(`/admin/withdrawals?status=${encodeURIComponent(activeFilter)}`, force ? { noCache: true } : undefined);
      cachedWithdrawals = res.items || [];
      renderWithdrawals();
    } catch (err) {
      tbody.innerHTML = `<tr><td colspan="6" style="color:#DC2626;">${escapeHtml(err.message)}</td></tr>`;
    }
  }

  function openProcessModal(id, txCode, existingUtr = '', currentStatus = '') {
    if (String(currentStatus || '').toLowerCase() === 'completed') {
      showToast('Completed money requests are permanent and cannot be changed.', 'warning');
      return;
    }
    const statusLower = String(currentStatus || '').toLowerCase();
    const selProcessing = statusLower === 'pending' || statusLower === 'processing' ? 'selected' : '';
    const selCompleted = statusLower === 'failed' ? 'selected' : '';
    openModal({
      title: `Process Withdrawal ${escapeHtml(txCode)}`,
      confirmLabel: 'Save Status',
      bodyHtml: `
        ${existingUtr ? `<div class="sub-line" style="margin-bottom:8px;"><strong>Stored UTR:</strong> <span class="tabular-nums">${escapeHtml(existingUtr)}</span></div>` : ''}
        <div class="form-group">
          <label class="form-label">New Status</label>
          <select class="form-control" id="wdStatusSel">
            <option value="processing" ${selProcessing}>Processing</option>
            <option value="completed" ${selCompleted}>Completed (Paid)</option>
            <option value="failed">Failed (Auto-refund wallet)</option>
          </select>
          <div class="sub-line" style="margin-top:6px;">Once marked Completed, status is permanently locked and cannot be changed.</div>
        </div>
        <div class="form-group" style="margin-top:8px;">
          <label class="form-label">Failure Reason (if marking Failed)</label>
          <input class="form-control" id="wdFailInp" placeholder="e.g. Beneficiary Bank branch code mismatch">
        </div>
      `,
      onConfirm: async (modal) => {
        const status = modal.querySelector('#wdStatusSel').value;
        const failureReason = modal.querySelector('#wdFailInp').value.trim();
        await apiFetch(`/admin/withdrawals/${encodeURIComponent(id)}`, {
          method: 'PATCH',
          body: JSON.stringify({ status, failureReason }),
        });
        showToast(`Withdrawal ${txCode} updated to ${status}.`, 'success');
        await loadWithdrawals(true);
        return true;
      },
    });
  }

  document.querySelectorAll('#wdFilterTabs .pill-tab').forEach((tab) => {
    tab.onclick = () => {
      document.querySelectorAll('#wdFilterTabs .pill-tab').forEach((t) => t.classList.remove('active'));
      tab.classList.add('active');
      activeFilter = tab.dataset.st;
      wdPage = 1;
      loadWithdrawals();
    };
  });

  loadWithdrawals();
}
