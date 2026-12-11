import { apiFetch, requireAuth } from '../services/api.js';
import { renderSidebar } from '../components/sidebar.js';
import { renderHeader } from '../components/header.js';
import { openModal } from '../components/modal.js';
import { showToast } from '../components/toast.js';
import { escapeHtml, formatINR } from '../utils/format.js';

if (!requireAuth()) throw new Error('Unauthorized');

let currentCategory = 'all';
let currentStatus = 'all';
let currentSearch = '';
let productsList = [];
let categoriesList = [];
const selectedIds = new Set();

renderSidebar('listings');
renderHeader({
  breadcrumb: '04 Listings, Catalog & Pricing Control',
  title: 'Listings & Catalog Moderation',
  searchPlaceholder: 'Search product, SKU, provider, category...',
  actionsHtml: `
    <button type="button" class="btn btn-outline" id="manageCatsBtn">⚙ Manage Categories</button>
    <button type="button" class="btn btn-dark" id="featureBannerBtn">+ Feature Banner</button>
  `,
  onSearch: (q) => {
    currentSearch = q;
    loadProducts();
  },
});

function renderCategoryPills() {
  const host = document.getElementById('categoryPills');
  const allBtn = `<button type="button" class="pill-tab cat-pill ${currentCategory === 'all' ? 'active' : ''}" data-cat="all">All (4,218)</button>`;
  const catBtns = categoriesList
    .map((c, idx) => {
      const tint = idx === 0 ? 'mint' : idx === 1 ? 'lavender' : '';
      const active = currentCategory === c.name ? 'active' : '';
      return `<button type="button" class="pill-tab cat-pill ${tint} ${active}" data-cat="${escapeHtml(c.name)}">${escapeHtml(c.name)} (${c.count.toLocaleString('en-IN')})</button>`;
    })
    .join('');
  host.innerHTML = allBtn + catBtns;

  host.querySelectorAll('.cat-pill').forEach((btn) => {
    btn.onclick = () => {
      currentCategory = btn.dataset.cat;
      renderCategoryPills();
      loadProducts();
    };
  });
}

function renderProducts() {
  const grid = document.getElementById('productGrid');
  if (!productsList.length) {
    grid.innerHTML = `<div class="card" style="grid-column:1/-1;text-align:center;color:var(--text-muted);padding:32px;">No listings found for this filter.</div>`;
    return;
  }

  grid.innerHTML = productsList
    .map((p) => {
      let statusHtml = `<span class="badge badge-success">• Live</span>`;
      let rightControls = `
        <label style="display:inline-flex;align-items:center;gap:6px;font-size:11.5px;">Featured
          <label class="toggle"><input type="checkbox" class="feat-toggle" data-id="${p.id}" ${p.featured ? 'checked' : ''}><span class="toggle-slider"></span></label>
        </label>
        <div style="display:flex;gap:6px;">
          <button type="button" class="btn btn-outline btn-sm edit-rate-btn" data-id="${p.id}">Edit Rate</button>
          <button type="button" class="btn btn-outline btn-sm unlist-btn" data-id="${p.id}">Unlist</button>
        </div>
      `;

      if (p.status === 'pending_review') {
        statusHtml = `<span class="badge badge-pending">Pending Review</span>`;
        rightControls = `
          <div style="display:flex;gap:6px;">
            <button type="button" class="btn btn-dark btn-sm approve-btn" data-id="${p.id}">Approve</button>
            <button type="button" class="btn btn-outline btn-sm reject-btn" data-id="${p.id}">Reject</button>
          </div>
        `;
      } else if (p.status === 'flagged') {
        statusHtml = `<span class="badge badge-dark">Flagged: ${escapeHtml(p.flagReason || 'Policy')}</span>`;
        rightControls = `
          <div style="display:flex;gap:6px;">
            <button type="button" class="btn btn-dark btn-sm approve-btn" data-id="${p.id}">Inspect</button>
            <button type="button" class="btn btn-outline btn-sm reject-btn" data-id="${p.id}">Takedown</button>
          </div>
        `;
      }

      return `
        <article class="product-card">
          <div class="product-thumb-row">
            <img class="product-thumb" src="${escapeHtml(p.imageUrl || '../assets/images/products/macbook.svg')}" alt="${escapeHtml(p.title)}">
            <input type="checkbox" class="prod-check" data-id="${p.id}" ${selectedIds.has(p.id) ? 'checked' : ''}>
          </div>
          <div>
            <div class="product-title">${escapeHtml(p.title)}</div>
            <div class="product-meta">Provider: ${escapeHtml(p.providerName)} • SKU: ${escapeHtml(p.sku)}</div>
          </div>
          <div class="product-price tabular-nums">${formatINR(p.pricePerDay)}/day • Deposit ${formatINR(p.depositAmount)}</div>
          <div class="product-footer">
            ${statusHtml}
            ${rightControls}
          </div>
        </article>
      `;
    })
    .join('');

  grid.querySelectorAll('.prod-check').forEach((chk) => {
    chk.onchange = () => {
      if (chk.checked) selectedIds.add(chk.dataset.id);
      else selectedIds.delete(chk.dataset.id);
    };
  });

  grid.querySelectorAll('.feat-toggle').forEach((tog) => {
    tog.onchange = async () => {
      try {
        await apiFetch(`/products/${tog.dataset.id}`, {
          method: 'PATCH',
          body: JSON.stringify({ featured: tog.checked }),
        });
        showToast('Featured status updated');
      } catch (err) {
        tog.checked = !tog.checked;
        showToast(err.message, 'error');
      }
    };
  });

  grid.querySelectorAll('.edit-rate-btn').forEach((btn) => {
    btn.onclick = () => {
      const prod = productsList.find((x) => x.id === btn.dataset.id);
      openModal({
        title: `Edit Rate — ${prod.title}`,
        bodyHtml: `
          <div class="form-group"><label class="form-label">Price / Day (₹)</label><input class="form-control" id="rateDay" type="number" min="1" value="${prod.pricePerDay}"></div>
          <div class="form-group"><label class="form-label">Security Deposit (₹)</label><input class="form-control" id="rateDep" type="number" min="0" value="${prod.depositAmount}"></div>
        `,
        confirmLabel: 'Save Rate',
        onConfirm: async (modal) => {
          await apiFetch(`/products/${prod.id}`, {
            method: 'PATCH',
            body: JSON.stringify({
              pricePerDay: Number(modal.querySelector('#rateDay').value),
              depositAmount: Number(modal.querySelector('#rateDep').value),
            }),
          });
          showToast('Pricing updated');
          loadProducts();
        },
      });
    };
  });

  grid.querySelectorAll('.approve-btn').forEach((btn) => {
    btn.onclick = async () => {
      btn.disabled = true;
      try {
        await apiFetch(`/products/${btn.dataset.id}`, { method: 'PATCH', body: JSON.stringify({ status: 'live' }) });
        showToast('Listing approved & published');
        loadProducts();
      } catch (err) {
        showToast(err.message, 'error');
        btn.disabled = false;
      }
    };
  });

  grid.querySelectorAll('.unlist-btn, .reject-btn').forEach((btn) => {
    btn.onclick = async () => {
      btn.disabled = true;
      try {
        await apiFetch(`/products/${btn.dataset.id}`, { method: 'PATCH', body: JSON.stringify({ status: 'taken_down' }) });
        showToast('Listing taken down');
        loadProducts();
      } catch (err) {
        showToast(err.message, 'error');
        btn.disabled = false;
      }
    };
  });
}

async function loadProducts() {
  try {
    const [data, settingsData] = await Promise.all([
      apiFetch(`/products?category=${encodeURIComponent(currentCategory)}&status=${currentStatus}&search=${encodeURIComponent(currentSearch)}`),
      apiFetch('/settings'),
    ]);
    productsList = data.items;
    categoriesList = data.categories;

    // Dynamic stats
    const st = data.stats || {};
    document.getElementById('statTotalActive').textContent = Number(st.totalActive ?? 0).toLocaleString('en-IN');
    document.getElementById('statAvgRate').textContent = formatINR(st.avgDailyRate ?? 0);
    document.getElementById('statGlobalEscrow').textContent = st.globalEscrow || '12%';

    // Dynamic category rules
    const rulesEl = document.getElementById('categoryRulesList');
    if (rulesEl) {
      rulesEl.innerHTML = categoriesList.slice(0, 2).map((c, idx) => `
        <div class="rule-box ${idx === 0 ? 'lavender' : 'mint'}">
          <div style="font-weight:700;font-size:13px;">${escapeHtml(c.name)} Rules</div>
          <div style="font-size:11.5px;color:var(--text-secondary);">Max ${formatINR(c.maxDailyRate || 2500)}/day • Min Deposit ${c.minDepositMultiplier || 10}x • ${escapeHtml(c.kycLevelRequired || 'KYC Level 1')}</div>
        </div>
      `).join('');
    }

    // Dynamic hero banner & toggle
    const hero = settingsData?.settings?.heroBanner || {};
    document.getElementById('heroTitlePreview').textContent = hero.title || 'Rent Premium Products';
    document.getElementById('heroSubPreview').textContent = hero.subtitle || 'On Rent. For Your Needs.';
    const autoHide = settingsData?.settings?.platformControls?.autoHideBelowRating;
    if (autoHide != null) document.getElementById('autoHideToggle').checked = !!autoHide;

    renderCategoryPills();
    renderProducts();
  } catch (err) {
    showToast(err.message, 'error');
  }
}

document.getElementById('statusFilterTabs').addEventListener('click', (e) => {
  const btn = e.target.closest('.pill-tab');
  if (!btn) return;
  document.querySelectorAll('#statusFilterTabs .pill-tab').forEach((b) => b.classList.remove('active'));
  btn.classList.add('active');
  currentStatus = btn.dataset.status;
  loadProducts();
});

document.getElementById('selectAllProducts').addEventListener('change', (e) => {
  if (e.target.checked) productsList.forEach((p) => selectedIds.add(p.id));
  else selectedIds.clear();
  renderProducts();
});

async function runBulk(action) {
  if (!selectedIds.size) {
    showToast('Select at least one listing', 'error');
    return;
  }
  await apiFetch('/products/bulk-action', {
    method: 'POST',
    body: JSON.stringify({ productIds: Array.from(selectedIds), action }),
  });
  selectedIds.clear();
  showToast(`Bulk ${action} completed`);
  loadProducts();
}

document.getElementById('approveSelectedBtn').onclick = () => runBulk('approve');
document.getElementById('removeSelectedBtn').onclick = () => runBulk('remove');

document.getElementById('manageCatsBtn').onclick = () => {
  openModal({
    title: 'Add New Category',
    bodyHtml: `
      <div class="form-group"><label class="form-label">Category Name</label><input class="form-control" id="cName" placeholder="e.g. Drones"></div>
      <div class="form-group"><label class="form-label">Max Daily Rate (₹)</label><input class="form-control" id="cRate" type="number" value="3500"></div>
    `,
    confirmLabel: 'Create Category',
    onConfirm: async (modal) => {
      await apiFetch('/categories', {
        method: 'POST',
        body: JSON.stringify({
          name: modal.querySelector('#cName').value.trim(),
          maxDailyRate: Number(modal.querySelector('#cRate').value),
        }),
      });
      showToast('Category added');
      loadProducts();
    },
  });
};

document.getElementById('updateBannerBtn').onclick = () => {
  openModal({
    title: 'Update Homepage Hero Banner',
    bodyHtml: `
      <div class="form-group"><label class="form-label">Banner Title</label><input class="form-control" id="hTitle" value="Rent Premium Products"></div>
      <div class="form-group"><label class="form-label">Subtitle</label><input class="form-control" id="hSub" value="On Rent. For Your Needs."></div>
    `,
    confirmLabel: 'Publish Banner',
    onConfirm: async (modal) => {
      const title = modal.querySelector('#hTitle').value.trim();
      const subtitle = modal.querySelector('#hSub').value.trim();
      await apiFetch('/settings/controls', {
        method: 'PATCH',
        body: JSON.stringify({ heroBanner: { title, subtitle } }),
      });
      document.getElementById('heroTitlePreview').textContent = title;
      document.getElementById('heroSubPreview').textContent = subtitle;
      showToast('Homepage hero banner updated');
    },
  });
};

document.getElementById('featureBannerBtn').onclick = () => document.getElementById('updateBannerBtn').click();

document.getElementById('autoHideToggle').addEventListener('change', async (e) => {
  try {
    await apiFetch('/settings/controls', {
      method: 'PATCH',
      body: JSON.stringify({ autoHideBelowRating: e.target.checked }),
    });
    showToast(`Auto-hide below 3.5★ ${e.target.checked ? 'enabled' : 'disabled'}`);
  } catch (err) {
    e.target.checked = !e.target.checked;
    showToast(err.message, 'error');
  }
});

loadProducts();
