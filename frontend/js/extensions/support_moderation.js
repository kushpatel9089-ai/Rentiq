import { apiFetch } from '../services/api.js';
import { openModal } from '../components/modal.js';
import { showToast } from '../components/toast.js';
import { escapeHtml, formatDateIST } from '../utils/format.js';

export function mountSupportModeration({ mountId }) {
  const host = document.getElementById(mountId);
  if (!host) return;

  host.innerHTML = `
    <section style="margin-top:16px;">
      <div class="card">
        <div class="card-header">
          <div>
            <h2 class="card-title">Support Tickets Queue</h2>
            <div class="card-subtitle">Respond directly to renter &amp; provider help tickets</div>
          </div>
          <button type="button" class="btn btn-outline btn-sm" id="supRefreshBtn">Refresh</button>
        </div>
        <div class="table-wrap">
          <table class="data-table">
            <thead>
              <tr>
                <th>Ticket</th>
                <th>User</th>
                <th>Subject</th>
                <th>Status</th>
                <th style="text-align:right;">Action</th>
              </tr>
            </thead>
            <tbody id="supportTicketsBody"></tbody>
          </table>
        </div>
      </div>
    </section>
  `;

  async function loadAll() {
    await loadTickets();
  }

  async function loadTickets(force = false) {
    const tbody = document.getElementById('supportTicketsBody');
    try {
      const res = await apiFetch('/admin/support-tickets', force ? { noCache: true } : undefined);
      const items = res.items || [];
      if (!items.length) {
        tbody.innerHTML = '<tr><td colspan="5" style="color:var(--text-muted);">No support tickets filed yet.</td></tr>';
        return;
      }
      tbody.innerHTML = items.map((t) => {
        const badge = t.status === 'resolved' ? 'badge-success' : (t.status === 'in_progress' ? 'badge-warning' : 'badge-neutral');
        return `
          <tr>
            <td><strong>${escapeHtml(t.id)}</strong><div class="sub-line">${escapeHtml(formatDateIST(t.createdAt))}</div></td>
            <td>${escapeHtml(t.userName)}<div class="sub-line">${escapeHtml(t.email || '')}</div></td>
            <td><strong>${escapeHtml(t.subject)}</strong><div class="sub-line">${escapeHtml((t.message || '').slice(0, 65))}</div></td>
            <td><span class="badge ${badge}">${escapeHtml(t.status)}</span></td>
            <td style="text-align:right;">
              <button type="button" class="btn btn-dark btn-sm tkt-reply-btn" data-id="${escapeHtml(t.id)}" data-subj="${escapeHtml(t.subject)}">Reply</button>
            </td>
          </tr>
        `;
      }).join('');
      tbody.querySelectorAll('.tkt-reply-btn').forEach((btn) => {
        btn.onclick = () => openModal({
          title: `Reply — ${escapeHtml(btn.dataset.id)}`,
          confirmLabel: 'Send Reply',
          bodyHtml: `
            <p class="sub-line" style="margin-bottom:8px;">${escapeHtml(btn.dataset.subj)}</p>
            <div class="form-group">
              <label class="form-label">Status</label>
              <select class="form-control" id="tktStatusSel">
                <option value="in_progress">In Progress</option>
                <option value="resolved">Resolved</option>
              </select>
            </div>
            <div class="form-group" style="margin-top:8px;">
              <label class="form-label">Admin Response</label>
              <textarea class="form-control" id="tktReplyTxt" rows="3" placeholder="Reply will push a notification to user..."></textarea>
            </div>
          `,
          onConfirm: async (modal) => {
            await apiFetch(`/admin/support-tickets/${encodeURIComponent(btn.dataset.id)}`, {
              method: 'PATCH',
              body: JSON.stringify({
                status: modal.querySelector('#tktStatusSel').value,
                adminReply: modal.querySelector('#tktReplyTxt').value.trim(),
              }),
            });
            showToast('Ticket updated & user notified.', 'success');
            await loadTickets();
            return true;
          },
        });
      });
    } catch (err) {
      tbody.innerHTML = `<tr><td colspan="5" style="color:#DC2626;">${escapeHtml(err.message)}</td></tr>`;
    }
  }

  document.getElementById('supRefreshBtn').onclick = loadAll;
  loadAll();
}
