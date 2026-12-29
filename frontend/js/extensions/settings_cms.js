import { apiFetch } from '../services/api.js';
import { openModal } from '../components/modal.js';
import { showToast } from '../components/toast.js';
import { escapeHtml } from '../utils/format.js';
import { DEFAULT_PAGE_SIZE, paginateArray, renderPagination } from '../components/pagination.js';
import {
  bindDigitsOnly,
  buildCityOptionsHtml,
  fetchActiveCities,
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

    <section class="card" style="margin-top:16px;">
      <div class="card-header">
        <div>
          <h2 class="card-title">Targeted Notification</h2>
          <div class="card-subtitle">Send targeted FCM notification to a specific user or audience cohort</div>
        </div>
      </div>
      <div style="max-width:560px;">
        <div class="form-group">
          <label class="form-label" for="tnAudience">Recipient Audience</label>
          <select class="form-control" id="tnAudience">
            <option value="all_users">All Users</option>
            <option value="specific_user">Specific User</option>
            <option value="all_providers">All Providers</option>
          </select>
        </div>
        <div class="form-group" id="tnUserGroup" style="margin-top:8px;display:none;">
          <label class="form-label" for="tnUserSelect">Select User</label>
          <select class="form-control" id="tnUserSelect">
            <option value="">Loading users...</option>
          </select>
        </div>
        <div class="form-group" id="tnCityGroup" style="margin-top:8px;">
          <label class="form-label" for="tnCitySelect">City</label>
          <select class="form-control" id="tnCitySelect">
            <option value="">All Cities</option>
          </select>
        </div>
        <div class="form-group" style="margin-top:8px;"><label class="form-label" for="tnTitle">Title</label><input class="form-control" id="tnTitle" placeholder="Weekend Camera Sale!"></div>
        <div class="form-group" style="margin-top:8px;"><label class="form-label" for="tnBody">Body</label><input class="form-control" id="tnBody" placeholder="Flat 20% off Sony & Canon kits."></div>
        <button type="button" class="btn btn-dark" id="sendTargetedBtn" style="margin-top:10px;">Send Notification →</button>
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

  let cachedUsers = [];
  let cachedActiveCities = [];
  let cachedAllCities = [];
  let citiesPage = 1;

  function populateCitiesDropdown() {
    const citySel = document.getElementById('tnCitySelect');
    if (!citySel) return;
    const prev = citySel.value;
    citySel.innerHTML = buildCityOptionsHtml(cachedActiveCities, prev, 'All Cities');
  }

  async function loadManagedCities() {
    const tbody = document.getElementById('citiesTableBody');
    const footer = document.getElementById('citiesFooter');
    try {
      const res = await apiFetch('/cities?includeInactive=true', { noCache: true });
      cachedAllCities = [...(res?.items || [])].sort((a, b) =>
        String(a.name || '').localeCompare(String(b.name || ''))
      );
      cachedActiveCities = cachedAllCities.filter((c) => c.active !== false);
      populateCitiesDropdown();
      renderCitiesTable();
    } catch (err) {
      cachedActiveCities = await fetchActiveCities();
      populateCitiesDropdown();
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

  function populateUsersDropdown() {
    const userSel = document.getElementById('tnUserSelect');
    if (!userSel) return;
    const sorted = [...cachedUsers].sort((a, b) =>
      String(a.name || a.displayName || a.email || a.id).localeCompare(
        String(b.name || b.displayName || b.email || b.id)
      )
    );
    if (!sorted.length) {
      userSel.innerHTML = '<option value="">No users found</option>';
      return;
    }
    userSel.innerHTML =
      '<option value="">Select a user...</option>' +
      sorted
        .map((u) => {
          const name = u.name || u.displayName || u.email || u.id;
          const extra = [u.email && u.email !== name ? u.email : '', u.city || '']
            .filter(Boolean)
            .join(' • ');
          const label = extra ? `${name} (${extra})` : name;
          return `<option value="${escapeHtml(u.id)}">${escapeHtml(label)}</option>`;
        })
        .join('');
  }

  function syncTargetedAudienceUi() {
    const aud = document.getElementById('tnAudience')?.value || 'all_users';
    const userGroup = document.getElementById('tnUserGroup');
    const cityGroup = document.getElementById('tnCityGroup');
    if (userGroup) userGroup.style.display = aud === 'specific_user' ? 'block' : 'none';
    if (cityGroup) cityGroup.style.display = aud === 'specific_user' ? 'none' : 'block';
    if (aud !== 'specific_user') {
      populateCitiesDropdown();
    }
  }

  async function loadTargetedOptions() {
    try {
      const fetchUpTo300 = async (basePath) => {
        const first = await apiFetch(`${basePath}?page=1&limit=100`);
        const all = [...(first?.items || [])];
        const totalPages = Math.min(3, Number(first?.totalPages || 1));
        for (let pg = 2; pg <= totalPages; pg++) {
          const next = await apiFetch(`${basePath}?page=${pg}&limit=100`);
          all.push(...(next?.items || []));
        }
        return all;
      };
      cachedUsers = await fetchUpTo300('/users').catch(() => []);
      populateUsersDropdown();
      syncTargetedAudienceUi();
    } catch {
      populateUsersDropdown();
      syncTargetedAudienceUi();
    }
  }

  document.getElementById('tnAudience')?.addEventListener('change', syncTargetedAudienceUi);

  document.getElementById('sendTargetedBtn').onclick = async (e) => {
    const btn = e.currentTarget;
    try {
      const aud = document.getElementById('tnAudience').value;
      const selectedUid = document.getElementById('tnUserSelect')?.value.trim() || '';
      const selectedCity = document.getElementById('tnCitySelect')?.value.trim() || '';
      const title = document.getElementById('tnTitle').value.trim();
      const body = document.getElementById('tnBody').value.trim();
      if (aud === 'specific_user' && !selectedUid) {
        showToast('Please select a user.', 'error');
        return;
      }
      if (!title || !body) {
        showToast('Notification title & body are required.', 'error');
        return;
      }
      btn.disabled = true;
      const payload =
        aud === 'specific_user'
          ? { recipientUid: selectedUid, audience: null, city: null, title, body, sendPush: true }
          : {
              recipientUid: null,
              audience: aud,
              city: selectedCity || null,
              title,
              body,
              sendPush: true,
            };
      const res = await apiFetch('/notifications/send', {
        method: 'POST',
        body: JSON.stringify(payload),
      });
      const count = Number(res?.sent ?? 0);
      showToast(
        count === 1
          ? 'Notification sent to 1 recipient!'
          : `Notification sent to ${count} recipients!`,
        'success'
      );
      document.getElementById('tnTitle').value = '';
      document.getElementById('tnBody').value = '';
    } catch (err) {
      showToast(err.message, 'error');
    } finally {
      btn.disabled = false;
    }
  };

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

  loadConfigAndFaqs();
  loadManagedCities();
  loadTargetedOptions();
  loadAiAndDemoFlags();
}
