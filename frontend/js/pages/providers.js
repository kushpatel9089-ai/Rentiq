import { apiFetch, clearApiCache, getFirebaseAuth, requireAuth } from '../services/api.js';
import { renderSidebar } from '../components/sidebar.js';
import { renderHeader } from '../components/header.js';
import { renderPagination } from '../components/pagination.js';
import { renderKycBadge, renderStatusBadge } from '../components/badge.js';
import { openDocViewer } from '../components/doc-viewer.js';
import { openModal } from '../components/modal.js';
import { showToast } from '../components/toast.js';
import { escapeHtml } from '../utils/format.js';

if (!requireAuth()) throw new Error('Unauthorized');

let currentTab = 'kyc_queue';
let currentSearch = '';
let currentPage = 1;
let providersList = [];
let categoriesCache = [];
let selectedId = new URLSearchParams(window.location.search).get('id');

renderSidebar('providers');
renderHeader({
  breadcrumb: 'Admin Panel / Providers Control',
  title: 'Provider Management & KYC Control',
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
      const res = await apiFetch('/categories?limit=100');
      categoriesCache = res.items || [];
    } catch {
      categoriesCache = [];
    }
  }
  const hasCurrentCat = categoriesCache.some((c) => c.name === p.category);
  const catOpts = [
    ...categoriesCache.map((c) => `<option value="${escapeHtml(c.name)}" ${p.category === c.name ? 'selected' : ''}>${escapeHtml(c.name)}</option>`),
    `<option value="Other" ${(!hasCurrentCat && p.category === 'Other') || (!p.category && !categoriesCache.length) ? 'selected' : ''}>Other</option>`,
  ].join('');

  const bank = p.bankDetails || {};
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
          <input class="form-control" id="epPhone" value="${escapeHtml(p.phone || '')}">
          <div class="sub-line" id="epPhoneErr" style="color:var(--status-rejected-text);"></div>
        </div>
      </div>
      <div style="display:grid;grid-template-columns:1fr 1fr;gap:10px;">
        <div class="form-group">
          <label class="form-label">Category</label>
          <select class="form-control" id="epCat">${catOpts || `<option>${escapeHtml(p.category || 'Electronics')}</option>`}</select>
        </div>
        <div class="form-group">
          <label class="form-label">City</label>
          <input class="form-control" id="epCity" value="${escapeHtml(p.city || '')}">
        </div>
      </div>
      <div class="form-group">
        <label class="form-label">Address</label>
        <input class="form-control" id="epAddr" value="${escapeHtml(p.address || '')}">
      </div>
      <div style="display:grid;grid-template-columns:1fr 1fr;gap:10px;">
        <div class="form-group">
          <label class="form-label">GSTIN (15 chars)</label>
          <input class="form-control" id="epGstin" value="${escapeHtml(p.gstin || '')}">
          <div class="sub-line" id="epGstinErr" style="color:var(--status-rejected-text);"></div>
        </div>
        <div class="form-group">
          <label class="form-label">PAN (10 chars)</label>
          <input class="form-control" id="epPan" value="${escapeHtml(p.pan || '')}" placeholder="ABCDE1234F">
          <div class="sub-line" id="epPanErr" style="color:var(--status-rejected-text);"></div>
        </div>
      </div>
      <div style="display:grid;grid-template-columns:1fr 1fr;gap:10px;">
        <div class="form-group">
          <label class="form-label">Bank Account No</label>
          <input class="form-control" id="epBankAcc" value="${escapeHtml(bank.accountNumber || '')}">
        </div>
        <div class="form-group">
          <label class="form-label">IFSC Code</label>
          <input class="form-control" id="epIfsc" value="${escapeHtml(bank.ifsc || '')}" placeholder="HDFC0001234">
          <div class="sub-line" id="epIfscErr" style="color:var(--status-rejected-text);"></div>
        </div>
      </div>
    `,
    confirmLabel: 'Save Provider',
    onConfirm: async (modal) => {
      const email = modal.querySelector('#epEmail').value.trim();
      const phone = modal.querySelector('#epPhone').value.trim();
      const gstin = modal.querySelector('#epGstin').value.trim().toUpperCase();
      const pan = modal.querySelector('#epPan').value.trim().toUpperCase();
      const ifsc = modal.querySelector('#epIfsc').value.trim().toUpperCase();

      let ok = true;
      if (email && !/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(email)) {
        modal.querySelector('#epEmailErr').textContent = 'Invalid email format.';
        ok = false;
      }
      if (phone && phone.replace(/\D/g, '').length < 10) {
        modal.querySelector('#epPhoneErr').textContent = 'Enter at least 10 digits.';
        ok = false;
      }
      if (gstin && !/^[0-9]{2}[A-Z]{5}[0-9]{4}[A-Z]{1}[1-9A-Z]{1}Z[0-9A-Z]{1}$/.test(gstin)) {
        modal.querySelector('#epGstinErr').textContent = 'Invalid 15-char GSTIN format.';
        ok = false;
      }
      if (pan && !/^[A-Z]{5}[0-9]{4}[A-Z]{1}$/.test(pan)) {
        modal.querySelector('#epPanErr').textContent = 'Invalid PAN (e.g. ABCDE1234F).';
        ok = false;
      }
      if (ifsc && !/^[A-Z]{4}0[A-Z0-9]{6}$/.test(ifsc)) {
        modal.querySelector('#epIfscErr').textContent = 'Invalid IFSC (e.g. HDFC0001234).';
        ok = false;
      }
      if (!ok) return false;

      const payload = {
        businessName: modal.querySelector('#epBiz').value.trim(),
        ownerName: modal.querySelector('#epOwner').value.trim(),
        ...(email ? { email } : {}),
        ...(phone ? { phone } : {}),
        category: modal.querySelector('#epCat').value,
        city: modal.querySelector('#epCity').value.trim(),
        address: modal.querySelector('#epAddr').value.trim(),
        gstin,
        ...(pan ? { pan } : {}),
        bankDetails: {
          accountNumber: modal.querySelector('#epBankAcc').value.trim(),
          ifsc,
        },
      };
      try {
        try {
          const updated = await apiFetch(`/providers/${p.id}/controls`, {
            method: 'PATCH',
            body: JSON.stringify(payload),
          });
          Object.assign(p, updated, payload);
        } catch {
          // ignore if backend rejects extra profile fields
        }
        await updateProviderFirestore(p.id, payload);
        Object.assign(p, payload);
        renderTable();
        renderControlPanel(p);
        showToast('Provider profile updated');
      } catch (err) {
        showToast(err.message, 'error');
        return false;
      }
    },
  });
}

function renderControlPanel(p) {
  const panel = document.getElementById('providerControlPanel');
  if (!p) {
    panel.innerHTML = `<div class="empty-state">Select a provider.</div>`;
    return;
  }
  const initials = (p.businessName || 'PR').split(' ')[0].slice(0, 4).toUpperCase();
  const controls = p.controls || {};
  const docs = p.docs || {};
  const isSuspendedOrBanned = p.status === 'suspended' || p.status === 'banned' || p.status === 'frozen';

  const docButton = (key, label, present) => `
    <button type="button" class="doc-pill provider-doc-btn" data-doc-key="${key}" data-label="${label}" style="cursor:pointer;">
      ${label} ${present ? '✓' : '•'}
    </button>
  `;

  panel.innerHTML = `
    <div style="display:flex;justify-content:space-between;align-items:flex-start;gap:8px;margin-bottom:12px;">
      <div style="font-weight:700;font-size:13.5px;">Provider Control — ${escapeHtml(p.businessName)}</div>
      <button type="button" class="btn btn-outline btn-sm" id="editProviderBtn">Edit</button>
    </div>
    <div style="display:flex;align-items:center;gap:12px;">
      <div class="mono-avatar">${escapeHtml(initials)}</div>
      <div style="min-width:0;flex:1;">
        <div style="font-weight:700;">${escapeHtml(p.businessName)}</div>
        <div class="sub-line">${escapeHtml(p.ownerName)}</div>
        <div class="sub-line" style="display:flex;align-items:center;gap:6px;flex-wrap:wrap;">
          <span>${escapeHtml(p.email || 'No email')}</span>
          ${p.email ? `<button type="button" id="copyProvEmailBtn" style="font-size:10.5px;font-weight:600;color:var(--accent-mint-text);">Copy</button>` : ''}
        </div>
        <div class="sub-line tabular-nums">${escapeHtml(p.gstin || '')}</div>
      </div>
    </div>

    <div style="margin:10px 0;display:flex;gap:6px;flex-wrap:wrap;">
      ${renderKycBadge(p.kycStatus, p.status)}
      ${renderStatusBadge(p.status)}
    </div>

    ${p.statusReason ? `<div class="sub-line" style="margin-bottom:8px;color:var(--status-rejected-text);">Reason: ${escapeHtml(p.statusReason)}</div>` : ''}

    <div class="doc-pills">
      ${docButton('gstinCert', 'GSTIN Cert', docs.gstinCert)}
      ${docButton('bankProof', 'Bank Proof', docs.bankProof)}
    </div>

    <div style="display:grid;grid-template-columns:1fr 1fr;gap:8px;margin-bottom:12px;">
      <button type="button" class="btn btn-dark btn-sm" id="approveProviderKycBtn">✓ Approve KYC</button>
      <button type="button" class="btn btn-outline btn-sm" id="rejectProviderKycBtn">✕ Reject KYC</button>
    </div>

    <div style="display:flex;align-items:center;justify-content:space-between;margin-bottom:12px;">
      <span style="font-size:12.5px;font-weight:500;">Custom Commission Rate</span>
      <div class="stepper">
        <button type="button" id="commMinus">−</button>
        <strong id="commVal" class="tabular-nums">${p.commissionRate ?? 12}%</strong>
        <button type="button" id="commPlus">+</button>
      </div>
    </div>

    <div class="perm-row"><span>Storefront Live</span><label class="toggle"><input type="checkbox" data-ctrl="storefrontLive" ${controls.storefrontLive !== false ? 'checked' : ''}><span class="toggle-slider"></span></label></div>
    <div class="perm-row"><span>Auto-Approve Listings</span><label class="toggle"><input type="checkbox" data-ctrl="autoApproveListings" ${controls.autoApproveListings !== false ? 'checked' : ''}><span class="toggle-slider"></span></label></div>
    <div class="perm-row"><span>Featured Partner</span><label class="toggle"><input type="checkbox" data-ctrl="featuredPartner" ${controls.featuredPartner !== false ? 'checked' : ''}><span class="toggle-slider"></span></label></div>
    <div class="perm-row"><span>Payouts Enabled</span><label class="toggle"><input type="checkbox" data-ctrl="payoutsEnabled" ${controls.payoutsEnabled !== false ? 'checked' : ''}><span class="toggle-slider"></span></label></div>

    <div style="display:flex;flex-direction:column;gap:8px;margin-top:14px;">
      <button type="button" class="btn btn-dark btn-block" id="approveSaveBtn">Approve / Save Controls</button>
      <button type="button" class="btn btn-outline btn-block btn-sm" id="resetControlsBtn">Reset Controls to Default</button>
      <a href="products.html?provider=${encodeURIComponent(p.id)}" class="btn btn-outline btn-block">Inspect All ${p.listingsCount ?? 0} Listings</a>
      ${isSuspendedOrBanned
        ? `<button type="button" class="btn btn-dark btn-block" id="unsuspendProviderBtn">✓ Unsuspend / Unban Provider</button>`
        : `<button type="button" class="btn btn-danger-soft btn-block" id="suspendProviderBtn">Suspend / Ban Provider</button>`
      }
      <button type="button" class="btn btn-danger-outline btn-block" id="deleteProviderBtn">Delete Provider</button>
    </div>
  `;

  panel.querySelector('#editProviderBtn').onclick = () => openEditProviderModal(p);

  const copyBtn = panel.querySelector('#copyProvEmailBtn');
  if (copyBtn) {
    copyBtn.onclick = () => {
      navigator.clipboard?.writeText(p.email);
      showToast('Provider email copied');
    };
  }

  panel.querySelectorAll('.provider-doc-btn').forEach((btn) => {
    btn.onclick = async () => {
      const key = btn.dataset.docKey;
      const val = docs[key];
      if (!val || val === false) {
        showToast(`${btn.dataset.label} has not been uploaded yet`, 'error');
        return;
      }
      if (typeof val === 'string' && val.startsWith('http')) {
        openDocViewer({ title: `${p.businessName} — ${btn.dataset.label}`, url: val });
        return;
      }
      if (typeof val === 'string') {
        try {
          const res = await apiFetch(`/storage/signed-url?path=${encodeURIComponent(val)}`);
          openDocViewer({ title: `${p.businessName} — ${btn.dataset.label}`, url: res.url });
        } catch (err) {
          showToast(err.message, 'error');
        }
        return;
      }
      showToast(`${btn.dataset.label} verified (no file preview URL stored)`);
    };
  });

  panel.querySelector('#approveProviderKycBtn').onclick = async () => {
    try {
      const updated = await apiFetch(`/providers/${p.id}/kyc-approve`, { method: 'POST' });
      Object.assign(p, updated);
      renderTable();
      renderControlPanel(p);
      showToast(`KYC approved for ${p.businessName}`);
    } catch (err) {
      showToast(err.message, 'error');
    }
  };

  panel.querySelector('#rejectProviderKycBtn').onclick = () => {
    openModal({
      title: `Reject Provider KYC — ${p.businessName}`,
      bodyHtml: `
        <div class="form-group">
          <label class="form-label">Rejection Reason *</label>
          <input class="form-control" id="provKycRej" placeholder="e.g. Invalid GSTIN certificate or bank proof mismatch" required>
        </div>
      `,
      confirmLabel: 'Reject KYC',
      confirmVariant: 'btn-danger-soft',
      onConfirm: async (modal) => {
        const reason = modal.querySelector('#provKycRej').value.trim();
        if (!reason) {
          showToast('Please enter a reason', 'error');
          return false;
        }
        const updated = await apiFetch(`/providers/${p.id}/controls`, {
          method: 'PATCH',
          body: JSON.stringify({ kycStatus: 'rejected', kycRejectedReason: reason, status: 'paused' }),
        });
        Object.assign(p, updated);
        renderTable();
        renderControlPanel(p);
        showToast(`${p.businessName} KYC rejected`);
      },
    });
  };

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

  const resetCtrlBtn = panel.querySelector('#resetControlsBtn');
  if (resetCtrlBtn) {
    resetCtrlBtn.onclick = () => {
      panel.querySelectorAll('input[data-ctrl]').forEach((inp) => {
        inp.checked = true;
        controls[inp.dataset.ctrl] = true;
      });
      showToast('Controls reset to default (all enabled). Click Save to apply.');
    };
  }

  panel.querySelector('#approveSaveBtn').onclick = async () => {
    try {
      const updated = await apiFetch(`/providers/${p.id}/controls`, {
        method: 'PATCH',
        body: JSON.stringify({
          commissionRate: p.commissionRate,
          controls,
          status: controls.storefrontLive ? 'live' : p.status,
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
        title: `Suspend / Ban — ${p.businessName}`,
        bodyHtml: `
          <div class="form-group">
            <label class="form-label">Action</label>
            <select class="form-control" id="psType">
              <option value="suspended">Suspend (Hide storefront &amp; block bookings)</option>
              <option value="banned">Ban Permanently</option>
            </select>
          </div>
          <div class="form-group">
            <label class="form-label">Reason</label>
            <input class="form-control" id="psReason" placeholder="Optional reason">
          </div>
        `,
        confirmLabel: 'Confirm',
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
          renderControlPanel(p);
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
          <p style="margin-bottom:10px;">Restore storefront and payouts for <strong>${escapeHtml(p.businessName)}</strong>?</p>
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
          renderControlPanel(p);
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
          renderControlPanel(providersList.find((x) => x.id === selectedId));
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
      renderControlPanel(providersList.find((x) => x.id === selectedId));
    };
  });
}

async function loadProviders() {
  try {
    const data = await apiFetch(
      `/providers?tab=${currentTab}&search=${encodeURIComponent(currentSearch)}&page=${currentPage}&limit=10`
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
    renderControlPanel(providersList.find((p) => p.id === selectedId));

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
  if (!categoriesCache.length) {
    try {
      const res = await apiFetch('/categories?limit=100');
      categoriesCache = res.items || [];
    } catch {
      categoriesCache = [];
    }
  }
  const catOpts = [
    ...categoriesCache.map((c) => `<option value="${escapeHtml(c.name)}">${escapeHtml(c.name)}</option>`),
    `<option value="Other">Other</option>`,
  ].join('');
  openModal({
    title: 'Onboard New Provider',
    bodyHtml: `
      <div class="form-group"><label class="form-label">Business Name</label><input class="form-control" id="pBiz" required></div>
      <div class="form-group"><label class="form-label">Owner Name</label><input class="form-control" id="pOwner" required></div>
      <div class="form-group"><label class="form-label">Email</label><input class="form-control" id="pEmail" type="email"></div>
      <div class="form-group"><label class="form-label">Category</label><select class="form-control" id="pCat">${catOpts}</select></div>
      <div class="form-group"><label class="form-label">GSTIN</label><input class="form-control" id="pGstin" placeholder="24AABCA9012K1Z5" required></div>
    `,
    confirmLabel: 'Onboard Provider',
    onConfirm: async (modal) => {
      const onboardEmail = modal.querySelector('#pEmail').value.trim();
      await apiFetch('/providers', {
        method: 'POST',
        body: JSON.stringify({
          businessName: modal.querySelector('#pBiz').value.trim(),
          ownerName: modal.querySelector('#pOwner').value.trim(),
          ...(onboardEmail ? { email: onboardEmail } : {}),
          category: modal.querySelector('#pCat').value,
          gstin: modal.querySelector('#pGstin').value.trim(),
        }),
      });
      showToast('Provider onboarded to KYC queue');
      loadProviders();
    },
  });
});

loadProviders();
