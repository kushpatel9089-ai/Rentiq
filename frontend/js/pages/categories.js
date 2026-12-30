import { apiFetch, clearApiCache, getFirebaseAuth, requireAuth } from '../services/api.js';
import { renderSidebar } from '../components/sidebar.js';
import { renderHeader } from '../components/header.js';
import { DEFAULT_PAGE_SIZE, renderPagination } from '../components/pagination.js';
import { openDocViewer } from '../components/doc-viewer.js';
import { openImageCropper } from '../components/image_cropper.js';
import { openModal } from '../components/modal.js';
import { showToast } from '../components/toast.js';
import { escapeHtml, formatDateIST, formatINR } from '../utils/format.js';
import { bindDigitsOnly, isValidPrice6 } from '../utils/validation.js';

if (!requireAuth()) throw new Error('Unauthorized');

let currentSearch = '';
let currentCategoryFilter = 'all';
let currentPage = 1;
let categoriesList = [];
let allCategoriesList = [];

renderSidebar('categories');
renderHeader({
  breadcrumb: 'Catalog / Manage Categories',
  title: 'Manage Categories',
  searchPlaceholder: 'Search categories by name...',
  actionsHtml: `<button type="button" class="btn btn-dark" id="addCategoryBtn">+ Add Category</button>`,
  onSearch: (q) => {
    currentSearch = q;
    currentPage = 1;
    loadCategories();
  },
});

async function syncCategoryFirestore(categoryId, payload) {
  const auth = await getFirebaseAuth();
  if (!auth) return;
  const { getFirestore, doc, setDoc } = await import('https://www.gstatic.com/firebasejs/10.14.1/firebase-firestore.js');
  const db = getFirestore(auth.app);
  await setDoc(doc(db, 'categories', categoryId), { ...payload, updatedAt: new Date().toISOString() }, { merge: true });
  clearApiCache();
}

function openCategoryForm(cat = null) {
  let imageUrl = cat?.imageUrl || '';
  let uploadedPath = '';
  openModal({
    title: cat ? `Edit Category — ${cat.name}` : 'Add New Category',
    bodyHtml: `
      <div style="display:flex;align-items:center;gap:14px;margin-bottom:12px;background:#F5F6F8;border:1px solid #ECEEF2;border-radius:16px;padding:12px;">
        <div style="width:94px;padding:8px;background:#EAE0FD;border-radius:18px;display:flex;flex-direction:column;align-items:center;flex-shrink:0;">
          <img id="catImgPreview" src="${escapeHtml(imageUrl || '../assets/images/products/macbook.svg')}" width="64" height="64" style="border-radius:16px;object-fit:contain;background:#fff;border:2.6px solid #8A2BE1;cursor:pointer;" onerror="this.src='../assets/images/products/macbook.svg'">
          <span id="catCardPreviewName" style="margin-top:4px;font-size:10px;font-weight:800;color:#4F2B92;max-width:78px;overflow:hidden;text-overflow:ellipsis;white-space:nowrap;">${escapeHtml(cat?.name || 'Category')}</span>
        </div>
        <div style="display:flex;flex-direction:column;gap:6px;flex:1;">
          <div style="font-size:12px;font-weight:700;color:#1945E6;">Live In-Card Category Preview</div>
          <div style="display:flex;gap:6px;flex-wrap:wrap;align-items:center;">
            <label class="btn btn-outline btn-sm" style="cursor:pointer;">
              Upload &amp; Crop
              <input type="file" id="catImgInput" accept="image/*" style="display:none;">
            </label>
            <button type="button" class="btn btn-outline btn-sm" id="cropCatImgBtn">Crop Current</button>
            <button type="button" class="btn btn-danger-outline btn-sm" id="removeCatImgBtn">Remove</button>
          </div>
        </div>
      </div>
      <div class="form-group">
        <label class="form-label">Image link</label>
        <input class="form-control" id="catImgUrlInput" value="${escapeHtml(imageUrl)}" placeholder="https://...">
      </div>
      <div class="form-group">
        <label class="form-label">Category Name *</label>
        <input class="form-control" id="catNameInput" value="${escapeHtml(cat?.name || '')}" placeholder="e.g. Cameras & Lenses" required>
      </div>
      <div class="form-group">
        <label class="form-label">Description</label>
        <textarea class="form-control" id="catDescInput" rows="2" placeholder="Short category description">${escapeHtml(cat?.description || '')}</textarea>
      </div>
      <div style="display:grid;grid-template-columns:1fr 1fr;gap:10px;">
        <div class="form-group">
          <label class="form-label">Max Daily Rate (₹, max 6 digits)</label>
          <input class="form-control tabular-nums" id="catMaxRateInput" type="text" inputmode="numeric" maxlength="6" value="${escapeHtml(String(cat?.maxDailyRate ?? 2500))}">
        </div>
        <div class="form-group">
          <label class="form-label">Min Deposit (₹, max 6 digits)</label>
          <input class="form-control tabular-nums" id="catMultInput" type="text" inputmode="numeric" maxlength="6" value="${escapeHtml(String(cat?.minDepositMultiplier ?? 10))}">
        </div>
      </div>
      <div class="form-group">
        <label class="form-label">Status</label>
        <select class="form-control" id="catStatusSelect">
          <option value="active" ${(cat?.status || 'active') === 'active' ? 'selected' : ''}>Active</option>
          <option value="disabled" ${cat?.status === 'disabled' ? 'selected' : ''}>Disabled</option>
        </select>
      </div>
    `,
    confirmLabel: cat ? 'Save Changes' : 'Create Category',
    onConfirm: async (modal) => {
      const name = modal.querySelector('#catNameInput').value.trim();
      if (name.length < 2) {
        showToast('Category name must be at least 2 characters', 'error');
        return false;
      }
      const maxRateRaw = modal.querySelector('#catMaxRateInput').value.trim();
      const minDepRaw = modal.querySelector('#catMultInput').value.trim();
      if (!isValidPrice6(maxRateRaw, { min: 0 }) || !isValidPrice6(minDepRaw, { min: 1 })) {
        showToast('Rates and deposit must be numbers only (max 6 digits, up to 999999).', 'error');
        return false;
      }
      const payload = {
        name,
        description: modal.querySelector('#catDescInput').value.trim(),
        maxDailyRate: Number(maxRateRaw),
        minDepositMultiplier: Number(minDepRaw),
        status: modal.querySelector('#catStatusSelect').value,
        imageUrl: modal.querySelector('#catImgUrlInput').value.trim() || imageUrl || '../assets/images/products/macbook.svg',
      };
      try {
        if (cat) {
          try {
            await apiFetch(`/categories/${cat.id}`, { method: 'PATCH', body: JSON.stringify(payload) });
          } catch {
            // fallback to direct Firestore update if backend rejects new fields
          }
          await syncCategoryFirestore(cat.id, payload);
          showToast('Category updated');
        } else {
          const created = await apiFetch('/categories', { method: 'POST', body: JSON.stringify(payload) });
          if (created?.id) await syncCategoryFirestore(created.id, payload);
          showToast('Category created');
        }
        loadCategories(true);
      } catch (err) {
        showToast(err.message, 'error');
        return false;
      }
    },
  });

  setTimeout(() => {
    bindDigitsOnly(document.getElementById('catMaxRateInput'), 6);
    bindDigitsOnly(document.getElementById('catMultInput'), 6);
    const urlInp = document.getElementById('catImgUrlInput');
    const prevImg = document.getElementById('catImgPreview');
    const nameInp = document.getElementById('catNameInput');
    const namePrev = document.getElementById('catCardPreviewName');
    if (nameInp && namePrev) {
      nameInp.addEventListener('input', () => {
        namePrev.textContent = nameInp.value.trim() || 'Category';
      });
    }
    if (prevImg) {
      prevImg.onclick = () => openDocViewer({ title: cat?.name || 'Category Image', url: prevImg.src });
    }
    if (urlInp && prevImg) {
      urlInp.oninput = () => {
        imageUrl = urlInp.value.trim();
        prevImg.src = imageUrl || '../assets/images/products/macbook.svg';
      };
    }
    async function uploadCroppedCategory(sourceFileOrUrl, fname) {
      const cropped = await openImageCropper({
        source: sourceFileOrUrl,
        mode: 'category',
        title: nameInp?.value.trim() || 'Category',
        subtitle: 'Category tile',
        fileName: fname || 'category.jpg',
      });
      if (!cropped && typeof sourceFileOrUrl === 'string') return;
      const fd = new FormData();
      fd.append('file', cropped || sourceFileOrUrl);
      try {
        const res = await apiFetch('/storage/upload?folder=categories', { method: 'POST', body: fd });
        imageUrl = res.url;
        uploadedPath = res.path || '';
        if (prevImg) prevImg.src = imageUrl;
        if (urlInp) urlInp.value = imageUrl;
        showToast('Category image uploaded');
      } catch (err) {
        showToast(err.message, 'error');
      }
    }
    document.getElementById('cropCatImgBtn')?.addEventListener('click', () => {
      if (!imageUrl) {
        showToast('Upload or paste an image URL first', 'error');
        return;
      }
      uploadCroppedCategory(imageUrl, 'category.jpg');
    });
    const fileInp = document.getElementById('catImgInput');
    if (fileInp) {
      fileInp.onchange = async () => {
        const file = fileInp.files?.[0];
        if (!file) return;
        await uploadCroppedCategory(file, file.name);
        fileInp.value = '';
      };
    }
    const remBtn = document.getElementById('removeCatImgBtn');
    if (remBtn) {
      remBtn.onclick = async () => {
        if (uploadedPath) {
          try {
            await apiFetch(`/storage/file?path=${encodeURIComponent(uploadedPath)}`, { method: 'DELETE' });
          } catch {
            // ignore storage cleanup error
          }
          uploadedPath = '';
        }
        imageUrl = '';
        if (prevImg) prevImg.src = '../assets/images/products/macbook.svg';
        if (urlInp) urlInp.value = '';
        showToast('Category image removed');
      };
    }
  }, 20);
}

function populateCategoryFilterDropdown() {
  const sel = document.getElementById('catFilterSelect');
  if (!sel) return;
  const opts = allCategoriesList
    .map((c) => {
      const inactive = (c.status || 'active') !== 'active' ? ' (Inactive)' : '';
      return `<option value="${escapeHtml(c.id)}">${escapeHtml(c.name)}${inactive}</option>`;
    })
    .join('');
  sel.innerHTML = `<option value="all">All Categories</option>${opts}<option value="other">Other</option>`;
  sel.value = currentCategoryFilter;
}

function renderTable() {
  const tbody = document.getElementById('categoriesTableBody');
  if (!categoriesList.length) {
    tbody.innerHTML = `<tr><td colspan="7" class="empty-state">No categories found.</td></tr>`;
    return;
  }

  tbody.innerHTML = categoriesList
    .map((c) => {
      const enabled = (c.status || 'active') === 'active';
      const count = c.productCount ?? c.count ?? 0;
      return `
        <tr>
          <td>
            <div style="display:flex;align-items:center;gap:10px;">
              <img class="cat-thumb cat-view-img" data-name="${escapeHtml(c.name)}" data-url="${escapeHtml(c.imageUrl || '../assets/images/products/macbook.svg')}" style="cursor:pointer;" loading="lazy" src="${escapeHtml(c.imageUrl || '../assets/images/products/macbook.svg')}" alt="${escapeHtml(c.name)}" onerror="this.src='../assets/images/products/macbook.svg'">
              <div>
                <strong>${escapeHtml(c.name)}</strong>
                <div class="sub-line">${escapeHtml(c.description || c.id)}</div>
              </div>
            </div>
          </td>
          <td class="tabular-nums"><strong>${count}</strong> products</td>
          <td class="tabular-nums">${formatINR(c.maxDailyRate || 0)}/day</td>
          <td class="tabular-nums">${c.minDepositMultiplier != null ? formatINR(c.minDepositMultiplier) : '—'}</td>
          <td>${formatDateIST(c.createdAt)}</td>
          <td>
            <label class="toggle">
              <input type="checkbox" class="cat-status-toggle" data-id="${c.id}" ${enabled ? 'checked' : ''}>
              <span class="toggle-slider"></span>
            </label>
          </td>
          <td style="text-align:right;">
            <button type="button" class="btn btn-outline btn-sm edit-cat-btn" data-id="${c.id}">Edit</button>
            <button type="button" class="btn btn-danger-outline btn-sm del-cat-btn" data-id="${c.id}">Delete</button>
          </td>
        </tr>
      `;
    })
    .join('');

  tbody.querySelectorAll('.cat-view-img').forEach((im) => {
    im.onclick = () => openDocViewer({ title: im.dataset.name, url: im.dataset.url });
  });

  tbody.querySelectorAll('.cat-status-toggle').forEach((tog) => {
    tog.onchange = async () => {
      const status = tog.checked ? 'active' : 'disabled';
      try {
        try {
          await apiFetch(`/categories/${tog.dataset.id}`, {
            method: 'PATCH',
            body: JSON.stringify({ status }),
          });
        } catch {
          // fallback to Firestore
        }
        await syncCategoryFirestore(tog.dataset.id, { status });
        showToast(`Category ${status}`);
        loadCategories(true);
      } catch (err) {
        tog.checked = !tog.checked;
        showToast(err.message, 'error');
      }
    };
  });

  tbody.querySelectorAll('.edit-cat-btn').forEach((btn) => {
    btn.onclick = () => {
      const cat = categoriesList.find((x) => x.id === btn.dataset.id);
      if (cat) openCategoryForm(cat);
    };
  });

  tbody.querySelectorAll('.del-cat-btn').forEach((btn) => {
    btn.onclick = () => {
      const cat = categoriesList.find((x) => x.id === btn.dataset.id);
      if (!cat) return;
      openModal({
        title: `Delete Category — ${cat.name}`,
        bodyHtml: `<p>Are you sure you want to delete <strong>${escapeHtml(cat.name)}</strong>? This is blocked if any products still reference this category.</p>`,
        confirmLabel: 'Delete Category',
        confirmVariant: 'btn-danger-soft',
        onConfirm: async () => {
          try {
            await apiFetch(`/categories/${cat.id}`, { method: 'DELETE' });
            showToast(`Category '${cat.name}' deleted`);
            loadCategories();
          } catch (err) {
            showToast(err.message, 'error');
            return false;
          }
        },
      });
    };
  });
}

async function loadCategories(skipCache = false) {
  try {
    const data = await apiFetch(
      `/categories?search=${encodeURIComponent(currentSearch)}&page=1&limit=50`,
      { skipCache }
    );
    const fetched = [...(data.items || [])];
    // Automatic sorting: active categories first, then alphabetically A–Z
    fetched.sort((a, b) => {
      const aAct = (a.status || 'active') === 'active' ? 0 : 1;
      const bAct = (b.status || 'active') === 'active' ? 0 : 1;
      if (aAct !== bAct) return aAct - bAct;
      return String(a.name || '').localeCompare(String(b.name || ''));
    });

    if (!currentSearch) {
      allCategoriesList = fetched;
    } else if (!allCategoriesList.length) {
      const allRes = await apiFetch('/categories?limit=50', { skipCache });
      allCategoriesList = [...(allRes.items || [])].sort((a, b) =>
        String(a.name || '').localeCompare(String(b.name || ''))
      );
    }
    populateCategoryFilterDropdown();

    let filtered = fetched;
    if (currentCategoryFilter === 'other') {
      filtered = fetched.filter((c) => /other|misc|custom/i.test(String(c.name || '')));
    } else if (currentCategoryFilter !== 'all') {
      filtered = fetched.filter((c) => c.id === currentCategoryFilter);
    }

    const pageSize = DEFAULT_PAGE_SIZE;
    const totalPages = Math.max(1, Math.ceil(filtered.length / pageSize));
    if (currentPage > totalPages) currentPage = totalPages;
    const start = (currentPage - 1) * pageSize;
    categoriesList = filtered.slice(start, start + pageSize);

    document.getElementById('catTotal').textContent = String(allCategoriesList.length);
    document.getElementById('catActive').textContent = String(allCategoriesList.filter((c) => (c.status || 'active') === 'active').length);
    document.getElementById('catDisabled').textContent = String(allCategoriesList.filter((c) => c.status === 'disabled').length);
    document.getElementById('catProducts').textContent = String(allCategoriesList.reduce((acc, c) => acc + (c.productCount || 0), 0));

    renderTable();
    renderPagination(document.getElementById('categoriesFooter'), {
      page: currentPage,
      totalPages,
      total: filtered.length,
      label: 'categories',
      onPageChange: (next) => {
        currentPage = next;
        loadCategories();
      },
    });
  } catch (err) {
    const tbody = document.getElementById('categoriesTableBody');
    if (tbody) {
      tbody.innerHTML = `<tr><td colspan="7" class="empty-state" style="color:var(--status-rejected-text);">${escapeHtml(err.message || 'Failed to load categories.')}</td></tr>`;
    }
    showToast(err.message, 'error');
  }
}

document.getElementById('catFilterSelect')?.addEventListener('change', (e) => {
  currentCategoryFilter = e.target.value;
  currentPage = 1;
  loadCategories();
});

document.getElementById('addCategoryBtn').onclick = () => openCategoryForm(null);
loadCategories();
