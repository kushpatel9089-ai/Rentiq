import { apiFetch, clearApiCache, getFirebaseAuth, requireAuth } from '../services/api.js';
import { renderSidebar } from '../components/sidebar.js';
import { renderHeader } from '../components/header.js';
import { DEFAULT_PAGE_SIZE, renderPagination } from '../components/pagination.js';
import { renderKycBadge, renderStatusBadge } from '../components/badge.js';
import { openDocViewer } from '../components/doc-viewer.js';
import { openModal } from '../components/modal.js';
import { showToast } from '../components/toast.js';
import { escapeHtml } from '../utils/format.js';
import {
  bindDigitsOnly,
  buildCategoryOptionsHtml,
  buildCityOptionsHtml,
  fetchActiveCategories,
  fetchActiveCities,
  isValidPhone10,
  normalizePhone10,
} from '../utils/validation.js';

if (!requireAuth()) throw new Error('Unauthorized');

const _provParams = new URLSearchParams(window.location.search);
const _allowedProvTabs = new Set(['all', 'kyc_queue', 'top_rated', 'paused', 'frozen']);
let currentTab = _allowedProvTabs.has(_provParams.get('tab')) ? _provParams.get('tab') : 'all';
let currentSearch = '';
let currentPage = 1;
let providersList = [];
let categoriesCache = [];
let selectedId = _provParams.get('id');

renderSidebar('providers');
if (currentTab !== 'all') {
  document.querySelectorAll('#providerFilterTabs .pill-tab').forEach((b) => {
    b.classList.toggle('active', b.dataset.tab === currentTab);
  });
}
renderHeader({
  breadcrumb: 'Admin Panel / Providers Control',
  title: 'People / Providers',
  searchPlaceholder: 'Search business name, GSTIN, owner, email...',
  actionsHtml: `<button type="button" class="btn btn-dark" id="onboardBtn">+ Onboard Provider</button>`,
  onSearch: (q) => {
    currentSearch = q;
    currentPage = 1;
    loadProviders();
  },
});

async function updateProviderFirestore(providerId, updates) {
  const auth = await getFirebaseAuth();
  if (!auth) throw new Error('Firebase Auth not initialized');
  const { getFirestore, doc, updateDoc } = await import('https://www.gstatic.com/firebasejs/10.14.1/firebase-firestore.js');
  const db = getFirestore(auth.app);
  const cleanUpdates = Object.fromEntries(
    Object.entries(updates || {}).filter(([, v]) => v !== undefined)
  );
  await updateDoc(doc(db, 'providers', providerId), {
    ...cleanUpdates,
    updatedAt: new Date().toISOString(),
  });
  clearApiCache();
}

async function openEditProviderModal(p) {
  if (!categoriesCache.length) {
    try {
      const res = await apiFetch('/categories?limit=50');
      categoriesCache = res.items || [];
    } catch {
      categoriesCache = [];
    }
  }
  const [activeCats, activeCities] = await Promise.all([
    fetchActiveCategories(),
    fetchActiveCities(),
  ]);
  categoriesCache = activeCats;
  const catOpts = buildCategoryOptionsHtml(activeCats, p.category || '', { valueKey: 'name', placeholder: 'Select category...' });
  const normPhone = normalizePhone10(p.phone || '');

  const bank = p.bankAccount || p.bankDetails || {};
  const maskedBankDisplay = bank.accountNumberMasked || (bank.accountLast4 ? `••••${bank.accountLast4}` : 'Not set');
  const ifscDisplay = bank.ifscCode || bank.ifsc || '';
  openModal({
    title: `Edit Provider — ${p.businessName}`,
    bodyHtml: `
      <div style="display:grid;grid-template-columns:1fr 1fr;gap:10px;">
        <div class="form-group">
          <label class="form-label">Business Name *</label>
          <input class="form-control" id="epBiz" value="${escapeHtml(p.businessName || '')}" required>
        </div>
        <div class="form-group">
          <label class="form-label">Owner Name *</label>
          <input class="form-control" id="epOwner" value="${escapeHtml(p.ownerName || '')}" required>
        </div>
      </div>
      <div style="display:grid;grid-template-columns:1fr 1fr;gap:10px;">
        <div class="form-group">
          <label class="form-label">Email *</label>
          <input class="form-control" id="epEmail" type="email" value="${escapeHtml(p.email || '')}">
          <div class="sub-line" id="epEmailErr" style="color:var(--status-rejected-text);"></div>
        </div>
        <div class="form-group">
          <label class="form-label">Phone (10 digits) *</label>
          <input class="form-control" id="epPhone" value="${escapeHtml(normPhone)}" maxlength="10" inputmode="numeric" placeholder="9876543210">
          <div class="sub-line" id="epPhoneErr" style="color:var(--status-rejected-text);"></div>
        </div>
      </div>
      <div style="display:grid;grid-template-columns:1fr 1fr;gap:10px;">
        <div class="form-group">
          <label class="form-label">Category *</label>
          <select class="form-control" id="epCat">${catOpts}</select>
        </div>
        <div class="form-group">
          <label class="form-label">City</label>
          <select class="form-control" id="epCity">${buildCityOptionsHtml(activeCities, p.city || '')}</select>
        </div>
      </div>
      <div class="form-group">
        <label class="form-label">Address</label>
        <input class="form-control" id="epAddr" value="${escapeHtml(p.address || '')}">
      </div>
      <div style="display:grid;grid-template-columns:1fr 1fr;gap:10px;">
        <div class="form-group">
          <label class="form-label">Tax number (15 chars)</label>
          <input class="form-control" id="epGstin" value="${escapeHtml(p.gstin || '')}">
          <div class="sub-line" id="epGstinErr" style="color:var(--status-rejected-text);"></div>
        </div>
        <div class="form-group">
          <label class="form-label">Bank (Masked, read-only)</label>
          <input class="form-control" value="${escapeHtml(maskedBankDisplay)}${ifscDisplay ? ` • ${escapeHtml(ifscDisplay)}` : ''}" disabled>
        </div>
      </div>
    `,
    confirmLabel: 'Save Provider',
    onConfirm: async (modal) => {
      const email = modal.querySelector('#epEmail').value.trim();
      const phone = modal.querySelector('#epPhone').value.trim();
      const gstin = modal.querySelector('#epGstin').value.trim().toUpperCase();

      let ok = true;
      if (email && !/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(email)) {
        modal.querySelector('#epEmailErr').textContent = 'Invalid email format.';
        ok = false;
      }
      if (phone && !isValidPhone10(phone)) {
        modal.querySelector('#epPhoneErr').textContent = 'Phone number must be exactly 10 digits.';
        ok = false;
      }
      if (gstin && !/^[0-9]{2}[A-Z]{5}[0-9]{4}[A-Z]{1}[1-9A-Z]{1}Z[0-9A-Z]{1}$/.test(gstin)) {
        modal.querySelector('#epGstinErr').textContent = 'Invalid 15-char GSTIN format.';
        ok = false;
      }
      if (!ok) return false;

      // Never write raw bank account numbers or PAN to the publicly readable providers/{id} doc.
      const payload = {
        businessName: modal.querySelector('#epBiz').value.trim(),
        ownerName: modal.querySelector('#epOwner').value.trim(),
        ...(email ? { email } : {}),
        ...(phone ? { phone } : {}),
        category: modal.querySelector('#epCat').value,
        city: modal.querySelector('#epCity').value.trim(),
        address: modal.querySelector('#epAddr').value.trim(),
        gstin,
      };
      try {
        const updated = await apiFetch(`/providers/${p.id}/controls`, {
          method: 'PATCH',
          body: JSON.stringify(payload),
        });
        Object.assign(p, updated, payload);
        renderTable();
        renderControlPanel(p, { open: true });
        showToast('Provider profile updated');
      } catch (err) {
        showToast(err.message, 'error');
        return false;
      }
    },
  });
  setTimeout(() => bindDigitsOnly(document.getElementById('epPhone'), 10), 20);
}

function openProviderPopup() {
  document.getElementById('providerControlOverlay')?.classList.add('open');
}

function closeProviderPopup() {
  document.getElementById('providerControlOverlay')?.classList.remove('open');
}

(function bindProviderPopupClose() {
  const overlay = document.getElementById('providerControlOverlay');
  if (overlay) {
    overlay.addEventListener('click', (e) => {
      if (e.target === overlay) closeProviderPopup();
    });
  }
  document.addEventListener('keydown', (e) => {
    if (e.key === 'Escape') closeProviderPopup();
  });
})();

function renderControlPanel(p, { open = false } = {}) {
  const panel = document.getElementById('providerControlPanel');
  if (!panel) return;
  if (!p) {
    panel.innerHTML = `<div class="empty-state">Select a provider.</div>`;
    closeProviderPopup();
    return;
  }
  if (open) openProviderPopup();
  const initials = (p.businessName || 'PR').split(' ')[0].slice(0, 4).toUpperCase();
  const controls = { ...(p.controls || {}) };
  const isSuspendedOrBanned = p.status === 'suspended' || p.status === 'banned' || p.status === 'frozen';

  const bank = p.bankAccount || p.bankDetails || {};
  const gstinVal = String(p.gstin || '').trim();
  const bankAccMasked = bank.accountNumberMasked || (bank.accountLast4 ? `XXXXXX${bank.accountLast4}` : '');
  const bankName = String(bank.bankName || '').trim();
  const holderName = String(bank.holderName || bank.accountHolderName || '').trim();
  const ifscCode = String(bank.ifscCode || bank.ifsc || '').trim();
  const upiId = String(bank.upiId || '').trim();
  const hasAnyBank = Boolean(bankAccMasked || bankName || holderName || ifscCode || upiId);
  const missingKycFields = [
    !gstinVal ? 'GSTIN Number' : '',
    !bankAccMasked ? 'Bank Account' : '',
    !bankName ? 'Bank Name' : '',
    !holderName ? 'Account Holder' : '',
    !ifscCode ? 'IFSC Code' : '',
    !upiId ? 'UPI ID' : '',
  ].filter(Boolean);
  const kycStatusLower = String(p.kycStatus || '').trim().toLowerCase();
  const isKycApproved = ['verified', 'gstin_verified', 'approved'].includes(kycStatusLower);
  const isKycPending = ['pending', 'kyc_pending', 'pending_kyc', 'under_review'].includes(kycStatusLower);
  const isKycRejected = kycStatusLower === 'rejected';
  const kycRejectedReason = String(p.kycRejectedReason || '').trim();
  const canDecideKyc = isKycPending && missingKycFields.length === 0;
  const missingKycTooltip = isKycApproved
    ? 'KYC is already approved and permanently locked.'
    : (isKycRejected
      ? 'KYC was rejected. Waiting for provider corrections & resubmission.'
      : (!isKycPending
        ? 'Waiting for provider to add ID details.'
        : (canDecideKyc
          ? ''
          : `Complete all provider details first. Missing: ${missingKycFields.join(', ')}`)));

  const infoRow = (label, value, extra = '') => `
    <div style="display:flex;align-items:center;justify-content:space-between;gap:10px;padding:3px 0;">
      <span style="color:var(--text-muted);font-size:11.5px;flex-shrink:0;">${escapeHtml(label)}</span>
      <span style="display:inline-flex;align-items:center;gap:6px;min-width:0;text-align:right;font-weight:600;color:var(--text-primary);word-break:break-all;" class="tabular-nums">${escapeHtml(value)}${extra}</span>
    </div>
  `;

  panel.innerHTML = `
    <div style="display:flex;justify-content:space-between;align-items:center;gap:8px;margin-bottom:12px;">
      <div style="font-weight:700;font-size:16px;min-width:0;">Provider Details — ${escapeHtml(p.businessName)}</div>
      <div style="display:flex;align-items:center;gap:6px;flex-shrink:0;">
        <button type="button" class="btn btn-outline btn-sm" id="editProviderBtn">Edit</button>
        <button type="button" class="icon-btn" id="closeProviderPopupBtn" aria-label="Close popup" title="Close" style="width:34px;height:34px;font-size:18px;font-weight:700;">×</button>
      </div>
    </div>
    <div style="display:flex;align-items:center;gap:12px;">
      <div class="mono-avatar">${escapeHtml(initials)}</div>
      <div style="min-width:0;flex:1;">
        <div style="font-weight:700;">${escapeHtml(p.businessName)}</div>
        <div class="sub-line">${escapeHtml(p.ownerName)}</div>
        <div class="sub-line" style="display:flex;align-items:center;gap:6px;flex-wrap:wrap;">
          <span style="word-break:break-all;">${escapeHtml(p.email || 'No email')}</span>
          ${p.email ? `<button type="button" id="copyProvEmailBtn" style="font-size:10.5px;font-weight:600;color:var(--brand-primary);background:none;border:0;padding:0;cursor:pointer;">Copy</button>` : ''}
        </div>
      </div>
    </div>

    <div style="margin:8px 0;display:flex;gap:6px;flex-wrap:wrap;">
      ${renderKycBadge(p.kycStatus, p.status)}
      ${renderStatusBadge(p.status)}
    </div>

    ${p.statusReason ? `<div class="sub-line" style="margin-bottom:8px;color:var(--status-rejected-text);">Reason: ${escapeHtml(p.statusReason)}</div>` : ''}

    <div style="background:var(--bg-page);border:1px solid var(--border-subtle);border-radius:12px;padding:10px 12px;margin:8px 0 10px;font-size:12px;">
      <div style="font-size:11px;font-weight:700;text-transform:uppercase;letter-spacing:0.04em;color:var(--text-secondary);margin-bottom:6px;">Tax number &amp; Bank Details</div>
      ${infoRow(
        'Business tax number',
        gstinVal || 'Not added',
        gstinVal ? `<button type="button" id="copyProvGstinBtn" style="font-size:10.5px;font-weight:600;color:var(--brand-primary);background:none;border:0;padding:0;cursor:pointer;">Copy</button>` : ''
      )}
      <div style="border-top:1px solid var(--border-subtle);margin:7px 0;"></div>
      ${hasAnyBank
        ? `
          ${bankAccMasked ? infoRow('Bank Account', bankAccMasked) : ''}
          ${bankName ? infoRow('Bank Name', bankName) : ''}
          ${holderName ? infoRow('Account Holder', holderName) : ''}
          ${ifscCode ? infoRow('Branch Code', ifscCode) : ''}
          ${upiId ? infoRow('UPI ID', upiId) : ''}
        `
        : infoRow('Bank Details', 'Not added yet')}
      ${isKycApproved
        ? `<div style="margin-top:8px;padding:8px 10px;border-radius:8px;background:var(--accent-mint-soft);color:var(--accent-mint-text);font-size:11.5px;font-weight:700;line-height:1.35;">✓ ID approved &amp; Permanently Locked</div>`
        : (isKycRejected
          ? `<div style="margin-top:8px;padding:8px 10px;border-radius:8px;background:var(--status-rejected-bg);color:var(--status-rejected-text);font-size:11.5px;line-height:1.4;">
              <div style="font-weight:700;margin-bottom:2px;">ID rejected</div>
              <div><strong>Reason:</strong> ${escapeHtml(kycRejectedReason || 'No rejection reason recorded.')}</div>
              <div style="margin-top:3px;opacity:0.9;">Provider can correct the details and resubmit for review.</div>
            </div>`
          : (isKycPending && !canDecideKyc
            ? `<div style="margin-top:8px;padding:7px 9px;border-radius:8px;background:var(--status-pending-bg);color:var(--status-pending-text);font-size:11px;line-height:1.35;"><strong>Incomplete details:</strong> Missing ${escapeHtml(missingKycFields.join(', '))}. Approve/Reject KYC is enabled once all details are provided.</div>`
            : (!isKycPending
              ? `<div style="margin-top:8px;padding:7px 9px;border-radius:8px;background:var(--bg-card);border:1px solid var(--border-subtle);color:var(--text-secondary);font-size:11px;line-height:1.35;">Waiting for provider to add ID details.</div>`
              : '')))}
    </div>

    ${isKycPending
      ? `<div style="display:grid;grid-template-columns:1fr 1fr;gap:8px;margin-bottom:10px;">
          <button type="button" class="btn btn-dark btn-sm" id="approveProviderKycBtn" ${canDecideKyc ? '' : `disabled title="${escapeHtml(missingKycTooltip)}"`}>✓ Approve ID check</button>
          <button type="button" class="btn btn-outline btn-sm" id="rejectProviderKycBtn" ${canDecideKyc ? '' : `disabled title="${escapeHtml(missingKycTooltip)}"`}>✕ Reject ID check</button>
        </div>`
      : ''}

    <div style="display:flex;align-items:center;justify-content:space-between;margin-bottom:8px;">
      <span style="font-size:13.5px;font-weight:600;">Fee percentage</span>
      <div class="stepper">
        <button type="button" id="commMinus">−</button>
        <strong id="commVal" class="tabular-nums">${p.commissionRate ?? 12}%</strong>
        <button type="button" id="commPlus">+</button>
      </div>
    </div>

    <div class="perm-row"><span>Approve new products automatically</span><label class="toggle"><input type="checkbox" data-ctrl="autoApproveListings" ${controls.autoApproveListings !== false ? 'checked' : ''}><span class="toggle-slider"></span></label></div>

    <div style="display:flex;flex-direction:column;gap:8px;margin-top:12px;">
      <button type="button" class="btn btn-dark btn-block" id="approveSaveBtn">Save provider settings</button>
      ${isSuspendedOrBanned
        ? `<button type="button" class="btn btn-dark btn-block" id="unsuspendProviderBtn">✓ Unblock provider</button>`
        : `<button type="button" class="btn btn-danger-soft btn-block" id="suspendProviderBtn">Block provider</button>`
      }
      <button type="button" class="btn btn-danger-outline btn-block" id="deleteProviderBtn">Delete provider</button>
    </div>
  `;

  panel.querySelector('#editProviderBtn').onclick = () => openEditProviderModal(p);
  panel.querySelector('#closeProviderPopupBtn').onclick = () => closeProviderPopup();

  const copyBtn = panel.querySelector('#copyProvEmailBtn');
  if (copyBtn) {
    copyBtn.onclick = () => {
      navigator.clipboard?.writeText(p.email);
      showToast('Provider email copied');
    };
  }

  const copyGstinBtn = panel.querySelector('#copyProvGstinBtn');
  if (copyGstinBtn) {
    copyGstinBtn.onclick = () => {
      navigator.clipboard?.writeText(gstinVal);
      showToast('Business tax number copied');
    };
  }

  const approveKycBtn = panel.querySelector('#approveProviderKycBtn');
  if (approveKycBtn) {
    approveKycBtn.onclick = async (e) => {
      if (!canDecideKyc) {
        showToast(missingKycTooltip, 'error');
        return;
      }
      const btn = e.currentTarget;
      btn.disabled = true;
      try {
        const updated = await apiFetch(`/providers/${encodeURIComponent(p.id)}/kyc-approve`, { method: 'POST' });
        Object.assign(p, updated);
        clearApiCache();
        await loadProviders();
        showToast(`KYC approved & permanently locked for ${p.businessName}`);
      } catch (err) {
        showToast(err.message, 'error');
        btn.disabled = false;
      }
    };
  }

  const rejectKycBtn = panel.querySelector('#rejectProviderKycBtn');
  if (rejectKycBtn) {
    rejectKycBtn.onclick = () => {
      if (!canDecideKyc) {
        showToast(missingKycTooltip, 'error');
        return;
      }
      openModal({
        title: `Reject Provider KYC — ${p.businessName}`,
        bodyHtml: `
          <div class="form-group">
            <label class="form-label">Rejection Reason *</label>
            <input class="form-control" id="provKycRej" placeholder="e.g. Invalid Tax number certificate or bank proof mismatch" required>
          </div>
        `,
        confirmLabel: 'Reject KYC',
        confirmVariant: 'btn-danger-soft',
        onConfirm: async (modal) => {
          const reason = modal.querySelector('#provKycRej').value.trim();
          if (!reason) {
            showToast('Please enter a rejection reason', 'error');
            return false;
          }
          try {
            const updated = await apiFetch(`/providers/${encodeURIComponent(p.id)}/kyc-reject`, {
              method: 'POST',
              body: JSON.stringify({ reason }),
            });
            Object.assign(p, updated);
            clearApiCache();
            await loadProviders();
            showToast(`${p.businessName} KYC rejected`);
            return true;
          } catch (err) {
            showToast(err.message, 'error');
            return false;
          }
        },
      });
    };
  }

  panel.querySelector('#commMinus').onclick = () => {
    p.commissionRate = Math.max(0, (p.commissionRate ?? 12) - 1);
    panel.querySelector('#commVal').textContent = `${p.commissionRate}%`;
  };
  panel.querySelector('#commPlus').onclick = () => {
    p.commissionRate = Math.min(50, (p.commissionRate ?? 12) + 1);
    panel.querySelector('#commVal').textContent = `${p.commissionRate}%`;
  };

  panel.querySelectorAll('input[data-ctrl]').forEach((inp) => {
    controls[inp.dataset.ctrl] = inp.checked;
    inp.onchange = () => {
      controls[inp.dataset.ctrl] = inp.checked;
    };
  });

  panel.querySelector('#approveSaveBtn').onclick = async () => {
    try {
      const updated = await apiFetch(`/providers/${p.id}/controls`, {
        method: 'PATCH',
        body: JSON.stringify({
          commissionRate: p.commissionRate,
          controls,
        }),
      });
      Object.assign(p, updated);
      renderTable();
      showToast(`Saved controls for ${p.businessName}`);
    } catch (err) {
      showToast(err.message, 'error');
    }
  };

  const suspBtn = panel.querySelector('#suspendProviderBtn');
  if (suspBtn) {
    suspBtn.onclick = () => {
      openModal({
        title: `Block Provider — ${p.businessName}`,
        bodyHtml: `
          <div class="form-group">
            <label class="form-label">Action</label>
            <select class="form-control" id="psType">
              <option value="suspended">Block temporarily (hide items &amp; bookings)</option>
              <option value="banned">Block permanently</option>
            </select>
          </div>
          <div class="form-group">
            <label class="form-label">Reason</label>
            <input class="form-control" id="psReason" placeholder="Optional reason">
          </div>
        `,
        confirmLabel: 'Block Provider',
        confirmVariant: 'btn-danger-soft',
        onConfirm: async (modal) => {
          const status = modal.querySelector('#psType').value;
          const reason = modal.querySelector('#psReason').value.trim();
          const patch = {
            status,
            statusReason: reason,
            controls: { ...controls, storefrontLive: false, payoutsEnabled: false },
          };
          try {
            const updated = await apiFetch(`/providers/${p.id}/suspend`, {
              method: 'POST',
              body: JSON.stringify({ status, reason }),
            });
            Object.assign(p, updated);
          } catch (apiErr) {
            const msg = String(apiErr.message || '');
            if (!msg.includes('404') && !msg.includes('Not Found') && !msg.includes('405')) {
              showToast(apiErr.message, 'error');
              return false;
            }
            await updateProviderFirestore(p.id, patch);
            Object.assign(p, patch);
          }
          renderTable();
          renderControlPanel(p, { open: true });
          showToast(`${p.businessName} ${status}`);
        },
      });
    };
  }

  const unsuspBtn = panel.querySelector('#unsuspendProviderBtn');
  if (unsuspBtn) {
    unsuspBtn.onclick = () => {
      openModal({
        title: `Unsuspend / Unban — ${p.businessName}`,
        bodyHtml: `
          <p style="margin-bottom:10px;">Restore storefront and money requests for <strong>${escapeHtml(p.businessName)}</strong>?</p>
          <div class="form-group">
            <label class="form-label">Reason (optional)</label>
            <input class="form-control" id="puReason" placeholder="e.g. Compliance verified">
          </div>
        `,
        confirmLabel: 'Unsuspend / Unban',
        onConfirm: async (modal) => {
          const reason = modal.querySelector('#puReason').value.trim();
          const patch = {
            status: 'live',
            statusReason: reason,
            controls: { ...controls, storefrontLive: true, payoutsEnabled: true },
          };
          try {
            const updated = await apiFetch(`/providers/${p.id}/unsuspend`, {
              method: 'POST',
              body: JSON.stringify({ status: 'active', reason }),
            });
            Object.assign(p, updated);
          } catch (apiErr) {
            const msg = String(apiErr.message || '');
            if (!msg.includes('404') && !msg.includes('Not Found') && !msg.includes('405')) {
              showToast(apiErr.message, 'error');
              return false;
            }
            await updateProviderFirestore(p.id, patch);
            Object.assign(p, patch);
          }
          renderTable();
          renderControlPanel(p, { open: true });
          showToast(`${p.businessName} reinstated`);
        },
      });
    };
  }

  panel.querySelector('#deleteProviderBtn').onclick = () => {
    openModal({
      title: 'Delete Provider',
      bodyHtml: `<p>Permanently delete <strong>${escapeHtml(p.businessName)}</strong> (${escapeHtml(p.ownerName)})? This action cannot be undone.</p>`,
      confirmLabel: 'Delete Provider',
      confirmVariant: 'btn-danger-soft',
      onConfirm: async () => {
        try {
          try {
            await apiFetch(`/providers/${p.id}`, { method: 'DELETE' });
          } catch (apiErr) {
            const msg = String(apiErr.message || '');
            if (!msg.includes('405') && !msg.includes('Method Not Allowed') && !msg.includes('404') && !msg.includes('Not Found')) {
              throw apiErr;
            }
            const auth = await getFirebaseAuth();
            if (!auth) throw apiErr;
            const { getFirestore, doc, deleteDoc } = await import('https://www.gstatic.com/firebasejs/10.14.1/firebase-firestore.js');
            const db = getFirestore(auth.app);
            await deleteDoc(doc(db, 'providers', p.id));
          }
          providersList = providersList.filter((x) => x.id !== p.id);
          selectedId = providersList[0]?.id || null;
          renderTable();
          renderControlPanel(providersList.find((x) => x.id === selectedId), { open: false });
          closeProviderPopup();
          showToast(`${p.businessName} deleted`);
        } catch (err) {
          showToast(err.message, 'error');
          return false;
        }
      },
    });
  };
}

function renderTable() {
  const tbody = document.getElementById('providersTableBody');
  if (!providersList.length) {
    tbody.innerHTML = `<tr><td colspan="7" class="empty-state">No providers found.</td></tr>`;
    return;
  }
  tbody.innerHTML = providersList
    .map((p) => `
      <tr class="${p.id === selectedId ? 'selected-lavender' : ''}" data-id="${p.id}">
        <td>
          <strong>${escapeHtml(p.businessName)}</strong>
          <div class="sub-line">${escapeHtml(p.ownerName)}${p.email ? ` • ${escapeHtml(p.email)}` : ''}</div>
        </td>
        <td>${escapeHtml(p.category)}</td>
        <td>${renderKycBadge(p.kycStatus, p.status)}</td>
        <td>${p.listingsCount ?? 0} items</td>
        <td class="tabular-nums">${p.commissionRate ?? 12}%</td>
        <td>${p.rating ? `${p.rating} <span style="color:var(--status-star);">★</span>` : 'New'}</td>
        <td>${renderStatusBadge(p.status)}</td>
      </tr>
    `)
    .join('');

  tbody.querySelectorAll('tr[data-id]').forEach((tr) => {
    tr.onclick = () => {
      selectedId = tr.dataset.id;
      renderTable();
      renderControlPanel(providersList.find((x) => x.id === selectedId), { open: true });
    };
  });
}

async function loadProviders() {
  try {
    const data = await apiFetch(
      `/providers?tab=${currentTab}&search=${encodeURIComponent(currentSearch)}&page=${currentPage}&limit=${DEFAULT_PAGE_SIZE}`
    );
    providersList = data.items;
    const k = data.kpis || {};
    const kpiVals = document.querySelectorAll('.kpi-grid .kpi-value');
    if (kpiVals.length >= 4) {
      kpiVals[0].textContent = Number(k.verifiedProviders ?? 0).toLocaleString('en-IN');
      kpiVals[1].textContent = Number(k.pendingApproval ?? 0).toLocaleString('en-IN');
      kpiVals[2].textContent = k.avgCommissionLabel ? k.avgCommissionLabel.replace(' avg rate', '') : '12%';
      kpiVals[3].textContent = Number(k.frozenPayouts ?? 0).toLocaleString('en-IN');
    }
    const kycTab = document.querySelector('#providerFilterTabs [data-tab="kyc_queue"]');
    if (kycTab && k.pendingApproval != null) {
      kycTab.textContent = `KYC Queue (${k.pendingApproval})`;
    }

    if (!selectedId || !providersList.some((p) => p.id === selectedId)) {
      selectedId = providersList[0]?.id || null;
    }
    renderTable();
    renderControlPanel(providersList.find((p) => p.id === selectedId), { open: false });

    renderPagination(document.querySelector('.table-footer'), {
      page: data.page || 1,
      totalPages: data.totalPages || 1,
      total: data.total || 0,
      label: 'providers',
      onPageChange: (next) => {
        currentPage = next;
        loadProviders();
      },
    });
  } catch (err) {
    showToast(err.message, 'error');
  }
}

document.getElementById('providerFilterTabs').addEventListener('click', (e) => {
  const btn = e.target.closest('.pill-tab');
  if (!btn) return;
  document.querySelectorAll('#providerFilterTabs .pill-tab').forEach((b) => b.classList.remove('active'));
  btn.classList.add('active');
  currentTab = btn.dataset.tab;
  currentPage = 1;
  loadProviders();
});

document.getElementById('onboardBtn').addEventListener('click', async () => {
  const [activeCats, activeCities] = await Promise.all([
    fetchActiveCategories(),
    fetchActiveCities(),
  ]);
  categoriesCache = activeCats;
  const catOpts = buildCategoryOptionsHtml(activeCats, '', { valueKey: 'name', placeholder: 'Select category...' });
  openModal({
    title: 'Onboard New Provider',
    bodyHtml: `
      <div class="form-group"><label class="form-label">Business Name *</label><input class="form-control" id="pBiz" required></div>
      <div class="form-group"><label class="form-label">Owner Name *</label><input class="form-control" id="pOwner" required></div>
      <div class="form-group"><label class="form-label">Email</label><input class="form-control" id="pEmail" type="email"></div>
      <div class="form-group"><label class="form-label">Phone (10 digits)</label><input class="form-control" id="pPhone" maxlength="10" inputmode="numeric" placeholder="9876543210"></div>
      <div class="form-group"><label class="form-label">Category *</label><select class="form-control" id="pCat" required>${catOpts}</select></div>
      <div class="form-group"><label class="form-label">City *</label><select class="form-control" id="pCity" required>${buildCityOptionsHtml(activeCities, '')}</select></div>
      <div class="form-group"><label class="form-label">Tax number *</label><input class="form-control" id="pGstin" placeholder="24AABCA9012K1Z5" required></div>
    `,
    confirmLabel: 'Onboard Provider',
    onConfirm: async (modal) => {
      try {
        const onboardEmail = modal.querySelector('#pEmail').value.trim();
        const phone = modal.querySelector('#pPhone').value.trim();
        const category = modal.querySelector('#pCat').value;
        const city = modal.querySelector('#pCity').value;
        if (phone && !isValidPhone10(phone)) {
          showToast('Phone number must be exactly 10 digits (numbers only).', 'error');
          return false;
        }
        if (!category) {
          showToast('Please select an active category.', 'error');
          return false;
        }
        if (!city) {
          showToast('Please select an active city.', 'error');
          return false;
        }
        await apiFetch('/providers', {
          method: 'POST',
          body: JSON.stringify({
            businessName: modal.querySelector('#pBiz').value.trim(),
            ownerName: modal.querySelector('#pOwner').value.trim(),
            ...(onboardEmail ? { email: onboardEmail } : {}),
            ...(phone ? { phone } : {}),
            category,
            city,
            gstin: modal.querySelector('#pGstin').value.trim(),
          }),
        });
        showToast('Provider added to ID check list');
        loadProviders();
      } catch (err) {
        showToast(err.message || 'Failed to onboard provider', 'error');
        return false;
      }
    },
  });
  setTimeout(() => bindDigitsOnly(document.getElementById('pPhone'), 10), 20);
});

loadProviders();
