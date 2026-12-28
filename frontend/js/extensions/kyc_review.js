import { apiFetch } from '../services/api.js';
import { openDocViewer } from '../components/doc-viewer.js';
import { openModal } from '../components/modal.js';
import { DEFAULT_PAGE_SIZE, paginateArray, renderPagination } from '../components/pagination.js';
import { showToast } from '../components/toast.js';
import { escapeHtml, formatDateIST } from '../utils/format.js';

export function mountKycReviewQueue({ mountId, target }) {
  const host = document.getElementById(mountId);
  if (!host) return;

  const isProvider = target === 'provider';
  const title = isProvider
    ? 'Provider KYC & Document Review Queue'
    : 'Customer Aadhaar KYC Verification Queue';
  const endpoint = isProvider ? '/providers?tab=all&page=1&limit=50' : '/users?tab=all&page=1&limit=50';
  let kycPage = 1;
  let kycRows = [];

  host.innerHTML = `
    <div class="card" style="margin-top:16px;">
      <div class="card-header">
        <div>
          <h2 class="card-title">${title}</h2>
          <div class="card-subtitle">Inspect KYC documents and approve or reject directly through Render API</div>
        </div>
        <button type="button" class="btn btn-outline btn-sm" id="kycRefreshBtn">Refresh Queue</button>
      </div>
      <div class="table-wrap">
        <table class="data-table">
          <thead>
            <tr>
              <th>${isProvider ? 'Business / Owner' : 'User'}</th>
              <th>Email</th>
              ${isProvider ? '<th>GSTIN</th>' : ''}
              <th>KYC Status</th>
              <th>Updated</th>
              <th style="text-align:right;">Actions</th>
            </tr>
          </thead>
          <tbody id="kycQueueBody"><tr><td colspan="${isProvider ? 6 : 5}" style="color:var(--text-muted);">Loading queue...</td></tr></tbody>
        </table>
      </div>
      <div class="table-footer" id="kycQueueFooter"></div>
    </div>
  `;

  function renderQueue() {
    const tbody = document.getElementById('kycQueueBody');
    const footer = document.getElementById('kycQueueFooter');
    if (!kycRows.length) {
      tbody.innerHTML = `<tr><td colspan="${isProvider ? 6 : 5}" style="color:var(--text-muted);">No pending KYC submissions right now.</td></tr>`;
      renderPagination(footer, { page: 1, totalPages: 1, total: 0, label: 'KYC records', onPageChange: () => {} });
      return;
    }
    const paged = paginateArray(kycRows, kycPage, DEFAULT_PAGE_SIZE);
    kycPage = paged.page;
    tbody.innerHTML = paged.items.map((r) => {
        const st = String(r.kycStatus || (isProvider ? 'not_uploaded' : 'not_submitted'));
        const isApproved = st === 'verified' || st === 'gstin_verified' || st === 'approved';
        const badgeClass = isApproved
          ? 'badge-success'
          : (st === 'rejected'
            ? 'badge-danger'
            : ((st === 'not_uploaded' || st === 'not_submitted') ? 'badge-not-uploaded' : 'badge-warning'));
        const name = isProvider ? (r.businessName || r.ownerName || 'Provider') : (r.name || 'User');
        const idCol = isProvider
          ? escapeHtml(r.gstin || '—')
          : (r.aadhaarLast4 ? `•••• ${escapeHtml(r.aadhaarLast4)}` : 'Not uploaded');

        return `
          <tr>
            <td><strong>${escapeHtml(name)}</strong><div class="sub-line">${escapeHtml(r.id)}</div></td>
            <td>${escapeHtml(r.email || '—')}</td>
            ${isProvider ? `<td class="tabular-nums">${idCol}</td>` : ''}
            <td><span class="badge ${badgeClass}">${escapeHtml(st)}</span></td>
            <td>${escapeHtml(formatDateIST(r.kycSubmittedAt || r.updatedAt || r.createdAt))}</td>
            <td style="text-align:right;white-space:nowrap;">
              ${isApproved
                ? `<button type="button" class="btn btn-outline btn-sm kyc-inspect-btn" data-id="${escapeHtml(r.id)}" data-name="${escapeHtml(name)}" data-locked="1">View KYC</button>`
                : `<button type="button" class="btn btn-dark btn-sm kyc-inspect-btn" data-id="${escapeHtml(r.id)}" data-name="${escapeHtml(name)}" data-locked="0">Review KYC</button>`
              }
            </td>
          </tr>
        `;
      }).join('');

    tbody.querySelectorAll('.kyc-inspect-btn').forEach((btn) => {
      btn.onclick = () => openKycModal(btn.dataset.id, btn.dataset.name, btn.dataset.locked === '1');
    });
    renderPagination(footer, {
      page: paged.page,
      totalPages: paged.totalPages,
      total: paged.total,
      label: 'KYC records',
      onPageChange: (next) => {
        kycPage = next;
        renderQueue();
      },
    });
  }

  async function loadQueue(forceRefresh = false) {
    const tbody = document.getElementById('kycQueueBody');
    try {
      const res = await apiFetch(endpoint, forceRefresh ? { noCache: true } : undefined);
      const rows = (res.items || []).filter((item) => {
        const st = String(item.kycStatus || '').trim().toLowerCase();
        return st === 'pending' || st === 'kyc_pending' || st === 'pending_kyc' || st === 'under_review';
      });
      rows.sort((a, b) =>
        String(b.kycSubmittedAt || b.updatedAt || b.createdAt || '').localeCompare(
          String(a.kycSubmittedAt || a.updatedAt || a.createdAt || '')
        )
      );
      kycRows = rows;
      renderQueue();
    } catch (err) {
      tbody.innerHTML = `<tr><td colspan="${isProvider ? 6 : 5}" style="color:#DC2626;">${escapeHtml(err.message)}</td></tr>`;
    }
  }

  async function openKycModal(uid, name, isLocked = false) {
    let docs = {};
    try {
      docs = await apiFetch(
        `/admin/kyc/${encodeURIComponent(uid)}/docs?target=${isProvider ? 'provider' : 'user'}`,
        { noCache: true }
      );
    } catch (_) {}

    const provRow = isProvider ? (kycRows.find((x) => x.id === uid) || {}) : null;
    const provBank = isProvider
      ? (docs.bankAccount || provRow?.bankAccount || provRow?.bankDetails || {})
      : {};
    const gstinVal = isProvider ? String(docs.gstin ?? provRow?.gstin ?? '').trim() : '';
    const gstStatusRaw = isProvider
      ? String(docs.kycStatus || provRow?.kycStatus || 'not_uploaded').trim().toLowerCase()
      : '';
    const gstStatusLabel = (gstStatusRaw === 'verified' || gstStatusRaw === 'gstin_verified' || gstStatusRaw === 'approved')
      ? 'Verified'
      : (gstStatusRaw === 'rejected'
        ? 'Rejected'
        : ((gstStatusRaw === 'not_uploaded' || gstStatusRaw === 'not_submitted') ? 'Not Uploaded' : 'Pending Review'));
    const gstBadgeClass = (gstStatusRaw === 'verified' || gstStatusRaw === 'gstin_verified' || gstStatusRaw === 'approved')
      ? 'badge-success'
      : (gstStatusRaw === 'rejected'
        ? 'badge-danger'
        : ((gstStatusRaw === 'not_uploaded' || gstStatusRaw === 'not_submitted') ? 'badge-not-uploaded' : 'badge-warning'));

    const rawAccMasked = String(provBank.accountNumberMasked || '').trim()
      || (provBank.accountLast4 ? `XXXXXX${String(provBank.accountLast4).slice(-4)}` : '');
    const bankNameVal = String(provBank.bankName || '').trim();
    const holderVal = String(provBank.holderName || provBank.accountHolderName || '').trim();
    const ifscVal = String(provBank.ifscCode || provBank.ifsc || '').trim().toUpperCase();
    const upiVal = String(provBank.upiId || '').trim();

    const provMissing = isProvider
      ? (Array.isArray(docs.missingFields)
          ? docs.missingFields
          : [
              !gstinVal ? 'GSTIN Number' : '',
              !rawAccMasked ? 'Bank Account' : '',
              !bankNameVal ? 'Bank Name' : '',
              !holderVal ? 'Account Holder' : '',
              !ifscVal ? 'IFSC Code' : '',
              !upiVal ? 'UPI ID' : '',
            ].filter(Boolean))
      : [];

    const detailRow = (label, value, extraHtml = '') => {
      const missing = !value;
      return `
        <div style="display:flex;align-items:center;justify-content:space-between;gap:10px;padding:5px 0;flex-wrap:wrap;border-bottom:1px solid var(--border-subtle);">
          <span style="color:var(--text-muted);font-size:12px;">${escapeHtml(label)}</span>
          <span class="tabular-nums" style="display:inline-flex;align-items:center;gap:6px;font-size:12.5px;font-weight:${missing ? 500 : 600};color:${missing ? 'var(--text-muted)' : 'var(--text-primary)'};text-align:right;word-break:break-all;">
            ${missing ? 'Not provided' : escapeHtml(value)}${extraHtml}
          </span>
        </div>
      `;
    };

    const docsHtml = isProvider
      ? `
        <div style="background:var(--bg-page);border:1px solid var(--border-subtle);border-radius:12px;padding:12px 14px;margin-bottom:12px;">
          <div style="font-size:11px;font-weight:700;text-transform:uppercase;letter-spacing:0.04em;color:var(--text-secondary);margin-bottom:6px;">GSTIN Details</div>
          ${detailRow(
            'GSTIN Number',
            gstinVal,
            gstinVal ? `<button type="button" id="modalCopyGstinBtn" style="font-size:10.5px;font-weight:600;color:var(--brand-primary);background:none;border:0;padding:0;cursor:pointer;">Copy</button>` : ''
          )}
          <div style="display:flex;align-items:center;justify-content:space-between;gap:10px;padding:6px 0 2px;flex-wrap:wrap;">
            <span style="color:var(--text-muted);font-size:12px;">GST Verification Status</span>
            <span class="badge ${gstBadgeClass}">${escapeHtml(gstStatusLabel)}</span>
          </div>
        </div>
        <div style="background:var(--bg-page);border:1px solid var(--border-subtle);border-radius:12px;padding:12px 14px;margin-bottom:12px;">
          <div style="font-size:11px;font-weight:700;text-transform:uppercase;letter-spacing:0.04em;color:var(--text-secondary);margin-bottom:6px;">Bank Details</div>
          ${detailRow('Bank Account Number', rawAccMasked)}
          ${detailRow('Bank Name', bankNameVal)}
          ${detailRow('Account Holder Name', holderVal)}
          ${detailRow('IFSC Code', ifscVal)}
          <div style="display:flex;align-items:center;justify-content:space-between;gap:10px;padding:5px 0 0;flex-wrap:wrap;">
            <span style="color:var(--text-muted);font-size:12px;">UPI ID</span>
            <span class="tabular-nums" style="font-size:12.5px;font-weight:${upiVal ? 600 : 500};color:${upiVal ? 'var(--text-primary)' : 'var(--text-muted)'};text-align:right;word-break:break-all;">${upiVal ? escapeHtml(upiVal) : 'Not provided'}</span>
          </div>
        </div>
        ${provMissing.length
          ? `<div style="padding:8px 10px;border-radius:8px;background:var(--status-pending-bg);color:var(--status-pending-text);font-size:11.5px;margin-bottom:10px;"><strong>Incomplete provider details:</strong> Missing ${escapeHtml(provMissing.join(', '))}. Approve/Reject KYC is disabled until all details are provided.</div>`
          : ''}
      `
      : `
        <div style="font-size:12.5px;margin-bottom:10px;">
          <strong>Aadhaar Last 4 Digits:</strong> ${escapeHtml(docs.aadhaarLast4 || 'Not provided')}
        </div>
        <div style="display:grid;grid-template-columns:1fr 1fr;gap:10px;margin-bottom:12px;">
          <div>
            <div class="sub-line" style="margin-bottom:4px;">Aadhaar Front Image</div>
            ${docs.frontUrl ? `<img src="${escapeHtml(docs.frontUrl)}" data-title="${escapeHtml(name)} — Aadhaar Front" data-url="${escapeHtml(docs.frontUrl)}" class="kyc-zoom-img" alt="Aadhaar Front" style="width:100%;height:130px;object-fit:cover;border-radius:8px;border:1px solid var(--border-subtle);cursor:pointer;">` : '<div style="padding:20px;border:1px dashed var(--border-subtle);border-radius:8px;font-size:11px;color:var(--text-muted);">Required image missing</div>'}
          </div>
          <div>
            <div class="sub-line" style="margin-bottom:4px;">Selfie Photo</div>
            ${docs.selfieUrl ? `<img src="${escapeHtml(docs.selfieUrl)}" data-title="${escapeHtml(name)} — Selfie" data-url="${escapeHtml(docs.selfieUrl)}" class="kyc-zoom-img" alt="Selfie" style="width:100%;height:130px;object-fit:cover;border-radius:8px;border:1px solid var(--border-subtle);cursor:pointer;">` : '<div style="padding:20px;border:1px dashed var(--border-subtle);border-radius:8px;font-size:11px;color:var(--text-muted);">Required image missing</div>'}
          </div>
        </div>
      `;

    if (isLocked) {
      openModal({
        title: `KYC Verified — ${escapeHtml(name)}`,
        confirmLabel: 'Close',
        bodyHtml: `
          ${docsHtml}
          <div style="padding:9px 12px;border-radius:8px;background:var(--accent-mint-soft);color:var(--accent-mint-text);font-size:12px;font-weight:600;">
            ✓ Verified &amp; Locked — One-time KYC verification is complete and cannot be resubmitted.
          </div>
        `,
        onConfirm: async () => true,
      });
    } else {
      openModal({
        title: `KYC Decision — ${escapeHtml(name)}`,
        confirmLabel: 'Confirm Decision',
        bodyHtml: `
          ${docsHtml}
          <div class="form-group">
            <label class="form-label">Decision</label>
            <select class="form-control" id="kycDecisionSelect">
              <option value="approve">Approve &amp; Verify</option>
              <option value="reject">Reject Submission</option>
            </select>
          </div>
          <div class="form-group" style="margin-top:8px;">
            <label class="form-label">Reason / Notes (required if rejecting)</label>
            <input class="form-control" id="kycReasonInput" placeholder="e.g. Blurry Aadhaar photo or mismatch">
          </div>
        `,
        onConfirm: async (modal) => {
          if (isProvider && provMissing.length) {
            showToast(`Missing provider details: ${provMissing.join(', ')}`, 'error');
            return false;
          }
          const approved = modal.querySelector('#kycDecisionSelect').value === 'approve';
          const reason = modal.querySelector('#kycReasonInput').value.trim();
          if (!approved && !reason) {
            showToast('Please enter a rejection reason.', 'error');
            return false;
          }
          await apiFetch(`/admin/kyc/${encodeURIComponent(uid)}`, {
            method: 'PATCH',
            body: JSON.stringify({ target, approved, reason }),
          });
          showToast(approved ? 'KYC verified & locked.' : 'KYC rejected.', 'success');
          await loadQueue(true);
          window.dispatchEvent(new CustomEvent('rentiq:users-updated'));
          return true;
        },
      });
    }

    setTimeout(() => {
      const copyGstin = document.getElementById('modalCopyGstinBtn');
      if (copyGstin && gstinVal) {
        copyGstin.onclick = () => {
          navigator.clipboard?.writeText(gstinVal);
          showToast('GSTIN number copied', 'success');
        };
      }
      if (!isLocked && isProvider && provMissing.length) {
        const confirmBtn = document.getElementById('modalConfirmBtn');
        if (confirmBtn) {
          confirmBtn.disabled = true;
          confirmBtn.title = `Missing: ${provMissing.join(', ')}`;
        }
      }
      document.querySelectorAll('.kyc-zoom-img').forEach((im) => {
        im.onclick = () => openDocViewer({ title: im.dataset.title, url: im.dataset.url });
      });
    }, 20);
  }

  document.getElementById('kycRefreshBtn').onclick = () => loadQueue(true);
  const onExternalUpdate = () => loadQueue(false);
  window.addEventListener('rentiq:users-updated', onExternalUpdate);
  window.addEventListener('pagehide', () => window.removeEventListener('rentiq:users-updated', onExternalUpdate));
  loadQueue(false);
}
