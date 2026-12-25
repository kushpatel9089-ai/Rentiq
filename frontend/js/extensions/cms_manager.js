import { apiFetch } from '../services/api.js';
import { openImageCropper } from '../components/image_cropper.js';
import { openModal } from '../components/modal.js';
import { showToast } from '../components/toast.js';
import { escapeHtml } from '../utils/format.js';

export function mountCmsManagers({ mountId }) {
  const host = document.getElementById(mountId);
  if (!host) return;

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
              <th>Rating</th>
              <th>Status</th>
              <th style="text-align:right;">Toggle</th>
            </tr>
          </thead>
          <tbody id="reviewsModBody"></tbody>
        </table>
      </div>
    </section>
  `;

  async function loadAll() {
    await Promise.all([loadBanners(), loadReviews()]);
  }

  async function loadBanners(force = false) {
    const tbody = document.getElementById('bannersTableBody');
    try {
      const res = await apiFetch('/admin/banners', force ? { noCache: true } : undefined);
      const items = [...(res.items || [])].sort((a, b) => {
        const aOn = a.active !== false ? 0 : 1;
        const bOn = b.active !== false ? 0 : 1;
        if (aOn !== bOn) return aOn - bOn;
        return String(b.createdAt || '').localeCompare(String(a.createdAt || ''));
      });
      if (!items.length) {
        tbody.innerHTML = '<tr><td colspan="3" style="color:var(--text-muted);">No carousel banners configured.</td></tr>';
        return;
      }
      tbody.innerHTML = items.map((b) => `
        <tr>
          <td><strong>${escapeHtml(b.title)}</strong><div class="sub-line">${escapeHtml(b.subtitle)}</div></td>
          <td>${escapeHtml(b.targetCategoryName || 'All')}</td>
          <td style="text-align:right;">
            <button type="button" class="btn btn-outline btn-sm del-banner-btn" data-id="${escapeHtml(b.id)}">Delete</button>
          </td>
        </tr>
      `).join('');
      tbody.querySelectorAll('.del-banner-btn').forEach((btn) => {
        btn.onclick = async () => {
          await apiFetch(`/admin/banners/${encodeURIComponent(btn.dataset.id)}`, { method: 'DELETE' });
          showToast('Banner deleted.', 'success');
          await loadBanners(true);
        };
      });
    } catch (err) {
      tbody.innerHTML = `<tr><td colspan="3" style="color:#DC2626;">${escapeHtml(err.message)}</td></tr>`;
    }
  }

  async function loadReviews(force = false) {
    const tbody = document.getElementById('reviewsModBody');
    try {
      const res = await apiFetch('/admin/reviews', force ? { noCache: true } : undefined);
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
        <div class="form-group" style="margin-top:8px;">
          <label class="form-label">Banner Image (Upload &amp; Crop or Paste URL)</label>
          <div style="display:flex;gap:8px;align-items:center;flex-wrap:wrap;margin-bottom:6px;">
            <label class="btn btn-outline btn-sm" style="cursor:pointer;">
              Upload &amp; Crop (16:9)
              <input type="file" id="bImgFile" accept="image/*" style="display:none;">
            </label>
            <button type="button" class="btn btn-outline btn-sm" id="bCropUrlBtn">Crop URL</button>
          </div>
          <input class="form-control" id="bImg" placeholder="https://...">
        </div>
        <div style="margin-top:8px;background:#F5F6F8;border:1px solid #ECEEF2;border-radius:16px;padding:10px;">
          <div style="font-size:11px;font-weight:700;color:#1945E6;margin-bottom:6px;">Live In-Card Banner Preview</div>
          <div style="position:relative;aspect-ratio:16/7;border-radius:16px;overflow:hidden;background:#0B1F5C;">
            <img id="bPrevImg" src="" alt="" style="width:100%;height:100%;object-fit:cover;display:none;">
            <div style="position:absolute;inset:0;background:linear-gradient(90deg,rgba(4,16,52,0.82) 0%,rgba(4,16,52,0.22) 70%);display:flex;flex-direction:column;justify-content:center;padding:14px;">
              <div id="bPrevTitle" style="color:#fff;font-weight:800;font-size:15px;">Rent Flagship Gear Today</div>
              <div id="bPrevSub" style="color:rgba(255,255,255,0.88);font-size:11.5px;margin-top:3px;">Starting ₹399/day</div>
            </div>
          </div>
        </div>
        <div class="form-group" style="margin-top:8px;"><label class="form-label">Target Type</label>
          <select class="form-control" id="bTargetType">
            <option value="category">Category</option>
            <option value="product">Product</option>
            <option value="sale">Sale</option>
            <option value="external">External Link</option>
          </select>
        </div>
        <div class="form-group" style="margin-top:8px;"><label class="form-label">Target ID / Category Name / URL</label><input class="form-control" id="bTargetId" placeholder="Cameras or PRD-SONY-A7IV or https://..."></div>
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
            active: true,
          }),
        });
        showToast('Banner created.', 'success');
        await loadBanners();
        return true;
      },
    });
    setTimeout(() => {
      const bTitle = document.getElementById('bTitle');
      const bSub = document.getElementById('bSub');
      const bImg = document.getElementById('bImg');
      const bPrevTitle = document.getElementById('bPrevTitle');
      const bPrevSub = document.getElementById('bPrevSub');
      const bPrevImg = document.getElementById('bPrevImg');
      const syncBannerPrev = () => {
        if (bPrevTitle) bPrevTitle.textContent = bTitle?.value.trim() || 'Rent Flagship Gear Today';
        if (bPrevSub) bPrevSub.textContent = bSub?.value.trim() || 'Starting ₹399/day';
        const url = bImg?.value.trim() || '';
        if (bPrevImg) {
          bPrevImg.style.display = url ? 'block' : 'none';
          if (url) bPrevImg.src = url;
        }
      };
      bTitle?.addEventListener('input', syncBannerPrev);
      bSub?.addEventListener('input', syncBannerPrev);
      bImg?.addEventListener('input', syncBannerPrev);
      async function cropAndUploadBanner(src, fname) {
        const cropped = await openImageCropper({
          source: src,
          mode: 'banner',
          title: bTitle?.value.trim() || 'Rent Flagship Gear Today',
          subtitle: bSub?.value.trim() || 'Starting ₹399/day',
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
          showToast('Enter an Image URL first.', 'error');
          return;
        }
        cropAndUploadBanner(u, 'banner.jpg');
      });
    }, 20);
  };

  document.getElementById('cmsRefreshBtn').onclick = loadAll;
  loadAll();
}
