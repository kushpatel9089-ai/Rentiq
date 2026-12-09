export function openModal({ title, bodyHtml, confirmLabel = 'Confirm', confirmVariant = 'btn-dark', onConfirm }) {
  let backdrop = document.getElementById('globalModal');
  if (!backdrop) {
    backdrop = document.createElement('div');
    backdrop.id = 'globalModal';
    backdrop.className = 'modal-backdrop';
    document.body.appendChild(backdrop);
  }

  backdrop.innerHTML = `
    <div class="modal-box" role="dialog" aria-modal="true">
      <div class="modal-header">
        <h3 class="card-title">${title}</h3>
        <button type="button" class="icon-btn" id="modalCloseBtn" aria-label="Close">✕</button>
      </div>
      <div class="modal-body">${bodyHtml}</div>
      <div class="modal-footer">
        <button type="button" class="btn btn-outline" id="modalCancelBtn">Cancel</button>
        <button type="button" class="btn ${confirmVariant}" id="modalConfirmBtn">${confirmLabel}</button>
      </div>
    </div>
  `;

  backdrop.classList.add('open');

  const close = () => backdrop.classList.remove('open');
  backdrop.querySelector('#modalCloseBtn').onclick = close;
  backdrop.querySelector('#modalCancelBtn').onclick = close;
  backdrop.onclick = (e) => {
    if (e.target === backdrop) close();
  };
  backdrop.querySelector('#modalConfirmBtn').onclick = async () => {
    if (onConfirm) {
      const ok = await onConfirm(backdrop);
      if (ok !== false) close();
    } else {
      close();
    }
  };
}
