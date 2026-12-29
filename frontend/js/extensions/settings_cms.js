import { apiFetch } from '../services/api.js';
import { openModal } from '../components/modal.js';
import { showToast } from '../components/toast.js';
import { escapeHtml } from '../utils/format.js';
import { DEFAULT_PAGE_SIZE, paginateArray, renderPagination } from '../components/pagination.js';
import {
  bindDigitsOnly,
  isValidPhone10,
  isValidPrice6,
  normalizePhone10,
} from '../utils/validation.js';

export function mountSettingsCms({ mountId }) {
  const host = document.getElementById(mountId);
  if (!host) return;

  host.innerHTML = `
    <section class="split-layout" style="margin-top:16px;">
      <div class="card">
        <div class="card-header">
          <div>
            <h2 class="card-title">Mobile App Runtime Config (app_config/public)</h2>
            <div class="card-subtitle">Live helpline, withdrawal floor, carousel speed &amp; legal documents</div>
          </div>
        </div>
        <div style="display:grid;grid-template-columns:1fr 1fr;gap:10px;">
          <div class="form-group"><label class="form-label">Support Helpline Phone (10 digits)</label><input class="form-control" id="cfgHelpline" maxlength="10" inputmode="numeric" placeholder="9876543210"></div>
          <div class="form-group"><label class="form-label">Min Withdrawal (₹, max 6 digits)</label><input class="form-control tabular-nums" id="cfgMinWdl" type="text" inputmode="numeric" maxlength="6" value="500"></div>
          <div class="form-group"><label class="form-label">Carousel Interval (sec)</label><input class="form-control" id="cfgCarouselSec" type="number" value="3"></div>
          <div class="form-group"><label class="form-label">App Version Label</label><input class="form-control" id="cfgVersion" value="1.0.0"></div>
          <div class="form-group"><label class="form-label">Latest Android Version</label><input class="form-control" id="cfgLatestVersion" placeholder="1.0.0"></div>
          <div class="form-group"><label class="form-label">APK Download URL</label><input class="form-control" id="cfgApkUrl" placeholder="https://rentiq-download-8220f.web.app"></div>
        </div>
        <div class="form-group" style="margin-top:10px;"><label class="form-label">Terms &amp; Conditions Text</label><textarea class="form-control" id="cfgTerms" rows="3"></textarea></div>
        <div class="form-group" style="margin-top:8px;"><label class="form-label">Privacy Policy Text</label><textarea class="form-control" id="cfgPrivacy" rows="3"></textarea></div>
        <div class="form-group" style="margin-top:8px;"><label class="form-label">Provider Rental Terms Text</label><textarea class="form-control" id="cfgRentalTerms" rows="2"></textarea></div>
        <button type="button" class="btn btn-dark" id="saveAppCfgBtn" style="margin-top:12px;">Save Public App Config →</button>
      </div>

      <div class="card">
        <div class="card-header">
          <div>
            <h2 class="card-title">FAQs CMS (Help &amp; Support)</h2>
            <div class="card-subtitle">Displayed directly inside Customer Help &amp; Support</div>
          </div>
          <button type="button" class="btn btn-dark btn-sm" id="addFaqBtn">+ Add FAQ</button>
        </div>
        <div class="table-wrap">
          <table class="data-table">
            <thead>
              <tr>
                <th>Question</th>
                <th style="text-align:right;">Action</th>
              </tr>
            </thead>
            <tbody id="faqsTableBody"></tbody>
          </table>
        </div>
        <div class="table-footer" id="faqsFooter"></div>
      </div>
    </section>

    <section class="card" style="margin-top:16px;" id="manageCitiesCard">
      <div class="card-header">
        <div>
          <h2 class="card-title">Manage Cities</h2>
          <div class="card-subtitle">Active cities appear automatically across User App, Provider Panel &amp; Admin dropdowns</div>
        </div>
        <button type="button" class="btn btn-dark btn-sm" id="addCityBtn">+ Add City</button>
      </div>
      <div class="table-wrap">
        <table class="data-table">
          <thead>
            <tr>
              <th>City Name</th>
              <th>State</th>
              <th>Active</th>
              <th style="text-align:right;">Action</th>
            </tr>
          </thead>
          <tbody id="citiesTableBody"></tbody>
        </table>
      </div>
      <div class="table-footer" id="citiesFooter"></div>
    </section>

    <section class="card" style="margin-top:16px;" id="aiAndDemoReviewsCard">
      <div class="card-header">
        <div>
          <h2 class="card-title">AI Health &amp; Home Demo Reviews</h2>
          <div class="card-subtitle">Check Gemini API health and toggle/seed/remove sample Home reviews without a release</div>
        </div>
      </div>
      <div style="display:flex;flex-wrap:wrap;gap:10px;align-items:center;margin-bottom:12px;">
        <button type="button" class="btn btn-outline" id="checkAiHealthBtn">Check AI Health (/ai/health)</button>
        <span id="aiHealthResult" style="font-size:12.5px;color:var(--text-secondary);">Not checked yet.</span>
      </div>
      <div style="display:flex;flex-wrap:wrap;gap:10px;align-items:center;padding-top:10px;border-top:1px solid var(--border-color,#eee);">
        <label style="display:inline-flex;align-items:center;gap:6px;font-size:13px;font-weight:600;">
          <input type="checkbox" id="toggleDemoReviewsChk"> Show demo reviews on Home when no real reviews exist
        </label>
        <button type="button" class="btn btn-dark btn-sm" id="seedDemoReviewsBtn">Seed 4 Demo Reviews</button>
        <button type="button" class="btn btn-danger-outline btn-sm" id="removeDemoReviewsBtn">Remove Demo Reviews</button>
      </div>
    </section>

    <section class="card" style="margin-top:16px;" id="ourImpactCard">
      <div class="card-header">
        <div>
          <h2 class="card-title">Our Impact Card (app_config/impact)</h2>
          <div class="card-subtitle">Card stays hidden on Home until at least one item is enabled with a real value. CO₂ saved requires a documented calculation method.</div>
        </div>
      </div>
      <div id="impactItemsWrap" style="display:grid;grid-template-columns:repeat(auto-fit,minmax(260px,1fr));gap:14px;"></div>
      <div style="margin-top:12px;display:flex;gap:10px;align-items:center;">
        <button type="button" class="btn btn-dark" id="saveImpactCfgBtn">Save Our Impact Config →</button>
        <span id="impactCfgStatus" style="font-size:12.5px;color:var(--text-secondary);"></span>
      </div>
    </section>
  `;

  bindDigitsOnly(document.getElementById('cfgHelpline'), 10);
  bindDigitsOnly(document.getElementById('cfgMinWdl'), 6);

  async function loadConfigAndFaqs(force = false) {
    try {
      const opts = force ? { noCache: true } : undefined;
      const [settingsRes, faqsRes] = await Promise.all([
        apiFetch('/settings', opts),
        apiFetch('/admin/faqs', opts),
      ]);
      const cfg = settingsRes.settings?.appConfig || {};
      document.getElementById('cfgHelpline').value = normalizePhone10(cfg.helplinePhone || '');
      document.getElementById('cfgMinWdl').value = String(cfg.minWithdrawalAmount ?? 500);
      document.getElementById('cfgCarouselSec').value = cfg.carouselIntervalSeconds ?? 3;
      document.getElementById('cfgVersion').value = cfg.appVersion || '1.0.0';
      document.getElementById('cfgLatestVersion').value = cfg.latest_version || cfg.appVersion || '1.0.0';
      document.getElementById('cfgApkUrl').value = cfg.apk_url || '';
      document.getElementById('cfgTerms').value = cfg.legalTerms || '';
      document.getElementById('cfgPrivacy').value = cfg.privacyPolicy || '';
      document.getElementById('cfgRentalTerms').value = cfg.rentalTerms || '';

      renderFaqs(faqsRes.items || []);
    } catch (err) {
      showToast(err.message, 'error');
    }
  }

  let faqsPage = 1;
  let cachedFaqs = [];

  function renderFaqs(items) {
    cachedFaqs = items;
    const tbody = document.getElementById('faqsTableBody');
    const footer = document.getElementById('faqsFooter');
    if (!items.length) {
      tbody.innerHTML = '<tr><td colspan="2" style="color:var(--text-muted);">No FAQs published yet.</td></tr>';
      renderPagination(footer, { page: 1, totalPages: 1, total: 0, label: 'FAQs', onPageChange: () => {} });
      return;
    }
    const sorted = [...items].sort((a, b) => String(a.question || '').localeCompare(String(b.question || '')));
    const paged = paginateArray(sorted, faqsPage, DEFAULT_PAGE_SIZE);
    faqsPage = paged.page;
    tbody.innerHTML = paged.items.map((f) => `
      <tr>
        <td><strong>${escapeHtml(f.question)}</strong><div class="sub-line">${escapeHtml((f.answer || '').slice(0, 75))}</div></td>
        <td style="text-align:right;">
          <button type="button" class="btn btn-outline btn-sm del-faq-btn" data-id="${escapeHtml(f.id)}">Delete</button>
        </td>
      </tr>
    `).join('');
    tbody.querySelectorAll('.del-faq-btn').forEach((btn) => {
      btn.onclick = async () => {
        await apiFetch(`/admin/faqs/${encodeURIComponent(btn.dataset.id)}`, { method: 'DELETE' });
        showToast('FAQ deleted.', 'success');
        await loadConfigAndFaqs(true);
      };
    });
    renderPagination(footer, {
      page: paged.page,
      totalPages: paged.totalPages,
      total: paged.total,
      label: 'FAQs',
      onPageChange: (next) => {
        faqsPage = next;
        renderFaqs(cachedFaqs);
      },
    });
  }

  document.getElementById('saveAppCfgBtn').onclick = async () => {
    try {
      const helplinePhone = document.getElementById('cfgHelpline').value.trim();
      const minWdlRaw = document.getElementById('cfgMinWdl').value.trim();
      if (helplinePhone && !isValidPhone10(helplinePhone)) {
        showToast('Support helpline phone must be exactly 10 digits (numbers only).', 'error');
        return;
      }
      if (!isValidPrice6(minWdlRaw, { min: 1 })) {
        showToast('Min withdrawal must be numbers only (1 to 999999, max 6 digits).', 'error');
        return;
      }
      await apiFetch('/admin/app-config', {
        method: 'PATCH',
        body: JSON.stringify({
          helplinePhone,
          minWithdrawalAmount: Number(minWdlRaw),
          carouselIntervalSeconds: Number(document.getElementById('cfgCarouselSec').value || 3),
          appVersion: document.getElementById('cfgVersion').value.trim(),
          latest_version: document.getElementById('cfgLatestVersion').value.trim(),
          apk_url: document.getElementById('cfgApkUrl').value.trim(),
          legalTerms: document.getElementById('cfgTerms').value.trim(),
          privacyPolicy: document.getElementById('cfgPrivacy').value.trim(),
          rentalTerms: document.getElementById('cfgRentalTerms').value.trim(),
        }),
      });
      showToast('Public app_config synced to Firebase!', 'success');
    } catch (err) {
      showToast(err.message, 'error');
    }
  };

  document.getElementById('addFaqBtn').onclick = () => {
    openModal({
      title: 'Add Support FAQ',
      confirmLabel: 'Publish FAQ',
      bodyHtml: `
        <div class="form-group"><label class="form-label">Question</label><input class="form-control" id="fQ" placeholder="How does security deposit refund work?"></div>
        <div class="form-group" style="margin-top:8px;"><label class="form-label">Answer</label><textarea class="form-control" id="fA" rows="3"></textarea></div>
      `,
      onConfirm: async (modal) => {
        const question = modal.querySelector('#fQ').value.trim();
        const answer = modal.querySelector('#fA').value.trim();
        if (!question || !answer) {
          showToast('Question & answer required.', 'error');
          return false;
        }
        await apiFetch('/admin/faqs', {
          method: 'POST',
          body: JSON.stringify({
            question,
            answer,
            sortOrder: 0,
            active: true,
          }),
        });
        showToast('FAQ added!', 'success');
        await loadConfigAndFaqs();
        return true;
      },
    });
  };

  let cachedAllCities = [];
  let citiesPage = 1;

  async function loadManagedCities() {
    const tbody = document.getElementById('citiesTableBody');
    const footer = document.getElementById('citiesFooter');
    try {
      const res = await apiFetch('/cities?includeInactive=true', { noCache: true });
      cachedAllCities = [...(res?.items || [])].sort((a, b) =>
        String(a.name || '').localeCompare(String(b.name || ''))
      );
      renderCitiesTable();
    } catch (err) {
      if (tbody) {
        tbody.innerHTML = `<tr><td colspan="4" class="empty-state" style="color:var(--status-rejected-text);">${escapeHtml(err.message || 'Failed to load cities.')}</td></tr>`;
      }
      if (footer) {
        renderPagination(footer, { page: 1, totalPages: 1, total: 0, label: 'cities', onPageChange: () => {} });
      }
    }
  }

  function renderCitiesTable() {
    const tbody = document.getElementById('citiesTableBody');
    const footer = document.getElementById('citiesFooter');
    if (!tbody || !footer) return;
    if (!cachedAllCities.length) {
      tbody.innerHTML = '<tr><td colspan="4" style="color:var(--text-muted);">No cities configured yet.</td></tr>';
      renderPagination(footer, { page: 1, totalPages: 1, total: 0, label: 'cities', onPageChange: () => {} });
      return;
    }
    const paged = paginateArray(cachedAllCities, citiesPage, DEFAULT_PAGE_SIZE);
    citiesPage = paged.page;
    tbody.innerHTML = paged.items
      .map((c) => `
        <tr>
          <td><strong>${escapeHtml(c.name)}</strong></td>
          <td>${escapeHtml(c.state || '—')}</td>
          <td>
            <label class="toggle">
              <input type="checkbox" class="city-active-toggle" data-id="${escapeHtml(c.id)}" ${c.active !== false ? 'checked' : ''}>
              <span class="toggle-slider"></span>
            </label>
          </td>
          <td style="text-align:right;">
            <button type="button" class="btn btn-danger-outline btn-sm del-city-btn" data-id="${escapeHtml(c.id)}" data-name="${escapeHtml(c.name)}">Delete</button>
          </td>
        </tr>
      `)
      .join('');
    tbody.querySelectorAll('.city-active-toggle').forEach((tog) => {
      tog.onchange = async () => {
        try {
          await apiFetch(`/admin/cities/${encodeURIComponent(tog.dataset.id)}`, {
            method: 'PATCH',
            body: JSON.stringify({ active: tog.checked }),
          });
          showToast(`City ${tog.checked ? 'activated' : 'deactivated'}.`, 'success');
          await loadManagedCities();
          window.dispatchEvent(new CustomEvent('rentiq:cities-updated'));
        } catch (err) {
          tog.checked = !tog.checked;
          showToast(err.message, 'error');
        }
      };
    });
    tbody.querySelectorAll('.del-city-btn').forEach((btn) => {
      btn.onclick = () => {
        openModal({
          title: `Delete City — ${btn.dataset.name}`,
          bodyHtml: `<p>Remove <strong>${escapeHtml(btn.dataset.name)}</strong> from active city dropdowns?</p>`,
          confirmLabel: 'Delete City',
          confirmVariant: 'btn-danger-soft',
          onConfirm: async () => {
            try {
              await apiFetch(`/admin/cities/${encodeURIComponent(btn.dataset.id)}`, { method: 'DELETE' });
              showToast(`City '${btn.dataset.name}' deleted.`, 'success');
              await loadManagedCities();
              window.dispatchEvent(new CustomEvent('rentiq:cities-updated'));
              return true;
            } catch (err) {
              showToast(err.message, 'error');
              return false;
            }
          },
        });
      };
    });
    renderPagination(footer, {
      page: paged.page,
      totalPages: paged.totalPages,
      total: paged.total,
      label: 'cities',
      onPageChange: (next) => {
        citiesPage = next;
        renderCitiesTable();
      },
    });
  }

  document.getElementById('addCityBtn')?.addEventListener('click', () => {
    openModal({
      title: 'Add New City',
      confirmLabel: 'Add City',
      bodyHtml: `
        <div class="form-group">
          <label class="form-label" for="newCityName">City Name *</label>
          <input class="form-control" id="newCityName" placeholder="e.g. Vadodara" required>
        </div>
        <div class="form-group" style="margin-top:8px;">
          <label class="form-label" for="newCityState">State</label>
          <input class="form-control" id="newCityState" placeholder="e.g. Gujarat">
        </div>
      `,
      onConfirm: async (modal) => {
        const name = modal.querySelector('#newCityName').value.trim();
        const state = modal.querySelector('#newCityState').value.trim();
        if (name.length < 2) {
          showToast('City name must be at least 2 characters.', 'error');
          return false;
        }
        try {
          await apiFetch('/admin/cities', {
            method: 'POST',
            body: JSON.stringify({ name, state, active: true }),
          });
          showToast(`City '${name}' added!`, 'success');
          await loadManagedCities();
          window.dispatchEvent(new CustomEvent('rentiq:cities-updated'));
          return true;
        } catch (err) {
          showToast(err.message, 'error');
          return false;
        }
      },
    });
  });

  const checkAiHealthBtn = document.getElementById('checkAiHealthBtn');
  const aiHealthResult = document.getElementById('aiHealthResult');
  const toggleDemoReviewsChk = document.getElementById('toggleDemoReviewsChk');
  const seedDemoReviewsBtn = document.getElementById('seedDemoReviewsBtn');
  const removeDemoReviewsBtn = document.getElementById('removeDemoReviewsBtn');

  async function loadAiAndDemoFlags() {
    if (!toggleDemoReviewsChk) return;
    try {
      const flags = await apiFetch('/settings/public-flags');
      toggleDemoReviewsChk.checked = Boolean(flags?.showDemoReviews);
    } catch (_) {}
  }

  if (checkAiHealthBtn && aiHealthResult) {
    checkAiHealthBtn.onclick = async () => {
      checkAiHealthBtn.disabled = true;
      aiHealthResult.textContent = 'Checking Gemini API health...';
      try {
        const res = await apiFetch('/ai/health');
        if (res?.ok) {
          aiHealthResult.style.color = '#169150';
          aiHealthResult.textContent = `OK (${res.model}, ${res.latencyMs}ms)`;
        } else {
          aiHealthResult.style.color = '#DC2626';
          aiHealthResult.textContent = `Unavailable: ${res?.reason || 'unknown'} (HTTP ${res?.statusCode || 0}, model: ${res?.model || '?'})`;
        }
      } catch (err) {
        aiHealthResult.style.color = '#DC2626';
        aiHealthResult.textContent = `Error: ${err.message}`;
      } finally {
        checkAiHealthBtn.disabled = false;
      }
    };
  }

  if (toggleDemoReviewsChk) {
    toggleDemoReviewsChk.onchange = async () => {
      try {
        await apiFetch('/settings/public-flags', {
          method: 'PUT',
          body: JSON.stringify({ showDemoReviews: toggleDemoReviewsChk.checked }),
        });
        showToast(`Demo reviews ${toggleDemoReviewsChk.checked ? 'enabled' : 'disabled'}.`, 'success');
      } catch (err) {
        toggleDemoReviewsChk.checked = !toggleDemoReviewsChk.checked;
        showToast(err.message, 'error');
      }
    };
  }

  if (seedDemoReviewsBtn) {
    seedDemoReviewsBtn.onclick = async () => {
      seedDemoReviewsBtn.disabled = true;
      try {
        const res = await apiFetch('/admin/demo-reviews/seed', { method: 'POST' });
        showToast(`Seeded ${res?.seeded ?? 4} demo reviews (isDemo: true).`, 'success');
      } catch (err) {
        showToast(err.message, 'error');
      } finally {
        seedDemoReviewsBtn.disabled = false;
      }
    };
  }

  if (removeDemoReviewsBtn) {
    removeDemoReviewsBtn.onclick = async () => {
      removeDemoReviewsBtn.disabled = true;
      try {
        const res = await apiFetch('/admin/demo-reviews', { method: 'DELETE' });
        showToast(`Removed ${res?.removed ?? 0} demo reviews.`, 'success');
      } catch (err) {
        showToast(err.message, 'error');
      } finally {
        removeDemoReviewsBtn.disabled = false;
      }
    };
  }

  const impactItemsWrap = document.getElementById('impactItemsWrap');
  const saveImpactCfgBtn = document.getElementById('saveImpactCfgBtn');
  const impactCfgStatus = document.getElementById('impactCfgStatus');
  let impactState = [];

  function renderImpactForm() {
    if (!impactItemsWrap) return;
    impactItemsWrap.innerHTML = impactState.map((item, i) => `
      <div style="border:1px solid var(--border-color,#E2E8F0);border-radius:14px;padding:12px;background:#F8FAFC;">
        <div style="display:flex;justify-content:space-between;align-items:center;margin-bottom:8px;">
          <strong>${escapeHtml(item.title || item.key || `Slot ${i + 1}`)}</strong>
          <label style="display:inline-flex;align-items:center;gap:5px;font-size:12px;font-weight:600;">
            <input type="checkbox" class="imp-enabled" data-idx="${i}" ${item.enabled ? 'checked' : ''}> Enabled
          </label>
        </div>
        <div style="display:flex;gap:8px;align-items:center;margin-bottom:8px;">
          <div style="width:52px;height:52px;border-radius:10px;border:1px solid #CBD5E1;background:#EEF2FF;display:flex;align-items:center;justify-content:center;overflow:hidden;flex-shrink:0;">
            ${item.imageUrl ? `<img src="${escapeHtml(item.imageUrl)}" style="width:100%;height:100%;object-fit:contain;" alt="">` : '<span style="font-size:10px;color:#64748B;">Local</span>'}
          </div>
          <label class="btn btn-outline btn-sm" style="cursor:pointer;margin:0;">
            Upload Image
            <input type="file" accept="image/png,image/webp,image/jpeg" class="imp-file" data-idx="${i}" style="display:none;">
          </label>
        </div>
        <div class="form-group"><label class="form-label">Image URL (optional, falls back to bundled 3D asset)</label><input class="form-control imp-url" data-idx="${i}" value="${escapeHtml(item.imageUrl || '')}" placeholder="https://..."></div>
        <div style="display:grid;grid-template-columns:1fr 1fr;gap:6px;margin-top:6px;">
          <div class="form-group"><label class="form-label">Value</label><input class="form-control imp-val" data-idx="${i}" value="${escapeHtml(item.value || '')}" placeholder="e.g. 500+"></div>
          <div class="form-group"><label class="form-label">Unit</label><input class="form-control imp-unit" data-idx="${i}" value="${escapeHtml(item.unit || '')}" placeholder="e.g. Items"></div>
        </div>
        <div class="form-group" style="margin-top:6px;"><label class="form-label">Caption</label><input class="form-control imp-cap" data-idx="${i}" value="${escapeHtml(item.caption || '')}" placeholder="Short caption"></div>
        <div class="form-group" style="margin-top:6px;"><label class="form-label">Calculation Method ${String(item.key || '').includes('co2') ? '(required for CO₂)' : '(optional)'}</label><textarea class="form-control imp-method" data-idx="${i}" rows="2" placeholder="e.g. Completed orders × verified kg factor">${escapeHtml(item.calculationMethod || '')}</textarea></div>
      </div>
    `).join('');

    impactItemsWrap.querySelectorAll('.imp-file').forEach((inp) => {
      inp.onchange = async () => {
        const idx = Number(inp.dataset.idx);
        const file = inp.files && inp.files[0];
        if (!file) return;
        try {
          const fd = new FormData();
          fd.append('file', file);
          const res = await apiFetch('/storage/upload?folder=impact', { method: 'POST', body: fd });
          impactState[idx].imageUrl = res.url || '';
          renderImpactForm();
          showToast('Impact illustration uploaded!', 'success');
        } catch (err) {
          showToast(err.message, 'error');
        }
      };
    });
  }

  async function loadImpactConfig() {
    if (!impactItemsWrap) return;
    try {
      const res = await apiFetch('/settings/impact', { noCache: true });
      impactState = Array.isArray(res?.items) ? res.items : [];
      renderImpactForm();
      if (impactCfgStatus && res?.updatedAt) {
        impactCfgStatus.textContent = `Last updated: ${String(res.updatedAt).slice(0, 16).replace('T', ' ')} UTC`;
      }
    } catch (_) {}
  }

  if (saveImpactCfgBtn) {
    saveImpactCfgBtn.onclick = async () => {
      const updated = impactState.map((item, i) => ({
        ...item,
        enabled: Boolean(impactItemsWrap.querySelector(`.imp-enabled[data-idx="${i}"]`)?.checked),
        imageUrl: String(impactItemsWrap.querySelector(`.imp-url[data-idx="${i}"]`)?.value || '').trim(),
        value: String(impactItemsWrap.querySelector(`.imp-val[data-idx="${i}"]`)?.value || '').trim(),
        unit: String(impactItemsWrap.querySelector(`.imp-unit[data-idx="${i}"]`)?.value || '').trim(),
        caption: String(impactItemsWrap.querySelector(`.imp-cap[data-idx="${i}"]`)?.value || '').trim(),
        calculationMethod: String(impactItemsWrap.querySelector(`.imp-method[data-idx="${i}"]`)?.value || '').trim(),
      }));
      saveImpactCfgBtn.disabled = true;
      try {
        const res = await apiFetch('/settings/impact', {
          method: 'PUT',
          body: JSON.stringify({ title: 'Our Impact', items: updated }),
        });
        impactState = res?.items || updated;
        renderImpactForm();
        if (impactCfgStatus) impactCfgStatus.textContent = 'Saved to app_config/impact!';
        showToast('Our Impact config saved!', 'success');
      } catch (err) {
        showToast(err.message, 'error');
      } finally {
        saveImpactCfgBtn.disabled = false;
      }
    };
  }

  loadConfigAndFaqs();
  loadManagedCities();
  loadAiAndDemoFlags();
  loadImpactConfig();
}
