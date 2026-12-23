import { escapeHtml } from '../utils/format.js';

/**
 * Open an interactive Document Viewer modal supporting images (zoom, rotate, download, new tab)
 * and PDFs (embedded iframe).
 */
export function openDocViewer({ title, url }) {
  const safeUrl = String(url || '').trim();
  if (!safeUrl || !/^(https?:\/\/|\.\.\/assets\/|blob:)/i.test(safeUrl)) return;
  let backdrop = document.getElementById('docViewerModal');
  if (!backdrop) {
    backdrop = document.createElement('div');
    backdrop.id = 'docViewerModal';
    backdrop.className = 'modal-backdrop';
    document.body.appendChild(backdrop);
  }

  const isPdf = String(url).toLowerCase().includes('.pdf');
  let zoom = 1;
  let rotation = 0;

  backdrop.innerHTML = `
    <div class="modal-box" style="max-width:740px;" role="dialog" aria-modal="true">
      <div class="modal-header">
        <h3 class="card-title">${escapeHtml(title || 'Document Preview')}</h3>
        <div style="display:flex;align-items:center;gap:6px;">
          ${!isPdf ? `
            <button type="button" class="btn btn-outline btn-sm" id="dvZoomOut">−</button>
            <button type="button" class="btn btn-outline btn-sm" id="dvZoomIn">+</button>
            <button type="button" class="btn btn-outline btn-sm" id="dvRotate">↻ Rotate</button>
          ` : ''}
          <a href="${escapeHtml(url)}" target="_blank" rel="noopener" class="btn btn-outline btn-sm">Open Tab ↗</a>
          <a href="${escapeHtml(url)}" download class="btn btn-dark btn-sm">Download</a>
          <button type="button" class="icon-btn" id="dvCloseBtn" aria-label="Close">✕</button>
        </div>
      </div>
      <div style="background:var(--bg-page);border:1px solid var(--border-subtle);border-radius:10px;height:440px;overflow:auto;display:flex;align-items:center;justify-content:center;padding:12px;">
        ${isPdf
          ? `<iframe src="${escapeHtml(url)}" style="width:100%;height:100%;border:none;border-radius:6px;"></iframe>`
          : `<img id="dvImg" src="${escapeHtml(url)}" alt="${escapeHtml(title)}" style="max-width:100%;max-height:100%;object-fit:contain;transition:transform 0.15s ease;">`
        }
        <div id="dvError" style="display:none;color:var(--status-rejected-text);font-size:13px;text-align:center;">
          Failed to load document file. Please check Storage permissions or try opening in a new tab.
        </div>
      </div>
    </div>
  `;

  backdrop.classList.add('open');
  const close = () => backdrop.classList.remove('open');
  backdrop.querySelector('#dvCloseBtn').onclick = close;
  let downOnBackdrop = false;
  backdrop.onmousedown = (e) => {
    downOnBackdrop = e.target === backdrop;
  };
  backdrop.onclick = (e) => {
    if (downOnBackdrop && e.target === backdrop) close();
    downOnBackdrop = false;
  };

  const img = backdrop.querySelector('#dvImg');
  if (img) {
    const applyTransform = () => {
      img.style.transform = `scale(${zoom}) rotate(${rotation}deg)`;
    };
    img.onerror = () => {
      img.style.display = 'none';
      backdrop.querySelector('#dvError').style.display = 'block';
    };
    backdrop.querySelector('#dvZoomIn').onclick = () => {
      zoom = Math.min(3, zoom + 0.25);
      applyTransform();
    };
    backdrop.querySelector('#dvZoomOut').onclick = () => {
      zoom = Math.max(0.5, zoom - 0.25);
      applyTransform();
    };
    backdrop.querySelector('#dvRotate').onclick = () => {
      rotation = (rotation + 90) % 360;
      applyTransform();
    };
  }
}
