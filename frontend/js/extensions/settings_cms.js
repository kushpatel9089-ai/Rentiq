import { apiFetch } from '../services/api.js';
import { openModal } from '../components/modal.js';
import { showToast } from '../components/toast.js';
import { escapeHtml } from '../utils/format.js';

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
          <div class="form-group"><label class="form-label">Support Helpline Phone</label><input class="form-control" id="cfgHelpline" placeholder="+91XXXXXXXXXX"></div>
          <div class="form-group"><label class="form-label">Min Withdrawal (₹)</label><input class="form-control" id="cfgMinWdl" type="number" value="500"></div>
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
                <th>Order</th>
                <th style="text-align:right;">Action</th>
              </tr>
            </thead>
            <tbody id="faqsTableBody"></tbody>
          </table>
        </div>
      </div>
    </section>

    <section class="card" style="margin-top:16px;">
      <div class="card-header">
        <div>
          <h2 class="card-title">Targeted Notification &amp; Promo Management</h2>
          <div class="card-subtitle">Send targeted FCM notification or delete expired promo codes</div>
        </div>
      </div>
      <div style="display:grid;grid-template-columns:1fr 1fr;gap:16px;align-items:start;">
        <div>
          <div class="form-group"><label class="form-label">Recipient UID (optional — leave empty for city/audience)</label><input class="form-control" id="tnUid" placeholder="UID or leave blank"></div>
          <div style="display:flex;gap:8px;margin-top:8px;">
            <select class="form-control" id="tnAudience">
              <option value="all_users">All Renters</option>
              <option value="all_providers">All Providers</option>
              <option value="city">By City</option>
            </select>
            <input class="form-control" id="tnCity" placeholder="City (if By City)">
          </div>
          <div class="form-group" style="margin-top:8px;"><label class="form-label">Title</label><input class="form-control" id="tnTitle" placeholder="Weekend Camera Sale!"></div>
          <div class="form-group" style="margin-top:8px;"><label class="form-label">Body</label><input class="form-control" id="tnBody" placeholder="Flat 20% off Sony & Canon kits."></div>
          <button type="button" class="btn btn-dark" id="sendTargetedBtn" style="margin-top:10px;">Send Notification →</button>
        </div>
        <div>
          <div class="form-group"><label class="form-label">Delete Promo Code ID</label>
            <div style="display:flex;gap:8px;">
              <input class="form-control" id="delPromoIdInput" placeholder="e.g. WELCOME20">
              <button type="button" class="btn btn-outline" id="delPromoBtn">Delete Promo</button>
            </div>
          </div>
        </div>
      </div>
    </section>
  `;

  async function loadConfigAndFaqs() {
    try {
      const [settingsRes, faqsRes] = await Promise.all([
        apiFetch('/settings', { noCache: true }),
        apiFetch('/admin/faqs', { noCache: true }),
      ]);
      const cfg = settingsRes.settings?.appConfig || {};
      document.getElementById('cfgHelpline').value = cfg.helplinePhone || '';
      document.getElementById('cfgMinWdl').value = cfg.minWithdrawalAmount ?? 500;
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

  function renderFaqs(items) {
    const tbody = document.getElementById('faqsTableBody');
    if (!items.length) {
      tbody.innerHTML = '<tr><td colspan="3" style="color:var(--text-muted);">No FAQs published yet.</td></tr>';
      return;
    }
    tbody.innerHTML = items.map((f) => `
      <tr>
        <td><strong>${escapeHtml(f.question)}</strong><div class="sub-line">${escapeHtml((f.answer || '').slice(0, 75))}</div></td>
        <td class="tabular-nums">${escapeHtml(f.sortOrder ?? 0)}</td>
        <td style="text-align:right;">
          <button type="button" class="btn btn-outline btn-sm del-faq-btn" data-id="${escapeHtml(f.id)}">Delete</button>
        </td>
      </tr>
    `).join('');
    tbody.querySelectorAll('.del-faq-btn').forEach((btn) => {
      btn.onclick = async () => {
        await apiFetch(`/admin/faqs/${encodeURIComponent(btn.dataset.id)}`, { method: 'DELETE' });
        showToast('FAQ deleted.', 'success');
        await loadConfigAndFaqs();
      };
    });
  }

  document.getElementById('saveAppCfgBtn').onclick = async () => {
    try {
      await apiFetch('/admin/app-config', {
        method: 'PATCH',
        body: JSON.stringify({
          helplinePhone: document.getElementById('cfgHelpline').value.trim(),
          minWithdrawalAmount: Number(document.getElementById('cfgMinWdl').value || 500),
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
        <div class="form-group" style="margin-top:8px;"><label class="form-label">Sort Order</label><input class="form-control" id="fSort" type="number" value="0"></div>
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
            sortOrder: Number(modal.querySelector('#fSort').value || 0),
            active: true,
          }),
        });
        showToast('FAQ added!', 'success');
        await loadConfigAndFaqs();
        return true;
      },
    });
  };

  document.getElementById('sendTargetedBtn').onclick = async () => {
    try {
      const title = document.getElementById('tnTitle').value.trim();
      const body = document.getElementById('tnBody').value.trim();
      if (!title || !body) {
        showToast('Notification title & body are required.', 'error');
        return;
      }
      await apiFetch('/notifications/send', {
        method: 'POST',
        body: JSON.stringify({
          recipientUid: document.getElementById('tnUid').value.trim() || null,
          audience: document.getElementById('tnAudience').value,
          city: document.getElementById('tnCity').value.trim() || null,
          title,
          body,
          sendPush: true,
        }),
      });
      showToast('Notification queued & pushed!', 'success');
    } catch (err) {
      showToast(err.message, 'error');
    }
  };

  document.getElementById('delPromoBtn').onclick = async () => {
    const id = document.getElementById('delPromoIdInput').value.trim();
    if (!id) return showToast('Enter promo code ID to delete.', 'error');
    try {
      await apiFetch(`/promos/${encodeURIComponent(id)}`, { method: 'DELETE' });
      showToast(`Promo ${id} deleted.`, 'success');
    } catch (err) {
      showToast(err.message, 'error');
    }
  };

  loadConfigAndFaqs();
}
