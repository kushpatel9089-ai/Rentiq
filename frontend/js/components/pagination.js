export const DEFAULT_PAGE_SIZE = 5;

export function paginateArray(items = [], page = 1, pageSize = DEFAULT_PAGE_SIZE) {
  const list = Array.isArray(items) ? items : [];
  const size = Math.max(1, Number(pageSize || DEFAULT_PAGE_SIZE));
  const total = list.length;
  const totalPages = Math.max(1, Math.ceil(total / size));
  const safePage = Math.min(Math.max(1, Number(page || 1)), totalPages);
  const start = (safePage - 1) * size;
  return {
    items: list.slice(start, start + size),
    page: safePage,
    totalPages,
    total,
  };
}

function buildPageWindow(current, totalPages) {
  if (totalPages <= 7) {
    return Array.from({ length: totalPages }, (_, i) => i + 1);
  }
  const pages = [1];
  const start = Math.max(2, current - 1);
  const end = Math.min(totalPages - 1, current + 1);
  if (start > 2) pages.push('...');
  for (let p = start; p <= end; p += 1) pages.push(p);
  if (end < totalPages - 1) pages.push('...');
  pages.push(totalPages);
  return pages;
}

export function renderPagination(
  container,
  { page = 1, totalPages = 1, total = 0, label = 'items', onPageChange }
) {
  if (!container) return;
  const safeTotal = Math.max(0, Number(total || 0));
  const safeTotalPages = Math.max(1, Number(totalPages || 1));
  const safePage = Math.min(Math.max(1, Number(page || 1)), safeTotalPages);
  const tokens = buildPageWindow(safePage, safeTotalPages);

  const pageButtons = tokens
    .map((tok) => {
      if (tok === '...') {
        return `<span class="page-ellipsis" aria-hidden="true">…</span>`;
      }
      const isActive = tok === safePage;
      return `<button type="button" class="page-btn ${isActive ? 'active' : ''}" data-page="${tok}" ${isActive ? 'aria-current="page"' : ''}>${tok}</button>`;
    })
    .join('');

  container.innerHTML = `
    <span>Page ${safePage} of ${safeTotalPages} (${safeTotal.toLocaleString('en-IN')} ${label})</span>
    <div class="pagination" role="navigation" aria-label="Pagination for ${label}">
      <button type="button" class="page-btn" data-page="${safePage - 1}" ${safePage <= 1 ? 'disabled' : ''}>Previous</button>
      ${pageButtons}
      <button type="button" class="page-btn" data-page="${safePage + 1}" ${safePage >= safeTotalPages ? 'disabled' : ''}>Next</button>
    </div>
  `;

  container.querySelectorAll('.page-btn[data-page]').forEach((btn) => {
    btn.onclick = () => {
      const next = Number(btn.dataset.page);
      if (next >= 1 && next <= safeTotalPages && next !== safePage && typeof onPageChange === 'function') {
        onPageChange(next);
      }
    };
  });
}
