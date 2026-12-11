import { apiFetch, requireAuth } from '../services/api.js';
import { renderSidebar } from '../components/sidebar.js';
import { renderHeader } from '../components/header.js';
import { renderPagination } from '../components/pagination.js';
import { openModal } from '../components/modal.js';
import { showToast } from '../components/toast.js';
import { escapeHtml, formatINR } from '../utils/format.js';

if (!requireAuth()) throw new Error('Unauthorized');

let currentCategory = 'all';
let currentStatus = 'all';
let currentSort = 'recent';
let currentSearch = '';
let currentPage = 1;
let productsList = [];
let categoriesList = [];

renderSidebar('products');
renderHeader({
  breadcrumb: 'Catalog / Manage Products',
  title: 'Manage Products',
  searchPlaceholder: 'Search product name, SKU, category...',
  actionsHtml: `<button type="button" class="btn btn-dark" id="addProductBtn">+ Add Product</button>`,
  onSearch: (q) => {
    currentSearch = q;
    currentPage = 1;
    loadProducts();
  },
});

function statusBadge(s) {
  if (s === 'live') return `<span class="badge badge-success">Live</span>`;
  if (s === 'pending_review') return `<span class="badge badge-pending">Pending</span>`;
  if (s === 'flagged') return `<span class="badge badge-warning">Flagged</span>`;
  return `<span class="badge badge-neutral">Taken Down</span>`;
}

function openProductModal(prod = null) {
  const images = [...(prod?.images?.length ? prod.images : prod?.imageUrl ? [prod.imageUrl] : ['../assets/images/products/macbook.svg'])];

  const catOptions = categoriesList
    .map((c) => `<option value="${escapeHtml(c.id)}" data-name="${escapeHtml(c.name)}" ${(prod?.categoryId === c.id || prod?.categoryName === c.name) ? 'selected' : ''}>${escapeHtml(c.name)}</option>`)
    .join('');

  openModal({
    title: prod ? `Edit Product — ${prod.title}` : 'Add New Product',
    bodyHtml: `
      <div class="form-group">
        <label class="form-label">Product Name *</label>
        <input class="form-control" id="pTitle" value="${escapeHtml(prod?.title || '')}" placeholder="e.g. Sony A7 IV Kit" required>
      </div>
      <div style="display:grid;grid-template-columns:1fr 1fr;gap:10px;">
        <div class="form-group">
          <label class="form-label">SKU *</label>
          <input class="form-control" id="pSku" value="${escapeHtml(prod?.sku || '')}" placeholder="RLX-CAM-101" required>
        </div>
        <div class="form-group">
          <label class="form-label">Category *</label>
          <select class="form-control" id="pCategory">${catOptions}</select>
        </div>
      </div>
      <div style="display:grid;grid-template-columns:1fr 1fr 1fr;gap:8px;">
        <div class="form-group">
          <label class="form-label">Day (₹) *</label>
          <input class="form-control tabular-nums" id="pDay" type="number" min="1" value="${prod?.pricePerDay ?? 499}" required>
        </div>
        <div class="form-group">
          <label class="form-label">Week (₹)</label>
          <input class="form-control tabular-nums" id="pWeek" type="number" min="0" value="${prod?.pricePerWeek ?? 2999}">
        </div>
        <div class="form-group">
          <label class="form-label">Month (₹)</label>
          <input class="form-control tabular-nums" id="pMonth" type="number" min="0" value="${prod?.pricePerMonth ?? 9999}">
        </div>
      </div>
      <div style="display:grid;grid-template-columns:1fr 1fr 1fr;gap:8px;">
        <div class="form-group">
          <label class="form-label">Deposit (₹) *</label>
          <input class="form-control tabular-nums" id="pDeposit" type="number" min="0" value="${prod?.depositAmount ?? 5000}" required>
        </div>
        <div class="form-group">
          <label class="form-label">Stock</label>
          <input class="form-control tabular-nums" id="pStock" type="number" min="0" value="${prod?.stock ?? 1}">
        </div>
        <div class="form-group">
          <label class="form-label">Status</label>
          <select class="form-control" id="pStatus">
            <option value="live" ${prod?.status === 'live' ? 'selected' : ''}>Live</option>
            <option value="pending_review" ${prod?.status === 'pending_review' ? 'selected' : ''}>Pending</option>
            <option value="taken_down" ${prod?.status === 'taken_down' ? 'selected' : ''}>Taken Down</option>
          </select>
        </div>
      </div>
      <div class="form-group">
        <label class="form-label">Product Images (Multi-upload)</label>
        <label class="btn btn-outline btn-sm" style="cursor:pointer;width:fit-content;">
          + Upload Images
          <input type="file" id="pMultiImages" accept="image/*" multiple style="display:none;">
        </label>
        <div class="multi-img-list" id="multiImgPreview"></div>
      </div>
    `,
    confirmLabel: prod ? 'Save Product' : 'Create Product',
    onConfirm: async (modal) => {
      const title = modal.querySelector('#pTitle').value.trim();
      const sku = modal.querySelector('#pSku').value.trim();
      const catSel = modal.querySelector('#pCategory');
      const categoryId = catSel.value;
      const categoryName = catSel.options[catSel.selectedIndex]?.dataset?.name || '';
      const pricePerDay = Number(modal.querySelector('#pDay').value || 0);
      const pricePerWeek = Number(modal.querySelector('#pWeek').value || 0);
      const pricePerMonth = Number(modal.querySelector('#pMonth').value || 0);
      const depositAmount = Number(modal.querySelector('#pDeposit').value || 0);
      const stock = Number(modal.querySelector('#pStock').value || 0);
      const status = modal.querySelector('#pStatus').value;

      if (title.length < 2 || sku.length < 2 || pricePerDay < 1) {
        showToast('Please enter valid Title, SKU, and Day price (> 0)', 'error');
        return false;
      }

      const payload = {
        title,
        sku,
        categoryId,
        categoryName,
        pricePerDay,
        pricePerWeek,
        pricePerMonth,
        depositAmount,
        stock,
        available: stock > 0,
        status,
        images,
        imageUrl: images[0] || '../assets/images/products/macbook.svg',
      };

      try {
        if (prod) {
          await apiFetch(`/products/${prod.id}`, { method: 'PATCH', body: JSON.stringify(payload) });
          showToast('Product updated');
        } else {
          await apiFetch('/products', { method: 'POST', body: JSON.stringify(payload) });
          showToast('Product created');
        }
        loadProducts();
      } catch (err) {
        showToast(err.message, 'error');
        return false;
      }
    },
  });

  function renderImgPreviews() {
    const box = document.getElementById('multiImgPreview');
    if (!box) return;
    box.innerHTML = images
      .map((url, idx) => `
        <div class="multi-img-chip">
          <img src="${escapeHtml(url)}" alt="img" onerror="this.src='../assets/images/products/macbook.svg'">
          <button type="button" class="multi-img-remove" data-idx="${idx}" title="Remove">×</button>
        </div>
      `)
      .join('');
    box.querySelectorAll('.multi-img-remove').forEach((b) => {
      b.onclick = () => {
        images.splice(Number(b.dataset.idx), 1);
        renderImgPreviews();
      };
    });
  }

  setTimeout(() => {
    renderImgPreviews();
    const inp = document.getElementById('pMultiImages');
    if (inp) {
      inp.onchange = async () => {
        const files = Array.from(inp.files || []);
        for (const file of files) {
          const fd = new FormData();
          fd.append('file', file);
          try {
            const res = await apiFetch('/storage/upload?folder=products', { method: 'POST', body: fd });
            images.push(res.url);
          } catch (err) {
            showToast(err.message, 'error');
          }
        }
        renderImgPreviews();
      };
    }
  }, 20);
}

function renderTable() {
  const tbody = document.getElementById('productsTableBody');
  if (!productsList.length) {
    tbody.innerHTML = `<tr><td colspan="9" style="text-align:center;color:var(--text-muted);padding:24px;">No products match your filter.</td></tr>`;
    return;
  }

  tbody.innerHTML = productsList
    .map((p) => {
      const available = p.available !== false;
      const thumb = (p.images && p.images[0]) || p.imageUrl || '../assets/images/products/macbook.svg';
      return `
        <tr>
          <td>
            <div style="display:flex;align-items:center;gap:10px;">
              <img class="prod-thumb" src="${escapeHtml(thumb)}" alt="${escapeHtml(p.title)}" onerror="this.src='../assets/images/products/macbook.svg'">
              <div>
                <strong>${escapeHtml(p.title)}</strong>
                <div class="sub-line">${escapeHtml(p.sku)}</div>
              </div>
            </div>
          </td>
          <td>${escapeHtml(p.categoryName)}</td>
          <td class="tabular-nums">
            <strong>${formatINR(p.pricePerDay)}</strong>/d
            <div class="sub-line">${formatINR(p.pricePerWeek || p.pricePerDay * 6)}/w • ${formatINR(p.pricePerMonth || p.pricePerDay * 20)}/m</div>
          </td>
          <td class="tabular-nums">${formatINR(p.depositAmount)}</td>
          <td class="tabular-nums">${p.stock ?? 1}</td>
          <td>
            <label class="toggle">
              <input type="checkbox" class="avail-toggle" data-id="${p.id}" ${available ? 'checked' : ''}>
              <span class="toggle-slider"></span>
            </label>
          </td>
          <td class="tabular-nums">${p.rating ?? 4.8} <span style="color:var(--status-star);">★</span></td>
          <td>${statusBadge(p.status)}</td>
          <td style="text-align:right;">
            <button type="button" class="btn btn-outline btn-sm edit-prod-btn" data-id="${p.id}">Edit</button>
            <button type="button" class="btn btn-danger-outline btn-sm del-prod-btn" data-id="${p.id}">Delete</button>
          </td>
        </tr>
      `;
    })
    .join('');

  tbody.querySelectorAll('.avail-toggle').forEach((tog) => {
    tog.onchange = async () => {
      try {
        await apiFetch(`/products/${tog.dataset.id}`, {
          method: 'PATCH',
          body: JSON.stringify({ available: tog.checked }),
        });
        showToast(`Availability ${tog.checked ? 'enabled' : 'disabled'}`);
      } catch (err) {
        tog.checked = !tog.checked;
        showToast(err.message, 'error');
      }
    };
  });

  tbody.querySelectorAll('.edit-prod-btn').forEach((btn) => {
    btn.onclick = () => {
      const prod = productsList.find((x) => x.id === btn.dataset.id);
      if (prod) openProductModal(prod);
    };
  });

  tbody.querySelectorAll('.del-prod-btn').forEach((btn) => {
    btn.onclick = () => {
      const prod = productsList.find((x) => x.id === btn.dataset.id);
      if (!prod) return;
      openModal({
        title: `Delete Product — ${prod.title}`,
        bodyHtml: `<p>Are you sure you want to permanently delete <strong>${escapeHtml(prod.title)}</strong> (${escapeHtml(prod.sku)})?</p>`,
        confirmLabel: 'Delete Product',
        confirmVariant: 'btn-danger-soft',
        onConfirm: async () => {
          try {
            await apiFetch(`/products/${prod.id}`, { method: 'DELETE' });
            showToast(`Product '${prod.title}' deleted`);
            loadProducts();
          } catch (err) {
            showToast(err.message, 'error');
            return false;
          }
        },
      });
    };
  });
}

async function loadProducts() {
  try {
    const data = await apiFetch(
      `/products?category=${encodeURIComponent(currentCategory)}&status=${currentStatus}&sort=${currentSort}&search=${encodeURIComponent(currentSearch)}&page=${currentPage}&limit=10`
    );
    productsList = data.items || [];
    categoriesList = data.categories || [];

    const catSel = document.getElementById('prodCatFilter');
    const prevCat = catSel.value;
    catSel.innerHTML = `<option value="all">All Categories</option>` + categoriesList
      .map((c) => `<option value="${escapeHtml(c.id)}">${escapeHtml(c.name)}</option>`)
      .join('');
    catSel.value = prevCat || 'all';

    const stats = data.stats || {};
    document.getElementById('prodTotal').textContent = String(stats.totalAll ?? data.total ?? productsList.length);
    document.getElementById('prodLive').textContent = String(stats.totalActive ?? 0);
    document.getElementById('prodAvgRate').textContent = formatINR(stats.avgDailyRate ?? 0);
    document.getElementById('prodOut').textContent = String(productsList.filter((p) => p.available === false || p.stock === 0).length);

    renderTable();
    renderPagination(document.getElementById('productsFooter'), {
      page: data.page || 1,
      totalPages: data.totalPages || 1,
      total: data.total || 0,
      label: 'products',
      onPageChange: (next) => {
        currentPage = next;
        loadProducts();
      },
    });
  } catch (err) {
    showToast(err.message, 'error');
  }
}

document.getElementById('prodCatFilter').onchange = (e) => {
  currentCategory = e.target.value;
  currentPage = 1;
  loadProducts();
};
document.getElementById('prodStatusFilter').onchange = (e) => {
  currentStatus = e.target.value;
  currentPage = 1;
  loadProducts();
};
document.getElementById('prodSortSelect').onchange = (e) => {
  currentSort = e.target.value;
  currentPage = 1;
  loadProducts();
};
document.getElementById('addProductBtn').onclick = () => openProductModal(null);

loadProducts();
