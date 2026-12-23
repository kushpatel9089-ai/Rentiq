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

  const close = () => {
    backdrop.classList.remove('open');
    document.removeEventListener('keydown', onEsc);
  };
  const onEsc = (e) => {
    if (e.key === 'Escape' && backdrop.classList.contains('open')) {
      close();
    }
  };
  document.addEventListener('keydown', onEsc);

  backdrop.querySelector('#modalCloseBtn').onclick = close;
  backdrop.querySelector('#modalCancelBtn').onclick = close;

  // Only close when BOTH mousedown AND click started directly on the backdrop.
  // Prevents closing the modal when selecting text inside an input and dragging out.
  let pointerDownOnBackdrop = false;
  backdrop.onmousedown = (e) => {
    pointerDownOnBackdrop = e.target === backdrop;
  };
  backdrop.onmouseup = (e) => {
    if (pointerDownOnBackdrop && e.target !== backdrop) {
      pointerDownOnBackdrop = false;
    }
  };
  backdrop.onclick = (e) => {
    if (pointerDownOnBackdrop && e.target === backdrop) {
      close();
    }
    pointerDownOnBackdrop = false;
  };

  backdrop.querySelector('#modalConfirmBtn').onclick = async (e) => {
    const btn = e.currentTarget;
    if (btn.disabled) return;
    if (onConfirm) {
      btn.disabled = true;
      try {
        const ok = await onConfirm(backdrop);
        if (ok !== false) close();
      } finally {
        btn.disabled = false;
      }
    } else {
      close();
    }
  };
}
