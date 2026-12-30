import { apiFetch, requireAuth } from '../services/api.js';
import { renderSidebar } from '../components/sidebar.js';
import { renderHeader } from '../components/header.js';
import { DEFAULT_PAGE_SIZE, renderPagination } from '../components/pagination.js';
import { showToast } from '../components/toast.js';
import { escapeHtml, formatINR } from '../utils/format.js';

if (!requireAuth()) throw new Error('Unauthorized');

const _dispParams = new URLSearchParams(window.location.search);
const _allowedDispStatuses = new Set(['all', 'unresolved', 'open', 'investigating', 'resolved']);
let currentStatus = _allowedDispStatuses.has(_dispParams.get('status')) ? _dispParams.get('status') : 'all';
let currentSearch = '';
let currentPage = 1;
let disputes = [];
let selectedId = _dispParams.get('id');

renderSidebar('disputes');
if (currentStatus !== 'all') {
  document.querySelectorAll('#disputeTabs .pill-tab').forEach((b) => {
    b.classList.toggle('active', b.dataset.status === currentStatus);
  });
}
renderHeader({
  breadcrumb: 'Support / Order problems',
  title: 'Order problems Resolution',
  searchPlaceholder: 'Search claim ID, order #RLX, user, provider...',
  onSearch: (q) => {
    currentSearch = q;
    currentPage = 1;
    loadDisputes();
  },
});

function statusBadge(s) {
  if (s === 'resolved') return `<span class="badge badge-success">Resolved</span>`;
  if (s === 'investigating') return `<span class="badge badge-pending">Looking into it</span>`;
  return `<span class="badge badge-danger">Open</span>`;
}

function renderPanel(d) {
  const panel = document.getElementById('disputePanel');
  if (!d) {
    panel.innerHTML = `<div style="color:var(--text-muted);">Select a claim to inspect.</div>`;
    return;
  }
  panel.innerHTML = `
    <div style="display:flex;justify-content:space-between;align-items:center;margin-bottom:10px;">
      <strong>Claim ${escapeHtml(d.id)}</strong>
      ${statusBadge(d.status)}
    </div>
    <div style="font-weight:700;font-size:14px;">${escapeHtml(d.productTitle)} (${escapeHtml(d.orderCode)})</div>
    <div class="sub-line" style="margin:4px 0 12px;">${escapeHtml(d.userName)} vs ${escapeHtml(d.providerName)}</div>

    <div style="background:var(--bg-page);border-radius:10px;padding:10px;margin-bottom:12px;font-size:12px;display:flex;flex-direction:column;gap:4px;">
      <div><strong>Reason:</strong> ${escapeHtml(d.reason || '—')}</div>
      <div>Claimed: <strong class="tabular-nums">${formatINR(d.claimAmount)}</strong> • Deposit held: <strong class="tabular-nums">${formatINR(d.escrowHeld)}</strong></div>
      ${d.relatedTransaction
        ? `<div><strong>Related Tx:</strong> <span class="tabular-nums">${escapeHtml(d.relatedTransaction.refCode)}</span> • ${formatINR(d.relatedTransaction.netAmount)} • <span class="badge badge-neutral">${escapeHtml(String(d.relatedTransaction.status || '').replaceAll('_', ' '))}</span></div>`
        : `<div class="sub-line">No linked transaction record found for this order.</div>`}
      ${d.resolvedBy ? `<div class="sub-line">Last updated by ${escapeHtml(d.resolvedBy)}</div>` : ''}
    </div>

    <div class="form-group">
      <label class="form-label">Deposit Deduction / Refund (₹)</label>
      <input class="form-control tabular-nums" id="claimRefundInput" type="number" value="${d.claimAmount || 0}" min="0">
    </div>
    <div class="form-group">
      <label class="form-label">Resolution Notes</label>
      <textarea class="form-control" id="claimResolutionInput" rows="3" placeholder="Enter arbitration summary...">${escapeHtml(d.resolution || '')}</textarea>
    </div>

    <div style="display:flex;flex-direction:column;gap:8px;">
      <button type="button" class="btn btn-dark btn-block" id="resolveClaimBtn">Solve order problem</button>
      <button type="button" class="btn btn-outline btn-block" id="investigateClaimBtn">Mark Looking into it</button>
    </div>
  `;

  async function save(status, triggerBtn) {
    const resBtn = panel.querySelector('#resolveClaimBtn');
    const invBtn = panel.querySelector('#investigateClaimBtn');
    if (resBtn) resBtn.disabled = true;
    if (invBtn) invBtn.disabled = true;
    try {
      const resolution = panel.querySelector('#claimResolutionInput').value.trim() || 'Reviewed by Support Lead.';
      const refundAmount = Number(panel.querySelector('#claimRefundInput').value || 0);
      const updated = await apiFetch(`/disputes/${encodeURIComponent(d.id)}/resolve`, {
        method: 'PATCH',
        body: JSON.stringify({ status, resolution, refundAmount }),
      });
      Object.assign(d, updated);
      await loadDisputes();
      showToast(`Claim ${d.id} updated to ${status}`);
    } catch (err) {
      showToast(err.message || 'Failed to update dispute', 'error');
    } finally {
      if (resBtn) resBtn.disabled = false;
      if (invBtn) invBtn.disabled = false;
      if (triggerBtn) triggerBtn.blur();
    }
  }

  panel.querySelector('#resolveClaimBtn').onclick = (e) => save('resolved', e.currentTarget);
  panel.querySelector('#investigateClaimBtn').onclick = (e) => save('investigating', e.currentTarget);
}

function renderTable() {
  const tbody = document.getElementById('disputesTableBody');
  if (!disputes.length) {
    tbody.innerHTML = `<tr><td colspan="6" style="text-align:center;color:var(--text-muted);padding:24px;">No order problems found.</td></tr>`;
    return;
  }
  tbody.innerHTML = disputes
    .map((d) => `
      <tr class="${d.id === selectedId ? 'selected-lavender' : ''}" data-id="${d.id}">
        <td><strong>${escapeHtml(d.id)}</strong></td>
        <td>
          <strong>${escapeHtml(d.orderCode)}</strong>
          <div class="sub-line">${escapeHtml(d.productTitle)}</div>
        </td>
        <td>
          <div>${escapeHtml(d.userName)}</div>
          <div class="sub-line">vs ${escapeHtml(d.providerName)}</div>
        </td>
        <td class="tabular-nums"><strong>${formatINR(d.claimAmount)}</strong></td>
        <td><span class="badge ${d.priority === 'high' ? 'badge-warning' : 'badge-neutral'}">${escapeHtml(d.priority)}</span></td>
        <td>${statusBadge(d.status)}</td>
      </tr>
    `)
    .join('');

  tbody.querySelectorAll('tr[data-id]').forEach((tr) => {
    tr.onclick = () => {
      selectedId = tr.dataset.id;
      renderTable();
      renderPanel(disputes.find((x) => x.id === selectedId));
    };
  });
}

async function loadDisputes() {
  try {
    const data = await apiFetch(
      `/disputes?status=${currentStatus}&search=${encodeURIComponent(currentSearch)}&page=${currentPage}&limit=${DEFAULT_PAGE_SIZE}`
    );
    disputes = data.items || [];
    const totalPages = Math.max(1, Number(data.totalPages || 1));
    if (currentPage > totalPages) {
      currentPage = totalPages;
      return loadDisputes();
    }
    const k = data.kpis || {};
    document.getElementById('kpiOpen').textContent = String(k.openCount ?? 0);
    document.getElementById('kpiInvestigating').textContent = String(k.investigatingCount ?? 0);
    document.getElementById('kpiEscrowProt').textContent = formatINR(k.escrowProtected ?? 0);
    document.getElementById('kpiResolved').textContent = String(k.resolvedCount ?? 0);
    if (!selectedId || !disputes.some((d) => d.id === selectedId)) {
      selectedId = disputes[0]?.id || null;
    }
    renderTable();
    renderPanel(disputes.find((d) => d.id === selectedId));
    renderPagination(document.getElementById('disputesFooter'), {
      page: data.page || 1,
      totalPages,
      total: data.total || 0,
      label: 'disputes',
      onPageChange: (next) => {
        currentPage = next;
        loadDisputes();
      },
    });
  } catch (err) {
    showToast(err.message, 'error');
  }
}

document.getElementById('disputeTabs').addEventListener('click', (e) => {
  const btn = e.target.closest('.pill-tab');
  if (!btn) return;
  document.querySelectorAll('#disputeTabs .pill-tab').forEach((b) => b.classList.remove('active'));
  btn.classList.add('active');
  currentStatus = btn.dataset.status;
  currentPage = 1;
  loadDisputes();
});

loadDisputes();
