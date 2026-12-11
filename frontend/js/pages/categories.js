import { apiFetch, requireAuth } from '../services/api.js';
import { renderSidebar } from '../components/sidebar.js';
import { renderHeader } from '../components/header.js';
import { renderPagination } from '../components/pagination.js';
import { openModal } from '../components/modal.js';
import { showToast } from '../components/toast.js';
import { escapeHtml, formatDateIST, formatINR } from '../utils/format.js';

if (!requireAuth()) throw new Error('Unauthorized');

let currentSearch = '';
let currentPage = 1;
let categoriesList = [];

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

function openCategoryForm(cat = null) {
  let imageUrl = cat?.imageUrl || '../assets/images/products/macbook.svg';
  openModal({
    title: cat ? `Edit Category — ${cat.name}` : 'Add New Category',
    bodyHtml: `
      <div style="display:flex;align-items:center;gap:12px;margin-bottom:12px;">
        <img id="catImgPreview" src="${escapeHtml(imageUrl)}" width="56" height="44" style="border-radius:8px;object-fit:cover;border:1px solid var(--border-subtle);" onerror="this.src='../assets/images/products/macbook.svg'">
        <div>
          <label class="btn btn-outline btn-sm" style="cursor:pointer;">
            Upload Image
            <input type="file" id="catImgInput" accept="image/*" style="display:none;">
          </label>
          <div class="sub-line" style="margin-top:3px;">PNG/JPG/WebP up to 5 MB</div>
        </div>
      </div>
      <div class="form-group">
        <label class="form-label">Category Name *</label>
        <input class="form-control" id="catNameInput" value="${escapeHtml(cat?.name || '')}" placeholder="e.g. Cameras & Lenses" required>
      </div>
      <div style="display:grid;grid-template-columns:1fr 1fr;gap:10px;">
        <div class="form-group">
          <label class="form-label">Max Daily Rate (₹)</label>
          <input class="form-control tabular-nums" id="catMaxRateInput" type="number" min="0" value="${cat?.maxDailyRate ?? 2500}">
        </div>
        <div class="form-group">
          <label class="form-label">Min Deposit Multiplier</label>
          <input class="form-control tabular-nums" id="catMultInput" type="number" min="1" value="${cat?.minDepositMultiplier ?? 10}">
        </div>
      </div>
      <div class="form-group">
        <label class="form-label">KYC Level Required</label>
        <select class="form-control" id="catKycSelect">
          <option value="KYC Level 1" ${cat?.kycLevelRequired === 'KYC Level 1' ? 'selected' : ''}>KYC Level 1</option>
          <option value="KYC Level 2" ${cat?.kycLevelRequired === 'KYC Level 2' ? 'selected' : ''}>KYC Level 2</option>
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
      const payload = {
        name,
        maxDailyRate: Number(modal.querySelector('#catMaxRateInput').value || 0),
        minDepositMultiplier: Number(modal.querySelector('#catMultInput').value || 1),
        kycLevelRequired: modal.querySelector('#catKycSelect').value,
        imageUrl,
      };
      try {
        if (cat) {
          await apiFetch(`/categories/${cat.id}`, { method: 'PATCH', body: JSON.stringify(payload) });
          showToast('Category updated');
        } else {
          await apiFetch('/categories', { method: 'POST', body: JSON.stringify(payload) });
          showToast('Category created');
        }
        loadCategories();
      } catch (err) {
        showToast(err.message, 'error');
        return false;
      }
    },
  });

  setTimeout(() => {
    const fileInp = document.getElementById('catImgInput');
    if (fileInp) {
      fileInp.onchange = async () => {
        const file = fileInp.files?.[0];
        if (!file) return;
        const fd = new FormData();
        fd.append('file', file);
        try {
          const res = await apiFetch('/storage/upload?folder=categories', { method: 'POST', body: fd });
          imageUrl = res.url;
          document.getElementById('catImgPreview').src = imageUrl;
          showToast('Category image uploaded');
        } catch (err) {
          showToast(err.message, 'error');
        }
      };
    }
  }, 20);
}

function renderTable() {
  const tbody = document.getElementById('categoriesTableBody');
  if (!categoriesList.length) {
    tbody.innerHTML = `<tr><td colspan="7" style="text-align:center;color:var(--text-muted);padding:24px;">No categories found.</td></tr>`;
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
              <img class="cat-thumb" src="${escapeHtml(c.imageUrl || '../assets/images/products/macbook.svg')}" alt="${escapeHtml(c.name)}" onerror="this.src='../assets/images/products/macbook.svg'">
              <div>
                <strong>${escapeHtml(c.name)}</strong>
                <div class="sub-line">${escapeHtml(c.id)}</div>
              </div>
            </div>
          </td>
          <td class="tabular-nums"><strong>${count}</strong> products</td>
          <td class="tabular-nums">${formatINR(c.maxDailyRate || 0)}/day</td>
          <td><span class="badge badge-neutral">${escapeHtml(c.kycLevelRequired || 'KYC Level 1')}</span></td>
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

  tbody.querySelectorAll('.cat-status-toggle').forEach((tog) => {
    tog.onchange = async () => {
      const status = tog.checked ? 'active' : 'disabled';
      try {
        await apiFetch(`/categories/${tog.dataset.id}`, {
          method: 'PATCH',
          body: JSON.stringify({ status }),
        });
        showToast(`Category ${status}`);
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

async function loadCategories() {
  try {
    const data = await apiFetch(`/categories?search=${encodeURIComponent(currentSearch)}&page=${currentPage}&limit=10`);
    categoriesList = data.items || [];
    document.getElementById('catTotal').textContent = String(data.total ?? categoriesList.length);
    document.getElementById('catActive').textContent = String(categoriesList.filter((c) => (c.status || 'active') === 'active').length);
    document.getElementById('catDisabled').textContent = String(categoriesList.filter((c) => c.status === 'disabled').length);
    document.getElementById('catProducts').textContent = String(categoriesList.reduce((acc, c) => acc + (c.productCount || 0), 0));

    renderTable();
    renderPagination(document.getElementById('categoriesFooter'), {
      page: data.page || 1,
      totalPages: data.totalPages || 1,
      total: data.total || 0,
      label: 'categories',
      onPageChange: (next) => {
        currentPage = next;
        loadCategories();
      },
    });
  } catch (err) {
    showToast(err.message, 'error');
  }
}

document.getElementById('addCategoryBtn').onclick = () => openCategoryForm(null);
loadCategories();
