import { apiFetch, clearApiCache, getFirebaseAuth } from '../services/api.js';
import { openImageCropper } from '../components/image_cropper.js';
import { openModal } from '../components/modal.js';
import { DEFAULT_PAGE_SIZE, paginateArray, renderPagination } from '../components/pagination.js';
import { showToast } from '../components/toast.js';
import { escapeHtml } from '../utils/format.js';
import { buildCategoryOptionsHtml, fetchActiveCategories } from '../utils/validation.js';

async function syncBannerFirestore(bannerId, payload) {
  const auth = await getFirebaseAuth();
  if (!auth) return;
  const { getFirestore, doc, setDoc } = await import('https://www.gstatic.com/firebasejs/10.14.1/firebase-firestore.js');
  const db = getFirestore(auth.app);
  await setDoc(doc(db, 'banners', bannerId), { ...payload, updatedAt: new Date().toISOString() }, { merge: true });
  clearApiCache();
}

export function mountCmsManagers({ mountId }) {
  const host = document.getElementById(mountId);
  if (!host) return;
  let bannersPage = 1;
  let reviewsPage = 1;
  let cachedBanners = [];
  let cachedReviews = [];

  host.innerHTML = `
    <section class="card" style="margin-top:16px;">
      <div class="card-header">
        <div>
          <h2 class="card-title">Homepage Carousel Banners</h2>
          <div class="card-subtitle">Dynamic banners synced to Flutter dashboard (auto-sorted)</div>
        </div>
        <div style="display:flex;gap:8px;align-items:center;">
          <button type="button" class="btn btn-outline btn-sm" id="cmsRefreshBtn">Refresh</button>
          <button type="button" class="btn btn-dark btn-sm" id="addBannerBtn">+ Banner</button>
        </div>
      </div>
      <div class="table-wrap">
        <table class="data-table">
          <thead>
            <tr>
              <th>Banner</th>
              <th>Category</th>
              <th style="text-align:right;">Action</th>
            </tr>
          </thead>
          <tbody id="bannersTableBody"></tbody>
        </table>
      </div>
      <div class="table-footer" id="bannersFooter"></div>
    </section>

    <section class="card" style="margin-top:16px;">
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
              <th>Review Message</th>
              <th>Rating</th>
              <th>Status</th>
              <th style="text-align:right;">Toggle</th>
            </tr>
          </thead>
          <tbody id="reviewsModBody"></tbody>
        </table>
      </div>
      <div class="table-footer" id="reviewsFooter"></div>
    </section>
  `;

  async function loadAll() {
    await Promise.all([loadBanners(), loadReviews()]);
  }

  function renderBannersTable() {
    const tbody = document.getElementById('bannersTableBody');
    const footer = document.getElementById('bannersFooter');
    if (!cachedBanners.length) {
      tbody.innerHTML = '<tr><td colspan="3" style="color:var(--text-muted);">No carousel banners configured.</td></tr>';
      renderPagination(footer, { page: 1, totalPages: 1, total: 0, label: 'banners', onPageChange: () => {} });
      return;
    }
    const paged = paginateArray(cachedBanners, bannersPage, DEFAULT_PAGE_SIZE);
    bannersPage = paged.page;
    tbody.innerHTML = paged.items.map((b) => `
        <tr>
          <td>
            <div style="display:flex;align-items:center;gap:10px;">
              <img src="${escapeHtml(b.imageUrl || '')}" alt="" width="64" height="36" style="border-radius:8px;object-fit:cover;border:1px solid var(--border-subtle);background:#0B1F5C;" onerror="this.style.visibility='hidden'">
              <div>
                <strong>${escapeHtml(b.title)}</strong>
                <div class="sub-line">${escapeHtml(b.subtitle)}${b.hideTextOverlay ? ' • Clean Image Mode' : ''}</div>
              </div>
            </div>
          </td>
          <td>${escapeHtml(b.targetType ? `${b.targetType}: ${b.targetId || b.targetCategoryName || ''}` : (b.targetCategoryName || b.productId || 'All'))}</td>
          <td style="text-align:right;white-space:nowrap;">
            <button type="button" class="btn btn-outline btn-sm edit-banner-btn" data-id="${escapeHtml(b.id)}">Edit</button>
            <button type="button" class="btn btn-danger-outline btn-sm del-banner-btn" data-id="${escapeHtml(b.id)}">Delete</button>
          </td>
        </tr>
      `).join('');
    tbody.querySelectorAll('.edit-banner-btn').forEach((btn) => {
      btn.onclick = () => {
        const banner = cachedBanners.find((x) => x.id === btn.dataset.id);
        if (banner) openBannerModal(banner);
      };
    });
    tbody.querySelectorAll('.del-banner-btn').forEach((btn) => {
      btn.onclick = async () => {
        await apiFetch(`/admin/banners/${encodeURIComponent(btn.dataset.id)}`, { method: 'DELETE' });
        showToast('Banner deleted.', 'success');
        await loadBanners(true);
      };
    });
    renderPagination(footer, {
      page: paged.page,
      totalPages: paged.totalPages,
      total: paged.total,
      label: 'banners',
      onPageChange: (next) => {
        bannersPage = next;
        renderBannersTable();
      },
    });
  }

  async function loadBanners(force = false) {
    const tbody = document.getElementById('bannersTableBody');
    try {
      const res = await apiFetch('/admin/banners', force ? { noCache: true } : undefined);
      cachedBanners = [...(res.items || [])].sort((a, b) => {
        const aOn = a.active !== false ? 0 : 1;
        const bOn = b.active !== false ? 0 : 1;
        if (aOn !== bOn) return aOn - bOn;
        return String(b.createdAt || '').localeCompare(String(a.createdAt || ''));
      });
      renderBannersTable();
    } catch (err) {
      tbody.innerHTML = `<tr><td colspan="3" style="color:#DC2626;">${escapeHtml(err.message)}</td></tr>`;
    }
  }

  function renderReviewsTable() {
    const tbody = document.getElementById('reviewsModBody');
    const footer = document.getElementById('reviewsFooter');
    if (!cachedReviews.length) {
      tbody.innerHTML = '<tr><td colspan="5" style="color:var(--text-muted);">No reviews submitted yet.</td></tr>';
      renderPagination(footer, { page: 1, totalPages: 1, total: 0, label: 'reviews', onPageChange: () => {} });
      return;
    }
    const paged = paginateArray(cachedReviews, reviewsPage, DEFAULT_PAGE_SIZE);
    reviewsPage = paged.page;
    tbody.innerHTML = paged.items.map((r) => {
        const msg = String(r.comment || '').trim();
        return `
        <tr>
          <td><strong>${escapeHtml(r.productTitle || 'Product')}</strong><div class="sub-line">${escapeHtml(r.reviewerName || '—')}</div></td>
          <td style="max-width:340px;white-space:normal;word-break:break-word;color:${msg ? 'var(--text-primary)' : 'var(--text-muted)'};">${msg ? escapeHtml(msg) : '—'}</td>
          <td class="tabular-nums" style="white-space:nowrap;">${escapeHtml(r.rating)} <span style="color:var(--status-star);">★</span></td>
          <td><span class="badge ${r.status === 'published' ? 'badge-success' : 'badge-neutral'}">${escapeHtml(r.status)}</span></td>
          <td style="text-align:right;">
            <button type="button" class="btn btn-outline btn-sm rev-toggle-btn" data-id="${escapeHtml(r.id)}" data-status="${r.status === 'published' ? 'hidden' : 'published'}">
              ${r.status === 'published' ? 'Hide' : 'Publish'}
            </button>
          </td>
        </tr>
      `;
      }).join('');
    tbody.querySelectorAll('.rev-toggle-btn').forEach((btn) => {
      btn.onclick = async () => {
        await apiFetch(`/admin/reviews/${encodeURIComponent(btn.dataset.id)}`, {
          method: 'PATCH',
          body: JSON.stringify({ status: btn.dataset.status }),
        });
        showToast(`Review marked ${btn.dataset.status}.`, 'success');
        await loadReviews(true);
      };
    });
    renderPagination(footer, {
      page: paged.page,
      totalPages: paged.totalPages,
      total: paged.total,
      label: 'reviews',
      onPageChange: (next) => {
        reviewsPage = next;
        renderReviewsTable();
      },
    });
  }

  async function loadReviews(force = false) {
    const tbody = document.getElementById('reviewsModBody');
    try {
      const res = await apiFetch('/admin/reviews', force ? { noCache: true } : undefined);
      cachedReviews = res.items || [];
      renderReviewsTable();
    } catch (err) {
      tbody.innerHTML = `<tr><td colspan="5" style="color:#DC2626;">${escapeHtml(err.message)}</td></tr>`;
    }
  }

  async function openBannerModal(existing = null) {
    const initialTargetType = existing?.targetType || (existing?.productId ? 'product' : existing?.targetCategoryName ? 'category' : 'sale');
    const initialTargetVal = existing?.targetId || existing?.productId || existing?.targetCategoryName || existing?.targetUrl || '';
    const initialAccent = existing?.accentColorHex || existing?.accentColor || '#391D48';
    const initialHideOverlay = existing ? Boolean(existing.hideTextOverlay) : true;
    const oldImageUrl = existing?.imageUrl || '';
    const activeCats = await fetchActiveCategories();
    const catSelectOpts = buildCategoryOptionsHtml(activeCats, initialTargetVal, {
      valueKey: 'name',
      placeholder: 'Select active category...',
    });

    openModal({
      title: existing ? `Edit Banner — ${existing.title}` : 'Create Carousel Banner',
      confirmLabel: existing ? 'Save Banner' : 'Create Banner',
      bodyHtml: `
        <div class="form-group"><label class="form-label">Title</label><input class="form-control" id="bTitle" value="${escapeHtml(existing?.title || '')}" placeholder="Mega Sale: iPhone"></div>
        <div class="form-group" style="margin-top:8px;"><label class="form-label">Subtitle</label><input class="form-control" id="bSub" value="${escapeHtml(existing?.subtitle || '')}" placeholder="Pro Cameras & Titanium"></div>
        <div class="form-group" style="margin-top:8px;">
          <label class="form-label">Banner Image (Upload &amp; Crop or Paste URL)</label>
          <div style="display:flex;gap:8px;align-items:center;flex-wrap:wrap;margin-bottom:6px;">
            <label class="btn btn-outline btn-sm" style="cursor:pointer;">
              Upload &amp; Crop (16:9)
              <input type="file" id="bImgFile" accept="image/*" style="display:none;">
            </label>
            <button type="button" class="btn btn-outline btn-sm" id="bCropUrlBtn">Crop URL</button>
          </div>
          <input class="form-control" id="bImg" value="${escapeHtml(oldImageUrl)}" placeholder="https://...">
        </div>
        <div style="display:flex;gap:12px;align-items:center;margin-top:8px;flex-wrap:wrap;">
          <label style="display:flex;align-items:center;gap:6px;font-size:12.5px;font-weight:600;cursor:pointer;">
            <input type="checkbox" id="bHideOverlay" ${initialHideOverlay ? 'checked' : ''}>
            Hide text overlay (use when banner image already has text/CTA)
          </label>
          <label style="display:flex;align-items:center;gap:6px;font-size:12.5px;font-weight:600;">
            Accent Hex
            <input class="form-control" id="bAccent" value="${escapeHtml(initialAccent)}" style="width:96px;height:30px;font-size:12px;padding:4px 8px;" placeholder="#391D48">
          </label>
        </div>
        <div style="margin-top:8px;background:#F5F6F8;border:1px solid #ECEEF2;border-radius:16px;padding:10px;">
          <div style="font-size:11px;font-weight:700;color:#1945E6;margin-bottom:6px;">Live In-Card Banner Preview</div>
          <div id="bPrevBox" style="position:relative;aspect-ratio:16/9;border-radius:16px;overflow:hidden;background:${escapeHtml(initialAccent)};">
            <img id="bPrevImg" src="${escapeHtml(oldImageUrl)}" alt="" style="width:100%;height:100%;object-fit:contain;display:${oldImageUrl ? 'block' : 'none'};">
            <div id="bPrevOverlay" style="position:absolute;inset:0;background:linear-gradient(90deg,rgba(4,16,52,0.82) 0%,rgba(4,16,52,0.22) 70%);display:${initialHideOverlay ? 'none' : 'flex'};flex-direction:column;justify-content:center;padding:14px;">
              <div id="bPrevTitle" style="color:#fff;font-weight:800;font-size:15px;">${escapeHtml(existing?.title || 'Mega Sale')}</div>
              <div id="bPrevSub" style="color:rgba(255,255,255,0.88);font-size:11.5px;margin-top:3px;">${escapeHtml(existing?.subtitle || 'Tap to explore')}</div>
            </div>
          </div>
        </div>
        <div class="form-group" style="margin-top:8px;"><label class="form-label">Target Type</label>
          <select class="form-control" id="bTargetType">
            <option value="sale" ${initialTargetType === 'sale' ? 'selected' : ''}>Sale</option>
            <option value="product" ${initialTargetType === 'product' ? 'selected' : ''}>Product</option>
            <option value="category" ${initialTargetType === 'category' ? 'selected' : ''}>Category</option>
            <option value="external" ${initialTargetType === 'external' ? 'selected' : ''}>External Link</option>
          </select>
        </div>
        <div class="form-group" id="bTargetCatWrap" style="margin-top:8px;display:${initialTargetType === 'category' ? 'block' : 'none'};">
          <label class="form-label" for="bTargetCatSelect">Target Category (Active Only)</label>
          <select class="form-control" id="bTargetCatSelect">${catSelectOpts}</select>
        </div>
        <div class="form-group" id="bTargetIdWrap" style="margin-top:8px;display:${initialTargetType === 'category' ? 'none' : 'block'};"><label class="form-label">Target ID / URL</label><input class="form-control" id="bTargetId" value="${escapeHtml(initialTargetVal)}" placeholder="flashSale or seed_gaming_devices_01 or https://..."></div>
      `,
      onConfirm: async (modal) => {
        const title = modal.querySelector('#bTitle').value.trim();
        const imageUrl = modal.querySelector('#bImg').value.trim();
        const targetType = modal.querySelector('#bTargetType').value;
        const targetVal = targetType === 'category'
          ? (modal.querySelector('#bTargetCatSelect')?.value || '').trim()
          : modal.querySelector('#bTargetId').value.trim();
        const hideTextOverlay = Boolean(modal.querySelector('#bHideOverlay')?.checked);
        const accentColorHex = modal.querySelector('#bAccent')?.value.trim() || '#391D48';
        if (!title || !imageUrl) {
          showToast('Title and Image link are required.', 'error');
          return false;
        }
        if (targetType === 'category' && !targetVal) {
          showToast('Please select an active category.', 'error');
          return false;
        }
        const payload = {
          title,
          subtitle: modal.querySelector('#bSub').value.trim(),
          ctaLabel: existing?.ctaLabel || 'Shop Now',
          imageUrl,
          previousImageUrl: oldImageUrl && oldImageUrl !== imageUrl ? oldImageUrl : (existing?.previousImageUrl || null),
          targetType,
          targetId: targetType === 'external' ? null : (targetVal || null),
          targetUrl: targetType === 'external' ? (targetVal || null) : null,
          targetCategoryName: targetType === 'category' ? (targetVal || null) : null,
          productId: targetType === 'product' ? (targetVal || null) : null,
          accentColorHex,
          hideTextOverlay,
          active: existing ? existing.active !== false : true,
        };
        if (existing?.id) {
          try {
            await apiFetch(`/admin/banners/${encodeURIComponent(existing.id)}`, {
              method: 'PATCH',
              body: JSON.stringify(payload),
            });
          } catch {
            // direct Firestore merge below keeps fields updated
          }
          await syncBannerFirestore(existing.id, payload);
          showToast('Banner updated!', 'success');
        } else {
          const created = await apiFetch('/admin/banners', {
            method: 'POST',
            body: JSON.stringify(payload),
          });
          if (created?.id) {
            await syncBannerFirestore(created.id, {
              hideTextOverlay,
              accentColorHex,
            });
          }
          showToast('Banner created!', 'success');
        }
        await loadBanners(true);
        return true;
      },
    });
    setTimeout(() => {
      const bTitle = document.getElementById('bTitle');
      const bSub = document.getElementById('bSub');
      const bImg = document.getElementById('bImg');
      const bHide = document.getElementById('bHideOverlay');
      const bAccent = document.getElementById('bAccent');
      const bPrevBox = document.getElementById('bPrevBox');
      const bPrevOverlay = document.getElementById('bPrevOverlay');
      const bPrevTitle = document.getElementById('bPrevTitle');
      const bPrevSub = document.getElementById('bPrevSub');
      const bPrevImg = document.getElementById('bPrevImg');
      const syncBannerPrev = () => {
        if (bPrevTitle) bPrevTitle.textContent = bTitle?.value.trim() || 'Mega Sale';
        if (bPrevSub) bPrevSub.textContent = bSub?.value.trim() || 'Tap to explore';
        if (bPrevOverlay) bPrevOverlay.style.display = bHide?.checked ? 'none' : 'flex';
        if (bPrevBox && bAccent?.value.trim()) bPrevBox.style.background = bAccent.value.trim();
        const url = bImg?.value.trim() || '';
        if (bPrevImg) {
          bPrevImg.style.display = url ? 'block' : 'none';
          if (url) bPrevImg.src = url;
        }
      };
      bTitle?.addEventListener('input', syncBannerPrev);
      bSub?.addEventListener('input', syncBannerPrev);
      bImg?.addEventListener('input', syncBannerPrev);
      bHide?.addEventListener('change', syncBannerPrev);
      bAccent?.addEventListener('input', syncBannerPrev);
      document.getElementById('bTargetType')?.addEventListener('change', (ev) => {
        const isCat = ev.target.value === 'category';
        const cw = document.getElementById('bTargetCatWrap');
        const iw = document.getElementById('bTargetIdWrap');
        if (cw) cw.style.display = isCat ? 'block' : 'none';
        if (iw) iw.style.display = isCat ? 'none' : 'block';
      });
      async function cropAndUploadBanner(src, fname) {
        const cropped = await openImageCropper({
          source: src,
          mode: 'banner',
          title: bTitle?.value.trim() || 'Mega Sale',
          subtitle: bSub?.value.trim() || 'Tap to explore',
          fileName: fname || 'banner.jpg',
        });
        if (!cropped && typeof src === 'string') return;
        const fd = new FormData();
        fd.append('file', cropped || src);
        try {
          const res = await apiFetch('/storage/upload?folder=banners', { method: 'POST', body: fd });
          if (bImg) bImg.value = res.url;
          syncBannerPrev();
          showToast('Banner image uploaded!', 'success');
        } catch (err) {
          showToast(err.message, 'error');
        }
      }
      document.getElementById('bImgFile')?.addEventListener('change', async (e) => {
        const file = e.target.files?.[0];
        if (!file) return;
        await cropAndUploadBanner(file, file.name);
        e.target.value = '';
      });
      document.getElementById('bCropUrlBtn')?.addEventListener('click', () => {
        const u = bImg?.value.trim();
        if (!u) {
          showToast('Enter an Image link first.', 'error');
          return;
        }
        cropAndUploadBanner(u, 'banner.jpg');
      });
    }, 20);
  }

  document.getElementById('addBannerBtn').onclick = () => openBannerModal(null);

  document.getElementById('cmsRefreshBtn').onclick = loadAll;
  loadAll();
}
