import { apiFetch, requireAuth } from '../services/api.js';
import { renderSidebar } from '../components/sidebar.js';
import { renderHeader } from '../components/header.js';
import { DEFAULT_PAGE_SIZE, paginateArray, renderPagination } from '../components/pagination.js';
import { showToast } from '../components/toast.js';
import { escapeHtml } from '../utils/format.js';

if (!requireAuth()) throw new Error('Unauthorized');

let flaggedAiItems = [];
let flaggedAiPage = 1;

function renderFlaggedAiTable() {
  const tbody = document.getElementById('flaggedAiBody');
  const footer = document.getElementById('flaggedAiFooter');
  if (!tbody) return;
  if (!flaggedAiItems.length) {
    tbody.innerHTML = '<tr><td colspan="4" class="empty-state">No thumbs-down reports yet.</td></tr>';
    renderPagination(footer, {
      page: 1,
      totalPages: 1,
      total: 0,
      label: 'reports',
      onPageChange: () => {},
    });
    return;
  }
  const paged = paginateArray(flaggedAiItems, flaggedAiPage, DEFAULT_PAGE_SIZE);
  flaggedAiPage = paged.page;
  tbody.innerHTML = paged.items
    .map((f) => `
      <tr>
        <td>${escapeHtml(f.sessionId || '')}</td>
        <td>${escapeHtml(f.messageId || '')}</td>
        <td>${escapeHtml(f.comment || '—')}</td>
        <td>${escapeHtml((f.createdAt || '').slice(0, 16).replace('T', ' '))}</td>
      </tr>
    `)
    .join('');
  renderPagination(footer, {
    page: paged.page,
    totalPages: paged.totalPages,
    total: paged.total,
    label: 'reports',
    onPageChange: (next) => {
      flaggedAiPage = next;
      renderFlaggedAiTable();
    },
  });
}

renderSidebar('free-limits');
renderHeader({
  breadcrumb: 'Operations / Free Limits & AI',
  title: 'Free Limits & AI Controls',
  searchPlaceholder: '',
  actionsHtml: `<button type="button" class="btn btn-outline" id="refreshLimitsBtn">Refresh Usage</button>`,
});

async function loadData() {
  try {
    const [snap, aiStats] = await Promise.all([
      apiFetch('/admin/free-limits'),
      apiFetch('/admin/ai/stats').catch(() => ({ flagged: [] })),
    ]);

    const ors = snap.services?.ors || {};
    const nom = snap.services?.nominatim || {};
    const gem = snap.services?.gemini || {};

    document.getElementById('orsUsage').textContent = `${ors.count || 0} / ${ors.limit || 2000}`;
    document.getElementById('nomUsage').textContent = `${nom.count || 0} / ${nom.limit || 2000}`;
    document.getElementById('aiUsage').textContent = `${gem.count || 0} / ${gem.limit || 500}`;
    document.getElementById('cacheRate').textContent = `${snap.cache?.hitRatePct || 0}%`;

    document.getElementById('orsStatus').textContent = snap.fallbacks?.approxDistanceActive
      ? 'Fallback: Approx 1.3× active'
      : 'ORS Directions Active';
    document.getElementById('aiStatus').textContent = snap.switches?.aiEnabled === false
      ? 'Disabled (Kill Switch)'
      : (snap.fallbacks?.aiBusyActive ? 'Busy / FAQ Fallback Active' : 'Gemini Free Active');
    document.getElementById('alert80Banner').style.display = snap.anyAlert80 ? 'block' : 'none';

    const d = snap.config?.delivery || {};
    document.getElementById('dMaxKm').value = d.maxKm ?? 500;
    document.getElementById('dFreeAbove').value = d.freeDeliveryAbove ?? 1200;
    document.getElementById('dFlatFee').value = d.flatDeliveryFee ?? 99;
    document.getElementById('dOrsLimit').value = d.orsDailyLimit ?? 2000;
    document.getElementById('dUrbanSpeed').value = d.urbanSpeedKmh ?? 25;
    document.getElementById('dInterSpeed').value = d.intercitySpeedKmh ?? 40;
    document.getElementById('swRouting').checked = snap.switches?.routingEnabled !== false;
    document.getElementById('swGeo').checked = snap.switches?.geocodingEnabled !== false;

    const ai = snap.config?.ai || aiStats.aiConfig || {};
    const lim = ai.limits || {};
    document.getElementById('swAi').checked = ai.enabled !== false;
    document.getElementById('aiModel').value = ai.model || 'gemini-2.0-flash';
    document.getElementById('aiDailyLimit').value = lim.globalDailyLimit ?? 500;
    document.getElementById('aiUserDaily').value = lim.perUserDaily ?? 15;
    document.getElementById('aiUserMin').value = lim.perUserPerMinute ?? 5;
    document.getElementById('aiPrompt').value = ai.systemPrompt || '';

    flaggedAiItems = aiStats.flagged || [];
    renderFlaggedAiTable();
  } catch (err) {
    showToast(err.message || 'Failed to load free limits', 'error');
  }
}

document.getElementById('saveDeliveryBtn').onclick = async () => {
  try {
    await apiFetch('/admin/free-limits/config', {
      method: 'PATCH',
      body: JSON.stringify({
        delivery: {
          maxKm: Number(document.getElementById('dMaxKm').value || 500),
          freeDeliveryAbove: Number(document.getElementById('dFreeAbove').value || 1200),
          flatDeliveryFee: Number(document.getElementById('dFlatFee').value || 99),
          orsDailyLimit: Number(document.getElementById('dOrsLimit').value || 2000),
          urbanSpeedKmh: Number(document.getElementById('dUrbanSpeed').value || 25),
          intercitySpeedKmh: Number(document.getElementById('dInterSpeed').value || 40),
          routingEnabled: document.getElementById('swRouting').checked,
        },
        map: {
          geocodingEnabled: document.getElementById('swGeo').checked,
        },
      }),
    });
    showToast('Delivery & map limits saved!');
    loadData();
  } catch (err) {
    showToast(err.message, 'error');
  }
};

document.getElementById('saveAiBtn').onclick = async () => {
  try {
    await apiFetch('/admin/ai/config', {
      method: 'PATCH',
      body: JSON.stringify({
        enabled: document.getElementById('swAi').checked,
        model: document.getElementById('aiModel').value.trim(),
        systemPrompt: document.getElementById('aiPrompt').value.trim(),
        limits: {
          globalDailyLimit: Number(document.getElementById('aiDailyLimit').value || 500),
          perUserDaily: Number(document.getElementById('aiUserDaily').value || 15),
          perUserPerMinute: Number(document.getElementById('aiUserMin').value || 5),
        },
      }),
    });
    showToast('AI assistant settings saved!');
    loadData();
  } catch (err) {
    showToast(err.message, 'error');
  }
};

document.getElementById('refreshLimitsBtn').onclick = loadData;
loadData();
