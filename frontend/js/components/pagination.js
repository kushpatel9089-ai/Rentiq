export function renderPagination(container, { page, totalPages, total, label = 'items', onPageChange }) {
  if (!container) return;
  const pages = [];
  for (let p = 1; p <= totalPages; p += 1) {
    pages.push(p);
  }

  container.innerHTML = `
    <span>Page ${page} of ${totalPages} (${total.toLocaleString('en-IN')} ${label})</span>
    <div class="pagination">
      <button type="button" class="page-btn" data-page="${page - 1}" ${page <= 1 ? 'disabled' : ''}>&lt; Prev</button>
      ${pages.map((p) => `<button type="button" class="page-btn ${p === page ? 'active' : ''}" data-page="${p}">${p}</button>`).join('')}
      <button type="button" class="page-btn" data-page="${page + 1}" ${page >= totalPages ? 'disabled' : ''}>Next &gt;</button>
    </div>
  `;

  container.querySelectorAll('.page-btn[data-page]').forEach((btn) => {
    btn.onclick = () => {
      const next = Number(btn.dataset.page);
      if (next >= 1 && next <= totalPages && next !== page) {
        onPageChange(next);
      }
    };
  });
}
