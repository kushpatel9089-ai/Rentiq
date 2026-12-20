import { apiFetch } from '../services/api.js';
import { openModal } from '../components/modal.js';
import { showToast } from '../components/toast.js';
import { escapeHtml, formatDateIST, formatINR } from '../utils/format.js';

export function mountCmsManagers({ mountId }) {
  const host = document.getElementById(mountId);
  if (!host) return;

  host.innerHTML = `
    <section class="split-layout" style="margin-top:16px;">
      <div class="card">
        <div class="card-header">
          <div>
            <h2 class="card-title">Pending Product Approvals</h2>
            <div class="card-subtitle">Provider listings awaiting approval before going live</div>
          </div>
          <button type="button" class="btn btn-outline btn-sm" id="cmsRefreshBtn">Refresh All</button>
        </div>
        <div class="table-wrap">
          <table class="data-table">
            <thead>
              <tr>
                <th>Product</th>
                <th>Provider</th>
                <th>Daily / Deposit</th>
                <th style="text-align:right;">Decision</th>
              </tr>
            </thead>
            <tbody id="pendingApprovalsBody"></tbody>
          </table>
        </div>
      </div>

      <div class="card">
        <div class="card-header">
          <div>
            <h2 class="card-title">Homepage Carousel Banners</h2>
            <div class="card-subtitle">Dynamic banners synced to Flutter dashboard</div>
          </div>
          <button type="button" class="btn btn-dark btn-sm" id="addBannerBtn">+ Banner</button>
        </div>
        <div class="table-wrap">
          <table class="data-table">
            <thead>
              <tr>
                <th>Banner</th>
                <th>Category</th>
                <th>Order</th>
                <th style="text-align:right;">Action</th>
              </tr>
            </thead>
            <tbody id="bannersTableBody"></tbody>
          </table>
        </div>
      </div>
    </section>

    <section class="split-layout" style="margin-top:16px;">
      <div class="card">
        <div class="card-header">
          <div>
            <h2 class="card-title">Flash Sales &amp; Top Value Deals</h2>
            <div class="card-subtitle">Controls Sale countdown and deal badges across app</div>
          </div>
          <button type="button" class="btn btn-dark btn-sm" id="addSaleBtn">+ Campaign</button>
        </div>
        <div class="table-wrap">
          <table class="data-table">
            <thead>
              <tr>
                <th>Campaign</th>
                <th>Type</th>
                <th>Discount</th>
                <th>Ends At</th>
                <th style="text-align:right;">Action</th>
              </tr>
            </thead>
            <tbody id="salesTableBody"></tbody>
          </table>
        </div>
      </div>

      <div class="card">
        <div class="card-header">
          <div>
            <h2 class="card-title">Product Reviews Moderation</h2>
            <div class="card-subtitle">Show or hide renter reviews</div>
          </div>
        </div>
        <div class="table-wrap">
          <table class="data-table">
            <thead>
              <tr>
                <th>Product &amp; Renter</th>
                <th>Rating</th>
                <th>Status</th>
                <th style="text-align:right;">Toggle</th>
              </tr>
            </thead>
            <tbody id="reviewsModBody"></tbody>
          </table>
        </div>
      </div>
    </section>
  `;

  let allProducts = [];

  async function loadAll() {
    await Promise.all([loadPendingProducts(), loadBanners(), loadSales(), loadReviews()]);
  }

  async function loadPendingProducts() {
    const tbody = document.getElementById('pendingApprovalsBody');
    try {
      const res = await apiFetch('/products?page=1&limit=100', { noCache: true });
      allProducts = res.items || [];
      const pending = allProducts.filter((p) => p.status === 'pending_review');
      if (!pending.length) {
        tbody.innerHTML = '<tr><td colspan="4" style="color:var(--text-muted);">No listings waiting for approval.</td></tr>';
        return;
      }
      tbody.innerHTML = pending.map((p) => {
        const catLabel = p.customCategory ? `${p.categoryName || 'Other'} (${p.customCategory})` : (p.categoryName || '');
        return `
        <tr>
          <td><strong>${escapeHtml(p.title)}</strong><div class="sub-line">${escapeHtml(catLabel)}</div></td>
          <td>${escapeHtml(p.providerName || p.providerId)}</td>
          <td class="tabular-nums">${formatINR(p.pricePerDay)}/day • ${formatINR(p.depositAmount)}</td>
          <td style="text-align:right;white-space:nowrap;">
            <button type="button" class="btn btn-dark btn-sm prod-app-btn" data-id="${escapeHtml(p.id)}">Approve</button>
            <button type="button" class="btn btn-outline btn-sm prod-rej-btn" data-id="${escapeHtml(p.id)}" style="margin-left:6px;">Reject</button>
          </td>
        </tr>
      `;
      }).join('');

      tbody.querySelectorAll('.prod-app-btn').forEach((btn) => {
        btn.onclick = async () => {
          await apiFetch(`/admin/products/${encodeURIComponent(btn.dataset.id)}/approve`, {
            method: 'PATCH',
            body: JSON.stringify({ approved: true }),
          });
          showToast('Listing approved & provider notified.', 'success');
          await loadPendingProducts();
        };
      });

      tbody.querySelectorAll('.prod-rej-btn').forEach((btn) => {
        btn.onclick = () => openModal({
          title: 'Reject Product Listing',
          confirmLabel: 'Reject Listing',
          confirmVariant: 'btn-danger',
          bodyHtml: '<div class="form-group"><label class="form-label">Rejection Reason</label><input class="form-control" id="rejReasonInp" placeholder="e.g. Unclear product images"></div>',
          onConfirm: async (modal) => {
            const reason = modal.querySelector('#rejReasonInp').value.trim();
            await apiFetch(`/admin/products/${encodeURIComponent(btn.dataset.id)}/approve`, {
              method: 'PATCH',
              body: JSON.stringify({ approved: false, reason }),
            });
            showToast('Listing rejected.', 'success');
            await loadPendingProducts();
            return true;
          },
        });
      });
    } catch (err) {
      tbody.innerHTML = `<tr><td colspan="4" style="color:#DC2626;">${escapeHtml(err.message)}</td></tr>`;
    }
  }

  async function loadBanners() {
    const tbody = document.getElementById('bannersTableBody');
    try {
      const res = await apiFetch('/admin/banners', { noCache: true });
      const items = res.items || [];
      if (!items.length) {
        tbody.innerHTML = '<tr><td colspan="4" style="color:var(--text-muted);">No carousel banners configured.</td></tr>';
        return;
      }
      tbody.innerHTML = items.map((b) => `
        <tr>
          <td><strong>${escapeHtml(b.title)}</strong><div class="sub-line">${escapeHtml(b.subtitle)}</div></td>
          <td>${escapeHtml(b.targetCategoryName || 'All')}</td>
          <td class="tabular-nums">${escapeHtml(b.sortOrder ?? 0)}</td>
          <td style="text-align:right;">
            <button type="button" class="btn btn-outline btn-sm del-banner-btn" data-id="${escapeHtml(b.id)}">Delete</button>
          </td>
        </tr>
      `).join('');
      tbody.querySelectorAll('.del-banner-btn').forEach((btn) => {
        btn.onclick = async () => {
          await apiFetch(`/admin/banners/${encodeURIComponent(btn.dataset.id)}`, { method: 'DELETE' });
          showToast('Banner deleted.', 'success');
          await loadBanners();
        };
      });
    } catch (err) {
      tbody.innerHTML = `<tr><td colspan="4" style="color:#DC2626;">${escapeHtml(err.message)}</td></tr>`;
    }
  }

  async function loadSales() {
    const tbody = document.getElementById('salesTableBody');
    try {
      const res = await apiFetch('/admin/sales', { noCache: true });
      const items = res.items || [];
      if (!items.length) {
        tbody.innerHTML = '<tr><td colspan="5" style="color:var(--text-muted);">No active sales or deal campaigns.</td></tr>';
        return;
      }
      tbody.innerHTML = items.map((s) => `
        <tr>
          <td><strong>${escapeHtml(s.title)}</strong><div class="sub-line">${escapeHtml((s.productIds || []).length)} products</div></td>
          <td><span class="badge ${s.type === 'flash_sale' ? 'badge-warning' : 'badge-success'}">${escapeHtml(s.type)}</span></td>
          <td class="tabular-nums">${escapeHtml(s.discountPercent || 0)}%</td>
          <td>${escapeHtml(formatDateIST(s.endsAt, true))}</td>
          <td style="text-align:right;">
            <button type="button" class="btn btn-outline btn-sm del-sale-btn" data-id="${escapeHtml(s.id)}">Delete</button>
          </td>
        </tr>
      `).join('');
      tbody.querySelectorAll('.del-sale-btn').forEach((btn) => {
        btn.onclick = async () => {
          await apiFetch(`/admin/sales/${encodeURIComponent(btn.dataset.id)}`, { method: 'DELETE' });
          showToast('Campaign removed.', 'success');
          await loadSales();
        };
      });
    } catch (err) {
      tbody.innerHTML = `<tr><td colspan="5" style="color:#DC2626;">${escapeHtml(err.message)}</td></tr>`;
    }
  }

  async function loadReviews() {
    const tbody = document.getElementById('reviewsModBody');
    try {
      const res = await apiFetch('/admin/reviews', { noCache: true });
      const items = res.items || [];
      if (!items.length) {
        tbody.innerHTML = '<tr><td colspan="4" style="color:var(--text-muted);">No reviews submitted yet.</td></tr>';
        return;
      }
      tbody.innerHTML = items.slice(0, 15).map((r) => `
        <tr>
          <td><strong>${escapeHtml(r.productTitle || 'Product')}</strong><div class="sub-line">${escapeHtml(r.reviewerName)} • "${escapeHtml((r.comment || '').slice(0, 50))}"</div></td>
          <td class="tabular-nums">${escapeHtml(r.rating)} ★</td>
          <td><span class="badge ${r.status === 'published' ? 'badge-success' : 'badge-neutral'}">${escapeHtml(r.status)}</span></td>
          <td style="text-align:right;">
            <button type="button" class="btn btn-outline btn-sm rev-toggle-btn" data-id="${escapeHtml(r.id)}" data-status="${r.status === 'published' ? 'hidden' : 'published'}">
              ${r.status === 'published' ? 'Hide' : 'Publish'}
            </button>
          </td>
        </tr>
      `).join('');
      tbody.querySelectorAll('.rev-toggle-btn').forEach((btn) => {
        btn.onclick = async () => {
          await apiFetch(`/admin/reviews/${encodeURIComponent(btn.dataset.id)}`, {
            method: 'PATCH',
            body: JSON.stringify({ status: btn.dataset.status }),
          });
          showToast(`Review marked ${btn.dataset.status}.`, 'success');
          await loadReviews();
        };
      });
    } catch (err) {
      tbody.innerHTML = `<tr><td colspan="4" style="color:#DC2626;">${escapeHtml(err.message)}</td></tr>`;
    }
  }

  document.getElementById('addBannerBtn').onclick = () => {
    openModal({
      title: 'Create Carousel Banner',
      confirmLabel: 'Save Banner',
      bodyHtml: `
        <div class="form-group"><label class="form-label">Title</label><input class="form-control" id="bTitle" placeholder="Rent Flagship Gear Today"></div>
        <div class="form-group" style="margin-top:8px;"><label class="form-label">Subtitle</label><input class="form-control" id="bSub" placeholder="Starting ₹399/day"></div>
        <div class="form-group" style="margin-top:8px;"><label class="form-label">Image URL</label><input class="form-control" id="bImg" placeholder="https://..."></div>
        <div class="form-group" style="margin-top:8px;"><label class="form-label">Target Type</label>
          <select class="form-control" id="bTargetType">
            <option value="category">Category</option>
            <option value="product">Product</option>
            <option value="sale">Sale</option>
            <option value="external">External Link</option>
          </select>
        </div>
        <div class="form-group" style="margin-top:8px;"><label class="form-label">Target ID / Category Name / URL</label><input class="form-control" id="bTargetId" placeholder="Cameras or PRD-SONY-A7IV or https://..."></div>
        <div class="form-group" style="margin-top:8px;"><label class="form-label">Sort Order</label><input class="form-control" id="bSort" type="number" value="0"></div>
      `,
      onConfirm: async (modal) => {
        const title = modal.querySelector('#bTitle').value.trim();
        const imageUrl = modal.querySelector('#bImg').value.trim();
        const targetType = modal.querySelector('#bTargetType').value;
        const targetVal = modal.querySelector('#bTargetId').value.trim();
        if (!title || !imageUrl) {
          showToast('Title and Image URL are required.', 'error');
          return false;
        }
        await apiFetch('/admin/banners', {
          method: 'POST',
          body: JSON.stringify({
            title,
            subtitle: modal.querySelector('#bSub').value.trim(),
            ctaLabel: 'Rent Now',
            imageUrl,
            targetType,
            targetId: targetType === 'external' ? null : (targetVal || null),
            targetUrl: targetType === 'external' ? (targetVal || null) : null,
            targetCategoryName: targetType === 'category' ? (targetVal || null) : null,
            productId: targetType === 'product' ? (targetVal || null) : null,
            sortOrder: Number(modal.querySelector('#bSort').value || 0),
            active: true,
          }),
        });
        showToast('Banner created.', 'success');
        await loadBanners();
        return true;
      },
    });
  };

  document.getElementById('addSaleBtn').onclick = () => {
    const productOptions = allProducts.slice(0, 20).map((p) =>
      `<label style="display:flex;align-items:center;gap:6px;font-size:12px;margin:4px 0;"><input type="checkbox" class="sale-prod-cb" value="${escapeHtml(p.id)}"> ${escapeHtml(p.title)}</label>`
    ).join('');
    const defaultEnds = new Date(Date.now() + 24 * 3600 * 1000).toISOString().slice(0, 16);

    openModal({
      title: 'Create Sale / Top Value Campaign',
      confirmLabel: 'Publish Campaign',
      bodyHtml: `
        <div class="form-group"><label class="form-label">Campaign Title</label><input class="form-control" id="sTitle" placeholder="Weekend Flash Deals"></div>
        <div class="form-group" style="margin-top:8px;">
          <label class="form-label">Type</label>
          <select class="form-control" id="sType">
            <option value="flash_sale">Flash Sale (Lowest Prices)</option>
            <option value="top_value">Top Value Deals</option>
          </select>
        </div>
        <div class="form-group" style="margin-top:8px;"><label class="form-label">Discount %</label><input class="form-control" id="sDisc" type="number" value="25" min="0" max="90"></div>
        <div class="form-group" style="margin-top:8px;"><label class="form-label">Ends At</label><input class="form-control" id="sEnds" type="datetime-local" value="${defaultEnds}"></div>
        <div class="form-group" style="margin-top:8px;">
          <label class="form-label">Select Products</label>
          <div style="max-height:140px;overflow:auto;border:1px solid var(--border-subtle);padding:8px;border-radius:8px;">${productOptions || '<span class="sub-line">No products loaded</span>'}</div>
        </div>
      `,
      onConfirm: async (modal) => {
        const title = modal.querySelector('#sTitle').value.trim();
        const productIds = Array.from(modal.querySelectorAll('.sale-prod-cb:checked')).map((el) => el.value);
        const endsRaw = modal.querySelector('#sEnds').value;
        const endsAt = endsRaw ? new Date(endsRaw).toISOString() : new Date(Date.now() + 86400000).toISOString();
        if (!title) {
          showToast('Campaign title is required.', 'error');
          return false;
        }
        await apiFetch('/admin/sales', {
          method: 'POST',
          body: JSON.stringify({
            title,
            type: modal.querySelector('#sType').value,
            discountPercent: Number(modal.querySelector('#sDisc').value || 0),
            endsAt,
            productIds,
            active: true,
          }),
        });
        showToast('Campaign published!', 'success');
        await loadSales();
        return true;
      },
    });
  };

  document.getElementById('cmsRefreshBtn').onclick = loadAll;
  loadAll();
}
