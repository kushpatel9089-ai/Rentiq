import { requireAuth, apiFetch } from '../services/api.js';
import { renderSidebar } from '../components/sidebar.js';
import { renderHeader } from '../components/header.js';
import { openModal } from '../components/modal.js';
import { showToast } from '../components/toast.js';
import { escapeHtml } from '../utils/format.js';
import { formatPlainDate, formatRupees, loadStrings, maskNumber, plainError, t } from '../utils/i18n.js';

requireAuth();
renderSidebar('approvals');
renderHeader({ breadcrumb: 'Daily work / Approvals', title: 'Approvals' });

const params = new URLSearchParams(window.location.search);
let activeTab = ['products', 'ids', 'money'].includes(params.get('tab')) ? params.get('tab') : 'products';

const bodyEl = document.getElementById('approvalsBody');

function syncTabButtons() {
  document.querySelectorAll('#approvalTabs .pill-tab').forEach((btn) => {
    btn.classList.toggle('active', btn.dataset.tab === activeTab);
  });
}

function askReasonAndRun({ title, sentence, confirmLabel, danger = false, onSubmit }) {
  openModal({
    title,
    confirmLabel,
    bodyHtml: `
      <p style="font-size:15.5px;margin-bottom:12px;">${escapeHtml(sentence)}</p>
      <div class="form-group">
        <label class="form-label">${escapeHtml(t('approvals.reasonLabel', 'Reason (shown to user)'))}</label>
        <textarea class="form-control" id="reasonTxt" rows="3" placeholder="${escapeHtml(t('approvals.reasonPlaceholder', 'Write a short, helpful reason...'))}"></textarea>
      </div>
    `,
    onConfirm: async (modal) => {
      const reason = modal.querySelector('#reasonTxt').value.trim();
      if (danger && !reason) {
        showToast('Please write a short reason first.', 'error');
        return false;
      }
      await onSubmit(reason);
    },
  });
}

async function renderProductsTab() {
  bodyEl.innerHTML = '<div style="padding:20px;color:var(--text-muted);">Loading products waiting for approval...</div>';
  try {
    const res = await apiFetch('/products?limit=200', { noCache: true });
    const waiting = (res.items || []).filter((p) => ['pending', 'pending_review'].includes(String(p.status || '').toLowerCase()));
    if (!waiting.length) {
      bodyEl.innerHTML = `<div style="padding:28px;text-align:center;font-size:16px;color:var(--text-secondary);">${escapeHtml(t('approvals.emptyProducts', 'No products are waiting. You are all caught up.'))}</div>`;
      return;
    }
    bodyEl.innerHTML = waiting.map((p) => `
      <div style="display:flex;flex-wrap:wrap;align-items:center;justify-content:space-between;gap:14px;padding:16px;border-bottom:1px solid var(--border-card);">
        <div style="display:flex;align-items:center;gap:14px;min-width:220px;">
          <img src="${escapeHtml((p.images && p.images[0]) || p.image || '../assets/logo/rentiq-logo.png')}" alt="" style="width:60px;height:60px;border-radius:12px;object-fit:cover;border:1px solid var(--border-card);">
          <div>
            <div style="font-size:16px;font-weight:700;">${escapeHtml(p.name || 'Unnamed product')}</div>
            <div style="font-size:14px;color:var(--text-secondary);">${escapeHtml(p.category || '')} • ${formatRupees(p.dailyPrice || p.pricePerDay || 0)}/day • By ${escapeHtml(p.providerName || 'Provider')}</div>
          </div>
        </div>
        <div style="display:flex;gap:10px;flex-wrap:wrap;">
          <button type="button" class="btn btn-primary btn-lg-touch ap-prod" data-id="${escapeHtml(p.id)}" data-name="${escapeHtml(p.name || 'product')}">Approve product</button>
          <button type="button" class="btn btn-danger-outline btn-lg-touch rj-prod" data-id="${escapeHtml(p.id)}" data-name="${escapeHtml(p.name || 'product')}">Reject product</button>
        </div>
      </div>
    `).join('');

    bodyEl.querySelectorAll('.ap-prod').forEach((btn) => {
      btn.onclick = () => openModal({
        title: 'Approve this product?',
        confirmLabel: 'Approve product',
        bodyHtml: `<p style="font-size:15.5px;">Approve "${escapeHtml(btn.dataset.name)}"? The provider will be told and it will show in the app.</p>`,
        onConfirm: async () => {
          await apiFetch(`/admin/products/${encodeURIComponent(btn.dataset.id)}/approve`, { method: 'POST', body: JSON.stringify({}) });
          showToast(`"${btn.dataset.name}" is now showing in the app.`, 'success');
          renderProductsTab();
        },
      });
    });

    bodyEl.querySelectorAll('.rj-prod').forEach((btn) => {
      btn.onclick = () => askReasonAndRun({
        title: 'Reject this product?',
        sentence: `Reject "${btn.dataset.name}"? Please write a short reason so the provider knows what to fix.`,
        confirmLabel: 'Reject product',
        danger: true,
        onSubmit: async (reason) => {
          await apiFetch(`/products/${encodeURIComponent(btn.dataset.id)}`, {
            method: 'PATCH',
            body: JSON.stringify({ status: 'rejected', rejectionReason: reason }),
          });
          showToast('Product rejected and provider notified.', 'success');
          renderProductsTab();
        },
      });
    });
  } catch (err) {
    bodyEl.innerHTML = `<div style="padding:20px;color:var(--status-rejected-text);">${escapeHtml(plainError(err))}</div>`;
  }
}

async function renderIdsTab() {
  bodyEl.innerHTML = '<div style="padding:20px;color:var(--text-muted);">Loading ID checks waiting...</div>';
  try {
    const [usersRes, provsRes] = await Promise.all([
      apiFetch('/users?limit=200', { noCache: true }),
      apiFetch('/providers?limit=200', { noCache: true }),
    ]);
    const queue = [
      ...(usersRes.items || []).filter((u) => String(u.kycStatus || '').toLowerCase() === 'pending').map((u) => ({ ...u, _kind: 'renter' })),
      ...(provsRes.items || []).filter((p) => ['pending', 'kyc_pending'].includes(String(p.kycStatus || '').toLowerCase())).map((p) => ({ ...p, _kind: 'provider' })),
    ];
    if (!queue.length) {
      bodyEl.innerHTML = `<div style="padding:28px;text-align:center;font-size:16px;color:var(--text-secondary);">${escapeHtml(t('approvals.emptyIds', 'No ID checks are waiting. You are all caught up.'))}</div>`;
      return;
    }
    bodyEl.innerHTML = queue.map((person) => {
      const displayName = person.businessName || person.name || person.email || 'Person';
      return `
        <div style="padding:16px;border-bottom:1px solid var(--border-card);display:flex;flex-direction:column;gap:12px;">
          <div style="display:flex;flex-wrap:wrap;justify-content:space-between;align-items:center;gap:10px;">
            <div>
              <div style="font-size:16.5px;font-weight:700;">${escapeHtml(displayName)} <span class="badge badge-warning">${person._kind === 'provider' ? 'Provider' : 'Renter'}</span></div>
              <div style="font-size:14px;color:var(--text-secondary);">ID number: ${escapeHtml(maskNumber(person.aadhaarLast4 || person.aadhaarNumber || ''))}</div>
            </div>
            <div style="display:flex;gap:10px;flex-wrap:wrap;">
              <button type="button" class="btn btn-primary btn-lg-touch ap-id" data-id="${escapeHtml(person.id)}" data-kind="${person._kind}" data-name="${escapeHtml(displayName)}">Approve ID check</button>
              <button type="button" class="btn btn-danger-outline btn-lg-touch rj-id" data-id="${escapeHtml(person.id)}" data-kind="${person._kind}" data-name="${escapeHtml(displayName)}">Reject ID check</button>
            </div>
          </div>
          <div class="privacy-reveal-box">
            <span style="font-size:14px;color:var(--text-secondary);">${escapeHtml(t('approvals.maskedNote', 'Hidden for privacy. Click to view (this view is recorded in Activity history).'))}</span>
            <button type="button" class="btn btn-outline btn-sm reveal-id-btn" data-id="${escapeHtml(person.id)}" data-name="${escapeHtml(displayName)}">${escapeHtml(t('approvals.showIdPhoto', 'Show ID photo'))}</button>
          </div>
        </div>
      `;
    }).join('');

    bodyEl.querySelectorAll('.reveal-id-btn').forEach((btn) => {
      btn.onclick = async () => {
        try {
          await apiFetch('/admin/sensitive-view', {
            method: 'POST',
            body: JSON.stringify({ kind: 'id_photo', subjectId: btn.dataset.id, subjectName: btn.dataset.name }),
          });
          const res = await apiFetch(`/admin/kyc/${encodeURIComponent(btn.dataset.id)}/docs`, { noCache: true });
          const urls = Object.values(res?.docs || res?.urls || {}).filter((u) => typeof u === 'string' && u.startsWith('http'));
          openModal({
            title: `ID photo — ${btn.dataset.name}`,
            confirmLabel: 'Close',
            bodyHtml: urls.length
              ? urls.map((u) => `<img src="${escapeHtml(u)}" alt="ID photo" style="width:100%;max-height:360px;object-fit:contain;border-radius:12px;margin-bottom:10px;border:1px solid #ddd;">`).join('')
              : '<p style="font-size:15px;">No ID photos are uploaded for this person yet.</p>',
          });
        } catch (err) {
          showToast(plainError(err), 'error');
        }
      };
    });

    bodyEl.querySelectorAll('.ap-id').forEach((btn) => {
      btn.onclick = () => openModal({
        title: 'Approve this ID check?',
        confirmLabel: 'Approve ID check',
        bodyHtml: `<p style="font-size:15.5px;">Approve "${escapeHtml(btn.dataset.name)}"? This person will be marked verified.</p>`,
        onConfirm: async () => {
          if (btn.dataset.kind === 'provider') {
            await apiFetch(`/providers/${encodeURIComponent(btn.dataset.id)}/kyc-approve`, { method: 'POST', body: JSON.stringify({}) });
          } else {
            await apiFetch(`/admin/kyc/${encodeURIComponent(btn.dataset.id)}`, { method: 'PATCH', body: JSON.stringify({ status: 'verified' }) });
          }
          showToast(`${btn.dataset.name} is now verified.`, 'success');
          renderIdsTab();
        },
      });
    });

    bodyEl.querySelectorAll('.rj-id').forEach((btn) => {
      btn.onclick = () => askReasonAndRun({
        title: 'Reject this ID check?',
        sentence: `Reject "${btn.dataset.name}"? Write a clear reason so they can upload again.`,
        confirmLabel: 'Reject ID check',
        danger: true,
        onSubmit: async (reason) => {
          if (btn.dataset.kind === 'provider') {
            await apiFetch(`/providers/${encodeURIComponent(btn.dataset.id)}/kyc-reject`, { method: 'POST', body: JSON.stringify({ reason }) });
          } else {
            await apiFetch(`/admin/kyc/${encodeURIComponent(btn.dataset.id)}`, { method: 'PATCH', body: JSON.stringify({ status: 'rejected', reason }) });
          }
          showToast('ID check rejected and person notified.', 'success');
          renderIdsTab();
        },
      });
    });
  } catch (err) {
    bodyEl.innerHTML = `<div style="padding:20px;color:var(--status-rejected-text);">${escapeHtml(plainError(err))}</div>`;
  }
}

async function renderMoneyTab() {
  bodyEl.innerHTML = '<div style="padding:20px;color:var(--text-muted);">Loading money requests waiting...</div>';
  try {
    const res = await apiFetch('/admin/withdrawals?status=pending', { noCache: true });
    const list = res.items || [];
    if (!list.length) {
      bodyEl.innerHTML = `<div style="padding:28px;text-align:center;font-size:16px;color:var(--text-secondary);">${escapeHtml(t('approvals.emptyMoney', 'No money requests are waiting. You are all caught up.'))}</div>`;
      return;
    }
    bodyEl.innerHTML = list.map((w) => `
      <div style="padding:16px;border-bottom:1px solid var(--border-card);display:flex;flex-direction:column;gap:10px;">
        <div style="display:flex;flex-wrap:wrap;justify-content:space-between;align-items:center;gap:10px;">
          <div>
            <div style="font-size:18px;font-weight:800;">${formatRupees(w.amount)} <span style="font-size:14.5px;font-weight:600;color:var(--text-secondary);">requested by ${escapeHtml(w.providerName || 'Provider')}</span></div>
            <div style="font-size:14px;color:var(--text-secondary);">Asked on ${escapeHtml(formatPlainDate(w.createdAt))} • Bank ending ${escapeHtml(maskNumber(w.accountLast4 || w.accountNumber || ''))}</div>
          </div>
          <div style="display:flex;gap:10px;flex-wrap:wrap;">
            <button type="button" class="btn btn-primary btn-lg-touch ap-wdl" data-id="${escapeHtml(w.id)}" data-amt="${escapeHtml(formatRupees(w.amount))}">Approve money request</button>
            <button type="button" class="btn btn-danger-outline btn-lg-touch rj-wdl" data-id="${escapeHtml(w.id)}">Reject money request</button>
          </div>
        </div>
      </div>
    `).join('');

    bodyEl.querySelectorAll('.ap-wdl').forEach((btn) => {
      btn.onclick = () => openModal({
        title: 'Approve this money request?',
        confirmLabel: 'Approve money request',
        bodyHtml: `<p style="font-size:15.5px;">Approve ${escapeHtml(btn.dataset.amt)}? Make sure you have checked the amount and bank details.</p>`,
        onConfirm: async () => {
          await apiFetch(`/admin/withdrawals/${encodeURIComponent(btn.dataset.id)}`, { method: 'PATCH', body: JSON.stringify({ status: 'approved' }) });
          showToast('Money request approved.', 'success');
          renderMoneyTab();
        },
      });
    });

    bodyEl.querySelectorAll('.rj-wdl').forEach((btn) => {
      btn.onclick = () => askReasonAndRun({
        title: 'Reject this money request?',
        sentence: 'The money will stay safely in the provider wallet.',
        confirmLabel: 'Reject money request',
        danger: true,
        onSubmit: async (reason) => {
          await apiFetch(`/admin/withdrawals/${encodeURIComponent(btn.dataset.id)}`, { method: 'PATCH', body: JSON.stringify({ status: 'rejected', reason }) });
          showToast('Money request rejected.', 'success');
          renderMoneyTab();
        },
      });
    });
  } catch (err) {
    bodyEl.innerHTML = `<div style="padding:20px;color:var(--status-rejected-text);">${escapeHtml(plainError(err))}</div>`;
  }
}

async function loadTab() {
  syncTabButtons();
  await loadStrings().catch(() => {});
  if (activeTab === 'products') return renderProductsTab();
  if (activeTab === 'ids') return renderIdsTab();
  return renderMoneyTab();
}

document.querySelectorAll('#approvalTabs .pill-tab').forEach((btn) => {
  btn.onclick = () => {
    activeTab = btn.dataset.tab;
    window.history.replaceState({}, '', `approvals.html?tab=${activeTab}`);
    loadTab();
  };
});

loadTab();
