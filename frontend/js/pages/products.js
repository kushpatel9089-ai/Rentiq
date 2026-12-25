import { apiFetch, clearApiCache, getFirebaseAuth, requireAuth } from '../services/api.js';
import { renderSidebar } from '../components/sidebar.js';
import { renderHeader } from '../components/header.js';
import { DEFAULT_PAGE_SIZE, renderPagination } from '../components/pagination.js';
import { renderStatusBadge } from '../components/badge.js';
import { openDocViewer } from '../components/doc-viewer.js';
import { openImageCropper } from '../components/image_cropper.js';
import { openModal } from '../components/modal.js';
import { showToast } from '../components/toast.js';
import { escapeHtml, formatINR } from '../utils/format.js';

if (!requireAuth()) throw new Error('Unauthorized');

const params = new URLSearchParams(window.location.search);
let currentCategory = 'all';
let currentProvider = params.get('provider') || 'all';
let currentStatus = 'all';
let currentSort = 'recent';
let currentSearch = '';
let currentPage = 1;
let deepLinkProductId = params.get('id') || '';
const fromOrders = params.get('from') === 'orders';

let productsList = [];
let categoriesList = [];
let providersList = [];
let productStatuses = [
  { value: 'live', label: 'Live' },
  { value: 'pending_review', label: 'Pending Review' },
  { value: 'draft', label: 'Draft' },
  { value: 'paused', label: 'Paused' },
  { value: 'taken_down', label: 'Taken Down' },
];
let legacyStatusLabels = { flagged: 'Under Review' };

async function loadAdminMeta() {
  try {
    const meta = await apiFetch('/config/admin-meta');
    if (Array.isArray(meta?.productStatuses) && meta.productStatuses.length) {
      productStatuses = meta.productStatuses;
    }
    if (meta?.legacyStatusLabels && typeof meta.legacyStatusLabels === 'object') {
      legacyStatusLabels = meta.legacyStatusLabels;
    }
  } catch {
    // Keep clean default options if config endpoint temporarily unavailable
  }
}

renderSidebar('products');
renderHeader({
  breadcrumb: 'Catalog / Manage Products',
  title: 'Manage Products',
  searchPlaceholder: 'Search product name, SKU, category, provider...',
  actionsHtml: `
    ${fromOrders ? `<a href="orders.html" class="btn btn-outline">← Back to Live Orders</a>` : ''}
    <button type="button" class="btn btn-dark" id="addProductBtn">+ Add Product</button>
  `,
  onSearch: (q) => {
    currentSearch = q;
    currentPage = 1;
    loadProducts();
  },
});

async function syncProductFirestore(productId, payload) {
  const auth = await getFirebaseAuth();
  if (!auth) return;
  const { getFirestore, doc, setDoc } = await import('https://www.gstatic.com/firebasejs/10.14.1/firebase-firestore.js');
  const db = getFirestore(auth.app);
  await setDoc(doc(db, 'products', productId), { ...payload, updatedAt: new Date().toISOString() }, { merge: true });
  clearApiCache();
}

function openProductModal(prod = null) {
  const images = [...(prod?.images?.length ? prod.images : prod?.imageUrl ? [prod.imageUrl] : ['../assets/images/products/macbook.svg'])];

  const catOptions = [
    ...categoriesList.map((c) => {
      const inactive = (c.status || 'active') !== 'active' ? ' (Inactive)' : '';
      return `<option value="${escapeHtml(c.id)}" data-name="${escapeHtml(c.name)}" ${(prod?.categoryId === c.id || prod?.categoryName === c.name) ? 'selected' : ''}>${escapeHtml(c.name)}${inactive}</option>`;
    }),
    `<option value="other" data-name="Other" ${(prod?.categoryId === 'other' || prod?.customCategory) ? 'selected' : ''}>Other</option>`,
  ].join('');

  const provOptions = providersList
    .map((pr) => `<option value="${escapeHtml(pr.id)}" data-name="${escapeHtml(pr.businessName)}" ${prod?.providerId === pr.id ? 'selected' : ''}>${escapeHtml(pr.businessName)}</option>`)
    .join('');

  openModal({
    title: prod ? `Edit Product — ${prod.title}` : 'Add New Product',
    bodyHtml: `
      <div class="form-group">
        <label class="form-label">Product Name *</label>
        <input class="form-control" id="pTitle" value="${escapeHtml(prod?.title || '')}" placeholder="e.g. Sony A7 IV Kit" required>
      </div>
      <div class="form-group">
        <label class="form-label">Description</label>
        <textarea class="form-control" id="pDesc" rows="2" placeholder="Product condition, included accessories...">${escapeHtml(prod?.description || '')}</textarea>
      </div>
      <div style="display:grid;grid-template-columns:1fr 1fr 1fr;gap:8px;">
        <div class="form-group">
          <label class="form-label">SKU *</label>
          <input class="form-control" id="pSku" value="${escapeHtml(prod?.sku || '')}" placeholder="RLX-CAM-101" required>
        </div>
        <div class="form-group">
          <label class="form-label">Category *</label>
          <select class="form-control" id="pCategory">${catOptions}</select>
        </div>
        <div class="form-group">
          <label class="form-label">Provider</label>
          <select class="form-control" id="pProvider">${provOptions || `<option value="PRV-001" data-name="Apex Luxury Rentals">Apex Luxury Rentals</option>`}</select>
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
            ${productStatuses.map((s) => `<option value="${escapeHtml(s.value)}" ${(prod?.status || 'live') === s.value ? 'selected' : ''}>${escapeHtml(s.label)}</option>`).join('')}
          </select>
        </div>
      </div>
      <div class="form-group" id="pCustomCatWrap" style="display:${(prod?.categoryId === 'other' || prod?.customCategory) ? 'flex' : 'none'};">
        <label class="form-label">Custom Category Name *</label>
        <input class="form-control" id="pCustomCat" value="${escapeHtml(prod?.customCategory || '')}" placeholder="Enter custom category">
      </div>
      <div class="form-group">
        <label class="form-label">Specifications</label>
        <input class="form-control" id="pSpecs" value="${escapeHtml(prod?.specs || '')}" placeholder="e.g. M3 Pro, 18GB RAM, 512GB SSD">
      </div>
      <div class="form-group">
        <label class="form-label">Product Gallery (Upload &amp; Crop, Paste URL, Reorder ←/→, Remove)</label>
        <div style="display:flex;gap:8px;align-items:center;flex-wrap:wrap;">
          <label class="btn btn-outline btn-sm" style="cursor:pointer;width:fit-content;">
            + Upload &amp; Crop
            <input type="file" id="pMultiImages" accept="image/*" multiple style="display:none;">
          </label>
          <input class="form-control" id="pImgUrlAdd" placeholder="Paste image URL (https://...)" style="flex:1;min-width:180px;height:32px;font-size:12px;">
          <button type="button" class="btn btn-outline btn-sm" id="pAddUrlBtn">Add URL</button>
        </div>
        <div class="multi-img-list" id="multiImgPreview"></div>
      </div>
      <div style="margin-top:10px;background:#F5F6F8;border:1px solid #ECEEF2;border-radius:16px;padding:12px;display:flex;align-items:center;gap:14px;flex-wrap:wrap;">
        <div style="width:142px;padding:8px;background:#fff;border-radius:18px;border:1.6px solid #EBEAF8;box-shadow:0 4px 12px rgba(4,16,52,0.05);">
          <div style="aspect-ratio:1/1;background:#fff;border-radius:12px;overflow:hidden;display:flex;align-items:center;justify-content:center;">
            <img id="pLiveCardImg" src="${escapeHtml(images[0] || '../assets/images/products/macbook.svg')}" alt="Preview" style="width:100%;height:100%;object-fit:contain;background:#fff;" onerror="this.src='../assets/images/products/macbook.svg'">
          </div>
          <div style="font-size:9.5px;color:#6B6B73;margin-top:6px;">Starting rate</div>
          <div id="pLiveCardPrice" style="font-size:12px;font-weight:800;color:#041034;">From ${formatINR(prod?.pricePerDay ?? 499)}/day</div>
          <div id="pLiveCardTitle" style="font-size:11px;font-weight:600;color:#192032;white-space:nowrap;overflow:hidden;text-overflow:ellipsis;">${escapeHtml(prod?.title || 'Product Title')}</div>
        </div>
        <div style="flex:1;min-width:160px;">
          <div style="font-size:12px;font-weight:700;color:#1945E6;">Live In-Card Preview</div>
          <div style="font-size:11.5px;color:#6B6B73;margin:3px 0 8px;">Shows how your cover photo renders on pure white Rentiq product cards.</div>
          <button type="button" class="btn btn-outline btn-sm" id="pCropCoverBtn">Crop Cover Image</button>
        </div>
      </div>
    `,
    confirmLabel: prod ? 'Save Product' : 'Create Product',
    onConfirm: async (modal) => {
      const title = modal.querySelector('#pTitle').value.trim();
      const description = modal.querySelector('#pDesc').value.trim();
      const specs = modal.querySelector('#pSpecs').value.trim();
      const sku = modal.querySelector('#pSku').value.trim();
      const catSel = modal.querySelector('#pCategory');
      let categoryId = catSel.value;
      let categoryName = catSel.options[catSel.selectedIndex]?.dataset?.name || '';
      const customCategory = categoryId === 'other' ? (modal.querySelector('#pCustomCat')?.value.trim() || '') : '';
      if (categoryId === 'other') {
        if (!customCategory || customCategory.length < 2) {
          showToast('Please enter a new category name (min 2 characters)', 'error');
          return false;
        }
        const duplicate = categoriesList.find((c) => String(c.name || '').trim().toLowerCase() === customCategory.toLowerCase());
        if (duplicate) {
          showToast(`Category '${duplicate.name}' already exists — select it from the list.`, 'error');
          return false;
        }
        try {
          const createdCat = await apiFetch('/categories', {
            method: 'POST',
            body: JSON.stringify({ name: customCategory, maxDailyRate: 2500, minDepositMultiplier: 10, status: 'active' }),
          });
          if (createdCat?.id) {
            categoryId = createdCat.id;
            categoryName = createdCat.name || customCategory;
            categoriesList.push(createdCat);
          }
        } catch (err) {
          showToast(err.message || 'Could not create new category', 'error');
          return false;
        }
      }
      const provSel = modal.querySelector('#pProvider');
      const providerId = provSel.value;
      const providerName = provSel.options[provSel.selectedIndex]?.dataset?.name || '';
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
        description,
        specs,
        sku,
        categoryId,
        categoryName,
        customCategory: customCategory || null,
        providerId,
        providerName,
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
          try {
            await apiFetch(`/products/${prod.id}`, { method: 'PATCH', body: JSON.stringify(payload) });
          } catch {
            // fallback to direct Firestore sync
          }
          await syncProductFirestore(prod.id, payload);
          showToast('Product updated');
        } else {
          const created = await apiFetch('/products', { method: 'POST', body: JSON.stringify(payload) });
          if (created?.id) await syncProductFirestore(created.id, payload);
          showToast('Product created');
        }
        loadProducts(true);
      } catch (err) {
        showToast(err.message, 'error');
        return false;
      }
    },
  });

  function updateLiveCardPreview() {
    const imgEl = document.getElementById('pLiveCardImg');
    const titleEl = document.getElementById('pLiveCardTitle');
    const priceEl = document.getElementById('pLiveCardPrice');
    if (imgEl) imgEl.src = images[0] || '../assets/images/products/macbook.svg';
    const tVal = document.getElementById('pTitle')?.value.trim();
    if (titleEl) titleEl.textContent = tVal || 'Product Title';
    const dVal = Number(document.getElementById('pDay')?.value || 0);
    if (priceEl) priceEl.textContent = `From ${formatINR(dVal > 0 ? dVal : 0)}/day`;
  }

  function renderImgPreviews() {
    const box = document.getElementById('multiImgPreview');
    if (!box) return;
    box.innerHTML = images
      .map((url, idx) => `
        <div class="multi-img-chip" style="width:76px;height:60px;background:#fff;border-radius:10px;border:1.4px solid #EBEAF8;">
          <img src="${escapeHtml(url)}" alt="img" class="gallery-zoom-img" data-url="${escapeHtml(url)}" style="cursor:pointer;object-fit:contain;background:#fff;" onerror="this.src='../assets/images/products/macbook.svg'">
          <button type="button" class="multi-img-remove" data-idx="${idx}" title="Remove">×</button>
          <button type="button" class="img-crop" data-idx="${idx}" title="Crop" style="position:absolute;bottom:2px;right:2px;background:#1945E6;color:#fff;font-size:9px;border:none;border-radius:4px;padding:1px 4px;cursor:pointer;">Crop</button>
          ${idx > 0 ? `<button type="button" class="img-left" data-idx="${idx}" title="Move left" style="position:absolute;bottom:2px;left:2px;background:rgba(17,24,39,0.75);color:#fff;font-size:10px;border:none;border-radius:4px;padding:0 4px;cursor:pointer;">←</button>` : ''}
        </div>
      `)
      .join('');
    box.querySelectorAll('.gallery-zoom-img').forEach((im) => {
      im.onclick = () => openDocViewer({ title: prod?.title || 'Product Image', url: im.dataset.url });
    });
    box.querySelectorAll('.multi-img-remove').forEach((b) => {
      b.onclick = () => {
        images.splice(Number(b.dataset.idx), 1);
        renderImgPreviews();
      };
    });
    box.querySelectorAll('.img-left').forEach((b) => {
      b.onclick = () => {
        const i = Number(b.dataset.idx);
        [images[i - 1], images[i]] = [images[i], images[i - 1]];
        renderImgPreviews();
      };
    });
    box.querySelectorAll('.img-crop').forEach((b) => {
      b.onclick = () => cropGalleryIndex(Number(b.dataset.idx));
    });
    updateLiveCardPreview();
  }

  async function cropGalleryIndex(idx) {
    const src = images[idx];
    if (!src) return;
    const tVal = document.getElementById('pTitle')?.value.trim() || 'Product Title';
    const dVal = Number(document.getElementById('pDay')?.value || 0);
    const cropped = await openImageCropper({
      source: src,
      mode: 'product',
      title: tVal,
      subtitle: `From ${formatINR(dVal > 0 ? dVal : 499)}/day`,
      fileName: `product-${idx + 1}.jpg`,
    });
    if (!cropped) return;
    const fd = new FormData();
    fd.append('file', cropped);
    try {
      const res = await apiFetch('/storage/upload?folder=products', { method: 'POST', body: fd });
      images[idx] = res.url;
      renderImgPreviews();
      showToast('Cropped image uploaded');
    } catch (err) {
      showToast(err.message || 'Upload failed', 'error');
    }
  }

  setTimeout(() => {
    renderImgPreviews();
    document.getElementById('pTitle')?.addEventListener('input', updateLiveCardPreview);
    document.getElementById('pDay')?.addEventListener('input', updateLiveCardPreview);
    document.getElementById('pCropCoverBtn')?.addEventListener('click', () => {
      if (!images.length) {
        showToast('Upload or add an image first', 'error');
        return;
      }
      cropGalleryIndex(0);
    });
    const catSelEl = document.getElementById('pCategory');
    const customWrap = document.getElementById('pCustomCatWrap');
    if (catSelEl && customWrap) {
      catSelEl.onchange = () => {
        customWrap.style.display = catSelEl.value === 'other' ? 'flex' : 'none';
      };
    }
    const urlAddBtn = document.getElementById('pAddUrlBtn');
    const urlAddInp = document.getElementById('pImgUrlAdd');
    if (urlAddBtn && urlAddInp) {
      urlAddBtn.onclick = () => {
        const u = urlAddInp.value.trim();
        if (!u) return;
        images.push(u);
        urlAddInp.value = '';
        renderImgPreviews();
      };
    }
    const inp = document.getElementById('pMultiImages');
    if (inp) {
      inp.onchange = async () => {
        const files = Array.from(inp.files || []);
        const tVal = document.getElementById('pTitle')?.value.trim() || 'Product Title';
        const dVal = Number(document.getElementById('pDay')?.value || 0);
        for (const rawFile of files) {
          const cropped = await openImageCropper({
            source: rawFile,
            mode: 'product',
            title: tVal,
            subtitle: `From ${formatINR(dVal > 0 ? dVal : 499)}/day`,
            fileName: rawFile.name,
          });
          const fileToUpload = cropped || rawFile;
          const fd = new FormData();
          fd.append('file', fileToUpload);
          try {
            const res = await apiFetch('/storage/upload?folder=products', { method: 'POST', body: fd });
            images.push(res.url);
          } catch (err) {
            showToast(err.message, 'error');
          }
        }
        inp.value = '';
        renderImgPreviews();
      };
    }
  }, 20);
}

function renderTable() {
  const tbody = document.getElementById('productsTableBody');
  if (!productsList.length) {
    tbody.innerHTML = `<tr><td colspan="10" class="empty-state">No products match your filter.</td></tr>`;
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
              <img class="prod-thumb prod-view-img" data-title="${escapeHtml(p.title)}" data-url="${escapeHtml(thumb)}" style="cursor:pointer;" loading="lazy" src="${escapeHtml(thumb)}" alt="${escapeHtml(p.title)}" onerror="this.src='../assets/images/products/macbook.svg'">
              <div>
                <strong>${escapeHtml(p.title)}</strong>
                <div class="sub-line">${escapeHtml(p.sku)}</div>
              </div>
            </div>
          </td>
          <td>${escapeHtml(p.customCategory ? `Other: ${p.customCategory}` : (p.categoryName || ''))}</td>
          <td>
            <a href="providers.html?id=${encodeURIComponent(p.providerId || '')}" style="font-weight:600;color:var(--accent-mint-text);text-decoration:underline;">
              ${escapeHtml(p.providerName || 'Provider')}
            </a>
            <div class="sub-line">${escapeHtml(p.providerEmail || p.providerPhone || '')}</div>
          </td>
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
          <td class="tabular-nums">${p.rating ? `${p.rating} <span style="color:var(--status-star);">★</span>` : 'New'}</td>
          <td>${legacyStatusLabels[p.status] ? `<span class="badge badge-neutral">${escapeHtml(legacyStatusLabels[p.status])}</span>` : renderStatusBadge(p.status)}</td>
          <td style="text-align:right;">
            <button type="button" class="btn btn-outline btn-sm edit-prod-btn" data-id="${p.id}">Edit</button>
            <button type="button" class="btn btn-danger-outline btn-sm del-prod-btn" data-id="${p.id}">Delete</button>
          </td>
        </tr>
      `;
    })
    .join('');

  tbody.querySelectorAll('.prod-view-img').forEach((im) => {
    im.onclick = () => openDocViewer({ title: im.dataset.title, url: im.dataset.url });
  });

  tbody.querySelectorAll('.avail-toggle').forEach((tog) => {
    tog.onchange = async () => {
      try {
        try {
          await apiFetch(`/products/${tog.dataset.id}`, {
            method: 'PATCH',
            body: JSON.stringify({ available: tog.checked }),
          });
        } catch {
          // fallback
        }
        await syncProductFirestore(tog.dataset.id, { available: tog.checked });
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

async function loadProducts(skipCache = false) {
  try {
    const data = await apiFetch(
      `/products?category=${encodeURIComponent(currentCategory)}&provider=${encodeURIComponent(currentProvider)}&status=${currentStatus}&sort=${currentSort}&search=${encodeURIComponent(currentSearch)}&page=${currentPage}&limit=${DEFAULT_PAGE_SIZE}`,
      { skipCache }
    );
    productsList = data.items || [];
    categoriesList = data.categories || [];
    providersList = data.providers || [];

    const catSel = document.getElementById('prodCatFilter');
    const prevCat = catSel.value;
    catSel.innerHTML = `<option value="all">All Categories</option>` + categoriesList
      .map((c) => {
        const inactive = (c.status || 'active') !== 'active' ? ' (Inactive)' : '';
        return `<option value="${escapeHtml(c.id)}">${escapeHtml(c.name)}${inactive}</option>`;
      })
      .join('') + `<option value="other">Other</option>`;
    catSel.value = prevCat || 'all';

    const provSel = document.getElementById('prodProviderFilter');
    if (provSel) {
      provSel.innerHTML = `<option value="all">All Providers</option>` + providersList
        .map((pr) => `<option value="${escapeHtml(pr.id)}">${escapeHtml(pr.businessName)}</option>`)
        .join('');
      provSel.value = currentProvider || 'all';
    }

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

    if (deepLinkProductId) {
      const targetId = deepLinkProductId;
      deepLinkProductId = '';
      let found = productsList.find((p) => p.id === targetId);
      if (!found) {
        try {
          const auth = await getFirebaseAuth();
          if (auth) {
            const { getFirestore, doc, getDoc } = await import('https://www.gstatic.com/firebasejs/10.14.1/firebase-firestore.js');
            const snap = await getDoc(doc(getFirestore(auth.app), 'products', targetId));
            if (snap.exists()) found = { id: snap.id, ...snap.data() };
          }
        } catch {
          // ignore lookup failure, show friendly toast below
        }
      }
      if (found) openProductModal(found);
      else showToast(`Product '${targetId}' was deleted or not found`, 'error');
    }
  } catch (err) {
    showToast(err.message, 'error');
  }
}

document.getElementById('prodCatFilter').onchange = (e) => {
  currentCategory = e.target.value;
  currentPage = 1;
  loadProducts();
};
document.getElementById('prodProviderFilter').onchange = (e) => {
  currentProvider = e.target.value;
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

loadAdminMeta().finally(() => loadProducts());
