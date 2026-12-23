import { escapeHtml } from '../utils/format.js';

let activeEscHandler = null;

export function isModalOpen() {
  const backdrop = document.getElementById('globalModal');
  const docViewer = document.getElementById('docViewerModal');
  return Boolean(
    (backdrop && backdrop.classList.contains('open')) ||
    (docViewer && docViewer.classList.contains('open'))
  );
}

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
        <h3 class="card-title">${escapeHtml(title)}</h3>
        <button type="button" class="icon-btn" id="modalCloseBtn" aria-label="Close">✕</button>
      </div>
      <div class="modal-body">${bodyHtml}</div>
      <div class="modal-footer">
        <button type="button" class="btn btn-outline" id="modalCancelBtn">Cancel</button>
        <button type="button" class="btn ${escapeHtml(confirmVariant)}" id="modalConfirmBtn">${escapeHtml(confirmLabel)}</button>
      </div>
    </div>
  `;

  backdrop.classList.add('open');

  // Track whether the user has edited any field so accidental close prompts cleanly.
  let isDirty = false;
  const markDirty = (e) => {
    if (e.target && e.target.closest('.modal-body')) {
      isDirty = true;
    }
  };
  backdrop.oninput = markDirty;
  backdrop.onchange = markDirty;

  // Prevent pointer clicks inside the modal body from triggering document outside-click handlers.
  const modalBox = backdrop.querySelector('.modal-box');
  if (modalBox) {
    modalBox.onmousedown = (e) => e.stopPropagation();
    modalBox.onclick = (e) => e.stopPropagation();
  }

  const forceClose = () => {
    isDirty = false;
    backdrop.classList.remove('open');
    if (activeEscHandler) {
      document.removeEventListener('keydown', activeEscHandler);
      activeEscHandler = null;
    }
    window.dispatchEvent(new CustomEvent('rentiq:modal-closed'));
  };

  const requestClose = () => {
    if (isDirty && !window.confirm('You have unsaved changes. Discard them and close?')) {
      return;
    }
    forceClose();
  };

  if (activeEscHandler) {
    document.removeEventListener('keydown', activeEscHandler);
  }
  const onEsc = (e) => {
    if (e.key === 'Escape' && backdrop.classList.contains('open')) {
      requestClose();
    }
  };
  activeEscHandler = onEsc;
  document.addEventListener('keydown', onEsc);

  backdrop.querySelector('#modalCloseBtn').onclick = requestClose;
  backdrop.querySelector('#modalCancelBtn').onclick = requestClose;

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
      requestClose();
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
        if (ok !== false) forceClose();
      } finally {
        btn.disabled = false;
      }
    } else {
      forceClose();
    }
  };
}
