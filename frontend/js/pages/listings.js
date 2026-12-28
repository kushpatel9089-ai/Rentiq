import { apiFetch, clearApiCache, getFirebaseAuth, requireAuth } from '../services/api.js';
import { renderSidebar } from '../components/sidebar.js';
import { renderHeader } from '../components/header.js';
import { DEFAULT_PAGE_SIZE, renderPagination } from '../components/pagination.js';
import { renderStatusBadge } from '../components/badge.js';
import { openDocViewer } from '../components/doc-viewer.js';
import { openModal } from '../components/modal.js';
import { showToast } from '../components/toast.js';
import { escapeHtml, formatINR } from '../utils/format.js';
import { bindDigitsOnly, isValidPrice6 } from '../utils/validation.js';

if (!requireAuth()) throw new Error('Unauthorized');

const _listParams = new URLSearchParams(window.location.search);
const _allowedListStatuses = new Set(['all', 'pending_review', 'live']);
let currentCategory = _listParams.get('category') || 'all';
let currentStatus = _allowedListStatuses.has(_listParams.get('status')) ? _listParams.get('status') : 'all';
let currentSearch = '';
let currentPage = 1;
const PAGE_LIMIT = DEFAULT_PAGE_SIZE;
let productsList = [];
let categoriesList = [];
let currentHero = {
  title: 'Rent Premium Products',
  subtitle: 'On Rent. For Your Needs.',
  imageUrl: '',
};
const DEFAULT_HERO_IMG = '../assets/images/products/hero-camera.svg';
const selectedIds = new Set();

function applyHeroPreview(hero = {}) {
  currentHero = {
    title: String(hero.title ?? currentHero.title ?? 'Rent Premium Products').trim() || 'Rent Premium Products',
    subtitle: String(hero.subtitle ?? currentHero.subtitle ?? 'On Rent. For Your Needs.').trim() || 'On Rent. For Your Needs.',
    imageUrl: String(hero.imageUrl ?? '').trim(),
  };
  const titleEl = document.getElementById('heroTitlePreview');
  const subEl = document.getElementById('heroSubPreview');
  const imgEl = document.getElementById('heroImgPreview');
  if (titleEl) titleEl.textContent = currentHero.title;
  if (subEl) subEl.textContent = currentHero.subtitle;
  if (imgEl) {
    imgEl.src = currentHero.imageUrl || DEFAULT_HERO_IMG;
    imgEl.onerror = () => { imgEl.src = DEFAULT_HERO_IMG; };
  }
}

renderSidebar('listings');
if (currentStatus !== 'all') {
  document.querySelectorAll('#statusFilterTabs .pill-tab').forEach((b) => {
    b.classList.toggle('active', b.dataset.status === currentStatus);
  });
}
renderHeader({
  breadcrumb: '04 Listings, Catalog & Pricing Control',
  title: 'Listings & Catalog Moderation',
  searchPlaceholder: 'Search product, SKU, provider, category...',
  actionsHtml: `
    <button type="button" class="btn btn-outline" id="manageCatsBtn">⚙ Manage Categories</button>
  `,
  onSearch: (q) => {
    currentSearch = q;
    currentPage = 1;
    loadProducts();
  },
});

async function syncListingFirestore(productId, payload) {
  const auth = await getFirebaseAuth();
  if (!auth) return;
  const { getFirestore, doc, setDoc } = await import('https://www.gstatic.com/firebasejs/10.14.1/firebase-firestore.js');
  const db = getFirestore(auth.app);
  await setDoc(doc(db, 'products', productId), { ...payload, updatedAt: new Date().toISOString() }, { merge: true });
  clearApiCache();
}

function renderCategoryPills() {
  const host = document.getElementById('categoryPills');
  const totalCount = categoriesList.reduce((acc, c) => acc + (Number(c.count) || 0), 0);
  const allBtn = `<button type="button" class="pill-tab cat-pill ${currentCategory === 'all' ? 'active' : ''}" data-cat="all">All (${totalCount.toLocaleString('en-IN')})</button>`;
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
      currentPage = 1;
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
      let statusHtml = renderStatusBadge(p.status);
      let rightControls = `
        <div style="display:flex;gap:6px;">
          <button type="button" class="btn btn-outline btn-sm review-btn" data-id="${p.id}">Inspect</button>
          <button type="button" class="btn btn-outline btn-sm edit-rate-btn" data-id="${p.id}">Edit Rate</button>
          <button type="button" class="btn btn-outline btn-sm unlist-btn" data-id="${p.id}">Unlist</button>
        </div>
      `;

      if (p.status === 'pending_review') {
        rightControls = `
          <div style="display:flex;gap:6px;">
            <button type="button" class="btn btn-outline btn-sm review-btn" data-id="${p.id}">Gallery</button>
            <button type="button" class="btn btn-dark btn-sm approve-btn" data-id="${p.id}">Approve</button>
            <button type="button" class="btn btn-outline btn-sm reject-btn" data-id="${p.id}">Reject</button>
          </div>
        `;
      } else if (p.status === 'flagged') {
        statusHtml = `<span class="badge badge-neutral">Under Review</span>`;
        rightControls = `
          <div style="display:flex;gap:6px;">
            <button type="button" class="btn btn-dark btn-sm review-btn" data-id="${p.id}">Inspect</button>
            <button type="button" class="btn btn-outline btn-sm reject-btn" data-id="${p.id}">Takedown</button>
          </div>
        `;
      }

      const primaryImg = (p.images && p.images[0]) || p.imageUrl || '../assets/images/products/macbook.svg';
      return `
        <article class="product-card">
          <div class="product-thumb-row">
            <img class="product-thumb review-btn" data-id="${p.id}" loading="lazy" style="cursor:pointer;" src="${escapeHtml(primaryImg)}" alt="${escapeHtml(p.title)}" onerror="this.src='../assets/images/products/macbook.svg'">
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

  grid.querySelectorAll('.edit-rate-btn').forEach((btn) => {
    btn.onclick = () => {
      const prod = productsList.find((x) => x.id === btn.dataset.id);
      openModal({
        title: `Edit Rate — ${prod.title}`,
        bodyHtml: `
          <div class="form-group"><label class="form-label">Price / Day (₹, max 6 digits)</label><input class="form-control tabular-nums" id="rateDay" type="text" inputmode="numeric" maxlength="6" value="${escapeHtml(String(prod.pricePerDay ?? 0))}"></div>
          <div class="form-group"><label class="form-label">Security Deposit (₹, max 6 digits)</label><input class="form-control tabular-nums" id="rateDep" type="text" inputmode="numeric" maxlength="6" value="${escapeHtml(String(prod.depositAmount ?? 0))}"></div>
        `,
        confirmLabel: 'Save Rate',
        onConfirm: async (modal) => {
          const dayRaw = modal.querySelector('#rateDay').value.trim();
          const depRaw = modal.querySelector('#rateDep').value.trim();
          if (!isValidPrice6(dayRaw, { min: 1 }) || !isValidPrice6(depRaw, { min: 0 })) {
            showToast('Prices must be numbers only (max 6 digits, up to 999999).', 'error');
            return false;
          }
          const patch = {
            pricePerDay: Number(dayRaw),
            depositAmount: Number(depRaw),
          };
          try {
            await apiFetch(`/products/${prod.id}`, { method: 'PATCH', body: JSON.stringify(patch) });
          } catch { /* fallback */ }
          await syncListingFirestore(prod.id, patch);
          showToast('Pricing updated');
          loadProducts(true);
        },
      });
      setTimeout(() => {
        bindDigitsOnly(document.getElementById('rateDay'), 6);
        bindDigitsOnly(document.getElementById('rateDep'), 6);
      }, 20);
    };
  });

  grid.querySelectorAll('.approve-btn').forEach((btn) => {
    btn.onclick = async () => {
      btn.disabled = true;
      try {
        await apiFetch(`/admin/products/${encodeURIComponent(btn.dataset.id)}/approve`, {
          method: 'PATCH',
          body: JSON.stringify({ approved: true, flagReason: '' }),
        });
        clearApiCache();
        showToast('Listing approved & published');
        await loadProducts(true);
      } catch (err) {
        showToast(err.message, 'error');
        btn.disabled = false;
      }
    };
  });

  grid.querySelectorAll('.review-btn').forEach((btn) => {
    btn.onclick = () => {
      const prod = productsList.find((x) => x.id === btn.dataset.id);
      if (!prod) return;
      const imgs = [...(prod.images?.length ? prod.images : [prod.imageUrl || '../assets/images/products/macbook.svg'])];
      openModal({
        title: `Inspect Listing — ${prod.title}`,
        bodyHtml: `
          <div style="display:flex;gap:8px;flex-wrap:wrap;margin-bottom:10px;" id="modGalleryBox"></div>
          <div style="display:flex;gap:8px;align-items:center;margin-bottom:12px;">
            <input class="form-control" id="modImgUrlAdd" placeholder="Paste image URL (https://...)" style="flex:1;height:32px;font-size:12px;">
            <button type="button" class="btn btn-outline btn-sm" id="modAddUrlBtn">Add URL</button>
          </div>
          <div style="background:var(--bg-page);border-radius:10px;padding:10px 12px;margin-bottom:12px;font-size:12px;display:flex;flex-direction:column;gap:4px;">
            <div><strong>Status:</strong> ${renderStatusBadge(prod.status)} &nbsp; <strong>SKU:</strong> ${escapeHtml(prod.sku || '—')}</div>
            <div><strong>Provider:</strong> ${escapeHtml(prod.providerName || 'Provider')}${prod.providerEmail ? ` (${escapeHtml(prod.providerEmail)})` : ''}${prod.providerPhone ? ` • ${escapeHtml(prod.providerPhone)}` : ''}</div>
            <div><strong>Pricing:</strong> ${formatINR(prod.pricePerDay)}/day${prod.pricePerWeek ? ` • ${formatINR(prod.pricePerWeek)}/wk` : ''}${prod.pricePerMonth ? ` • ${formatINR(prod.pricePerMonth)}/mo` : ''} • <strong>Deposit:</strong> ${formatINR(prod.depositAmount)}</div>
            ${prod.description ? `<div style="margin-top:4px;color:var(--text-secondary);"><strong>Description:</strong> ${escapeHtml(prod.description)}</div>` : ''}
          </div>
          <div class="form-group">
            <label class="form-label">Moderation Note / Rejection Reason (required if rejecting)</label>
            <input class="form-control" id="modReasonInput" value="${escapeHtml(prod.flagReason || '')}" placeholder="e.g. Unclear product images or incorrect pricing">
          </div>
          <div style="display:flex;justify-content:flex-end;margin-top:4px;">
            <button type="button" class="btn btn-danger-outline btn-sm" id="modRejectInsideBtn">Reject Listing</button>
          </div>
        `,
        confirmLabel: 'Approve & Publish',
        onConfirm: async (modal) => {
          try {
            const flagReason = modal.querySelector('#modReasonInput').value.trim();
            await apiFetch(`/products/${encodeURIComponent(prod.id)}`, {
              method: 'PATCH',
              body: JSON.stringify({
                images: imgs,
                imageUrl: imgs[0] || '../assets/images/products/macbook.svg',
              }),
            });
            await apiFetch(`/admin/products/${encodeURIComponent(prod.id)}/approve`, {
              method: 'PATCH',
              body: JSON.stringify({ approved: true, flagReason }),
            });
            clearApiCache();
            showToast('Listing approved & published');
            await loadProducts(true);
            return true;
          } catch (err) {
            showToast(err.message, 'error');
            return false;
          }
        },
      });

      const renderModGallery = () => {
        const box = document.getElementById('modGalleryBox');
        if (!box) return;
        box.innerHTML = imgs.map((u, idx) => `
          <div style="position:relative;width:92px;height:70px;border-radius:8px;overflow:hidden;border:1px solid var(--border-subtle);">
            <img src="${escapeHtml(u)}" class="mod-zoom-img" data-url="${escapeHtml(u)}" style="width:100%;height:100%;object-fit:cover;cursor:pointer;" onerror="this.src='../assets/images/products/macbook.svg'">
            <button type="button" class="mod-rm-img" data-idx="${idx}" style="position:absolute;top:2px;right:2px;width:18px;height:18px;border-radius:50%;background:rgba(17,24,39,0.8);color:#fff;font-size:10px;">×</button>
          </div>
        `).join('');
        box.querySelectorAll('.mod-zoom-img').forEach((im) => {
          im.onclick = () => openDocViewer({ title: prod.title, url: im.dataset.url });
        });
        box.querySelectorAll('.mod-rm-img').forEach((rb) => {
          rb.onclick = () => {
            imgs.splice(Number(rb.dataset.idx), 1);
            renderModGallery();
          };
        });
      };

      setTimeout(() => {
        renderModGallery();
        const addBtn = document.getElementById('modAddUrlBtn');
        const addInp = document.getElementById('modImgUrlAdd');
        if (addBtn && addInp) {
          addBtn.onclick = () => {
            const u = addInp.value.trim();
            if (!u) return;
            imgs.push(u);
            addInp.value = '';
            renderModGallery();
          };
        }
        const rejInside = document.getElementById('modRejectInsideBtn');
        if (rejInside) {
          rejInside.onclick = async () => {
            const reason = (document.getElementById('modReasonInput')?.value || '').trim();
            if (!reason) {
              showToast('Please enter a rejection reason first.', 'error');
              return;
            }
            rejInside.disabled = true;
            try {
              await apiFetch(`/admin/products/${encodeURIComponent(prod.id)}/approve`, {
                method: 'PATCH',
                body: JSON.stringify({ approved: false, flagReason: reason }),
              });
              clearApiCache();
              showToast('Listing rejected');
              const gm = document.getElementById('globalModal');
              if (gm) {
                gm.classList.remove('open');
                window.dispatchEvent(new CustomEvent('rentiq:modal-closed'));
              }
              await loadProducts(true);
            } catch (err) {
              showToast(err.message, 'error');
              rejInside.disabled = false;
            }
          };
        }
      }, 20);
    };
  });

  grid.querySelectorAll('.unlist-btn, .reject-btn').forEach((btn) => {
    btn.onclick = () => {
      const prod = productsList.find((x) => x.id === btn.dataset.id);
      openModal({
        title: `Reject / Takedown — ${prod?.title || btn.dataset.id}`,
        bodyHtml: `
          <div class="form-group">
            <label class="form-label">Reason *</label>
            <input class="form-control" id="rejListingReason" placeholder="e.g. Policy violation or poor quality photos" required>
          </div>
        `,
        confirmLabel: 'Reject / Takedown',
        confirmVariant: 'btn-danger-soft',
        onConfirm: async (modal) => {
          const reason = modal.querySelector('#rejListingReason').value.trim();
          if (!reason) {
            showToast('Please enter a rejection reason.', 'error');
            return false;
          }
          try {
            await apiFetch(`/admin/products/${encodeURIComponent(btn.dataset.id)}/approve`, {
              method: 'PATCH',
              body: JSON.stringify({ approved: false, flagReason: reason }),
            });
            clearApiCache();
            showToast('Listing rejected & provider notified');
            await loadProducts(true);
            return true;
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
    const [data, settingsData] = await Promise.all([
      apiFetch(
        `/products?category=${encodeURIComponent(currentCategory)}&status=${currentStatus}&search=${encodeURIComponent(currentSearch)}&page=${currentPage}&limit=${PAGE_LIMIT}`,
        { skipCache }
      ),
      apiFetch('/settings', { skipCache }),
    ]);
    const totalPages = Math.max(1, Number(data.totalPages || 1));
    if (currentPage > totalPages) {
      currentPage = totalPages;
      return loadProducts(skipCache);
    }
    productsList = data.items || [];
    categoriesList = data.categories || [];
    const selectAllEl = document.getElementById('selectAllProducts');
    if (selectAllEl) {
      selectAllEl.checked = productsList.length > 0 && productsList.every((p) => selectedIds.has(p.id));
    }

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
          <div style="font-size:11.5px;color:var(--text-secondary);">Max ${formatINR(c.maxDailyRate || 2500)}/day • Min Deposit ${c.minDepositMultiplier || 10}</div>
        </div>
      `).join('');
    }

    // Dynamic hero banner & toggle
    const hero = settingsData?.settings?.heroBanner || {};
    applyHeroPreview({
      title: hero.title || 'Rent Premium Products',
      subtitle: hero.subtitle || 'On Rent. For Your Needs.',
      imageUrl: hero.imageUrl || '',
    });
    const autoHide = settingsData?.settings?.platformControls?.autoHideBelowRating;
    if (autoHide != null) document.getElementById('autoHideToggle').checked = !!autoHide;

    renderCategoryPills();
    renderProducts();
    renderPagination(document.getElementById('listingsFooter'), {
      page: data.page || 1,
      totalPages,
      total: data.total || 0,
      label: 'listings',
      onPageChange: (next) => {
        currentPage = next;
        loadProducts();
        document.querySelector('.toolbar-row')?.scrollIntoView({ behavior: 'smooth', block: 'start' });
      },
    });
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
  currentPage = 1;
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
  const ids = Array.from(selectedIds);
  const newStatus = action === 'approve' ? 'live' : 'taken_down';
  try {
    await apiFetch('/products/bulk-action', {
      method: 'POST',
      body: JSON.stringify({ productIds: ids, action }),
    });
  } catch { /* fallback */ }
  await Promise.all(ids.map((id) => syncListingFirestore(id, { status: newStatus })));
  selectedIds.clear();
  showToast(`Bulk ${action} completed`);
  loadProducts(true);
}

document.getElementById('approveSelectedBtn').onclick = () => runBulk('approve');
document.getElementById('removeSelectedBtn').onclick = () => runBulk('remove');

document.getElementById('manageCatsBtn').onclick = () => {
  openModal({
    title: 'Add New Category',
    bodyHtml: `
      <div class="form-group"><label class="form-label">Category Name</label><input class="form-control" id="cName" placeholder="e.g. Drones"></div>
      <div class="form-group"><label class="form-label">Max Daily Rate (₹, max 6 digits)</label><input class="form-control tabular-nums" id="cRate" type="text" inputmode="numeric" maxlength="6" value="3500"></div>
    `,
    confirmLabel: 'Create Category',
    onConfirm: async (modal) => {
      const name = modal.querySelector('#cName').value.trim();
      const rateRaw = modal.querySelector('#cRate').value.trim();
      if (name.length < 2) {
        showToast('Category name must be at least 2 characters.', 'error');
        return false;
      }
      if (!isValidPrice6(rateRaw, { min: 0 })) {
        showToast('Max daily rate must be numbers only (max 6 digits, up to 999999).', 'error');
        return false;
      }
      await apiFetch('/categories', {
        method: 'POST',
        body: JSON.stringify({
          name,
          maxDailyRate: Number(rateRaw),
        }),
      });
      showToast('Category added');
      loadProducts();
    },
  });
  setTimeout(() => bindDigitsOnly(document.getElementById('cRate'), 6), 20);
};

document.getElementById('updateBannerBtn').onclick = () => {
  let pendingImgUrl = currentHero.imageUrl || '';
  let uploadingBanner = false;

  openModal({
    title: 'Update Homepage Hero Banner',
    bodyHtml: `
      <div class="form-group">
        <label class="form-label">Banner Title *</label>
        <input class="form-control" id="hTitle" value="${escapeHtml(currentHero.title)}" required>
      </div>
      <div class="form-group">
        <label class="form-label">Subtitle *</label>
        <input class="form-control" id="hSub" value="${escapeHtml(currentHero.subtitle)}" required>
      </div>
      <div class="form-group">
        <label class="form-label">Banner Image URL (optional)</label>
        <input class="form-control" id="hImgUrl" value="${escapeHtml(currentHero.imageUrl || '')}" placeholder="https://...">
        <div style="display:flex;align-items:center;gap:10px;margin-top:8px;">
          <img id="hImgPreviewModal" src="${escapeHtml(currentHero.imageUrl || DEFAULT_HERO_IMG)}" alt="Preview" width="84" height="52" style="border-radius:8px;object-fit:cover;border:1px solid var(--border-subtle);">
          <label class="btn btn-outline btn-sm" style="cursor:pointer;">
            Upload Image
            <input type="file" id="hImgFile" accept="image/*" style="display:none;">
          </label>
          <span class="sub-line" id="hImgHint">JPG/PNG/WebP</span>
        </div>
      </div>
    `,
    confirmLabel: 'Publish Banner',
    onConfirm: async (modal) => {
      if (uploadingBanner) {
        showToast('Please wait for banner image upload to finish', 'error');
        return false;
      }
      const title = modal.querySelector('#hTitle').value.trim();
      const subtitle = modal.querySelector('#hSub').value.trim();
      const typedUrl = modal.querySelector('#hImgUrl').value.trim();
      const imageUrl = typedUrl || pendingImgUrl;
      if (!title || !subtitle) {
        showToast('Banner Title and Subtitle are required', 'error');
        return false;
      }
      try {
        await apiFetch('/settings/controls', {
          method: 'PATCH',
          body: JSON.stringify({ heroBanner: { title, subtitle, imageUrl } }),
        });
        applyHeroPreview({ title, subtitle, imageUrl });
        clearApiCache();
        showToast('Homepage hero banner updated & synced');
        return true;
      } catch (err) {
        showToast(err.message || 'Failed to update hero banner', 'error');
        return false;
      }
    },
  });

  setTimeout(() => {
    const urlInp = document.getElementById('hImgUrl');
    const preview = document.getElementById('hImgPreviewModal');
    const fileInp = document.getElementById('hImgFile');
    const hint = document.getElementById('hImgHint');
    if (urlInp && preview) {
      urlInp.oninput = () => {
        const val = urlInp.value.trim();
        preview.src = val || DEFAULT_HERO_IMG;
      };
    }
    if (fileInp) {
      fileInp.onchange = async () => {
        const file = fileInp.files?.[0];
        if (!file) return;
        uploadingBanner = true;
        if (hint) hint.textContent = 'Uploading...';
        try {
          const fd = new FormData();
          fd.append('file', file);
          const res = await apiFetch('/storage/upload?folder=banners', { method: 'POST', body: fd });
          pendingImgUrl = res.url || '';
          if (urlInp) urlInp.value = pendingImgUrl;
          if (preview && pendingImgUrl) preview.src = pendingImgUrl;
          if (hint) hint.textContent = 'Uploaded';
          showToast('Banner image uploaded');
        } catch (err) {
          if (hint) hint.textContent = 'Upload failed';
          showToast(err.message || 'Banner upload failed', 'error');
        } finally {
          uploadingBanner = false;
        }
      };
    }
  }, 20);
};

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
