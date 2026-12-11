import { apiFetch, requireAuth } from '../services/api.js';
import { renderSidebar } from '../components/sidebar.js';
import { renderHeader } from '../components/header.js';
import { renderPagination } from '../components/pagination.js';
import { openModal } from '../components/modal.js';
import { showToast } from '../components/toast.js';
import { escapeHtml } from '../utils/format.js';

if (!requireAuth()) throw new Error('Unauthorized');

let currentTab = 'kyc_queue';
let currentSearch = '';
let currentPage = 1;
let providersList = [];
let selectedId = null;

renderSidebar('providers');
renderHeader({
  breadcrumb: 'Admin Panel / Providers Control',
  title: 'Provider Management & KYC Control',
  searchPlaceholder: 'Search business name, GSTIN, owner...',
  actionsHtml: `<button type="button" class="btn btn-dark" id="onboardBtn">+ Onboard Provider</button>`,
  onSearch: (q) => {
    currentSearch = q;
    loadProviders();
  },
});

function kycBadge(status) {
  if (status === 'gstin_verified') return `<span class="badge badge-success">GSTIN Verified ✓</span>`;
  if (status === 'verified') return `<span class="badge badge-success">Verified ✓</span>`;
  if (status === 'under_review') return `<span class="badge badge-neutral">Under Review</span>`;
  return `<span class="badge badge-pending">KYC Pending</span>`;
}

function statusBadge(status) {
  if (status === 'live') return `<span class="badge badge-success">Live</span>`;
  if (status === 'paused') return `<span class="badge badge-neutral">Paused</span>`;
  if (status === 'frozen') return `<span class="badge badge-danger">Frozen</span>`;
  return `<span class="badge badge-pending">Pending</span>`;
}

function renderControlPanel(p) {
  const panel = document.getElementById('providerControlPanel');
  if (!p) {
    panel.innerHTML = `<div style="color:var(--text-muted);">Select a provider.</div>`;
    return;
  }
  const initials = p.businessName.split(' ')[0].slice(0, 4).toUpperCase();
  const controls = p.controls || {};
  const docs = p.docs || {};

  panel.innerHTML = `
    <div style="font-weight:700;font-size:13.5px;margin-bottom:12px;">Provider Control Panel — ${escapeHtml(p.businessName)}</div>
    <div style="display:flex;align-items:center;gap:12px;">
      <div class="mono-avatar">${escapeHtml(initials)}</div>
      <div>
        <div style="font-weight:700;">${escapeHtml(p.businessName)}</div>
        <div class="sub-line">${escapeHtml(p.ownerName)}</div>
        <div class="sub-line tabular-nums">${escapeHtml(p.gstin)}</div>
      </div>
    </div>

    <div class="kyc-banner">✓ ${p.kycStatus === 'kyc_pending' ? 'KYC Verification Pending' : 'KYC & Bank Verified'}</div>

    <div class="doc-pills">
      <span class="doc-pill">GSTIN Cert ${docs.gstinCert ? '✓' : '•'}</span>
      <span class="doc-pill">PAN Card ${docs.panCard ? '✓' : '•'}</span>
      <span class="doc-pill">Bank Proof ${docs.bankProof ? '✓' : '•'}</span>
    </div>

    <div style="display:flex;align-items:center;justify-content:space-between;margin-bottom:12px;">
      <span style="font-size:12.5px;font-weight:500;">Custom Commission Rate</span>
      <div class="stepper">
        <button type="button" id="commMinus">−</button>
        <strong id="commVal" class="tabular-nums">${p.commissionRate}%</strong>
        <button type="button" id="commPlus">+</button>
      </div>
    </div>

    <div class="perm-row"><span>Storefront Live</span><label class="toggle"><input type="checkbox" data-ctrl="storefrontLive" ${controls.storefrontLive ? 'checked' : ''}><span class="toggle-slider"></span></label></div>
    <div class="perm-row"><span>Auto-Approve Listings</span><label class="toggle"><input type="checkbox" data-ctrl="autoApproveListings" ${controls.autoApproveListings ? 'checked' : ''}><span class="toggle-slider"></span></label></div>
    <div class="perm-row"><span>Featured Partner</span><label class="toggle"><input type="checkbox" data-ctrl="featuredPartner" ${controls.featuredPartner ? 'checked' : ''}><span class="toggle-slider"></span></label></div>
    <div class="perm-row"><span>Payouts Enabled</span><label class="toggle"><input type="checkbox" data-ctrl="payoutsEnabled" ${controls.payoutsEnabled ? 'checked' : ''}><span class="toggle-slider"></span></label></div>

    <div style="display:flex;flex-direction:column;gap:8px;margin-top:14px;">
      <button type="button" class="btn btn-dark btn-block" id="approveSaveBtn">Approve / Save Controls</button>
      <a href="listings.html" class="btn btn-outline btn-block">Inspect All ${p.listingsCount} Listings</a>
      <button type="button" class="btn btn-block" id="freezeBtn" style="color:var(--status-danger-text);font-size:12px;font-weight:600;">Pause Storefront / Freeze Payout</button>
    </div>
  `;

  panel.querySelector('#commMinus').onclick = () => {
    p.commissionRate = Math.max(0, p.commissionRate - 1);
    panel.querySelector('#commVal').textContent = `${p.commissionRate}%`;
  };
  panel.querySelector('#commPlus').onclick = () => {
    p.commissionRate = Math.min(50, p.commissionRate + 1);
    panel.querySelector('#commVal').textContent = `${p.commissionRate}%`;
  };

  panel.querySelectorAll('input[data-ctrl]').forEach((inp) => {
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

  panel.querySelector('#freezeBtn').onclick = async () => {
    try {
      const updated = await apiFetch(`/providers/${p.id}/controls`, {
        method: 'PATCH',
        body: JSON.stringify({ status: 'frozen', controls: { ...controls, storefrontLive: false, payoutsEnabled: false } }),
      });
      Object.assign(p, updated);
      renderTable();
      renderControlPanel(p);
      showToast(`${p.businessName} storefront paused & payouts frozen`);
    } catch (err) {
      showToast(err.message, 'error');
    }
  };
}

function renderTable() {
  const tbody = document.getElementById('providersTableBody');
  tbody.innerHTML = providersList
    .map((p) => `
      <tr class="${p.id === selectedId ? 'selected-lavender' : ''}" data-id="${p.id}">
        <td>
          <strong>${escapeHtml(p.businessName)}</strong>
          <div class="sub-line">${escapeHtml(p.ownerName)}</div>
        </td>
        <td>${escapeHtml(p.category)}</td>
        <td>${kycBadge(p.kycStatus)}</td>
        <td>${p.listingsCount} items</td>
        <td class="tabular-nums">${p.commissionRate}%</td>
        <td>${p.rating ? `${p.rating} <span style="color:var(--status-star);">★</span>` : 'New'}</td>
        <td>${statusBadge(p.status)}</td>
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

document.getElementById('onboardBtn').addEventListener('click', () => {
  openModal({
    title: 'Onboard New Provider',
    bodyHtml: `
      <div class="form-group"><label class="form-label">Business Name</label><input class="form-control" id="pBiz" required></div>
      <div class="form-group"><label class="form-label">Owner Name</label><input class="form-control" id="pOwner" required></div>
      <div class="form-group"><label class="form-label">Category</label><input class="form-control" id="pCat" value="Electronics & Cameras"></div>
      <div class="form-group"><label class="form-label">GSTIN</label><input class="form-control" id="pGstin" placeholder="24AABCA9012K1Z5" required></div>
    `,
    confirmLabel: 'Onboard Provider',
    onConfirm: async (modal) => {
      await apiFetch('/providers', {
        method: 'POST',
        body: JSON.stringify({
          businessName: modal.querySelector('#pBiz').value.trim(),
          ownerName: modal.querySelector('#pOwner').value.trim(),
          category: modal.querySelector('#pCat').value.trim(),
          gstin: modal.querySelector('#pGstin').value.trim(),
        }),
      });
      showToast('Provider onboarded to KYC queue');
      loadProviders();
    },
  });
});

loadProviders();
