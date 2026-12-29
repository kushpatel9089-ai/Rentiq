import { escapeHtml } from '../utils/format.js';

/**
 * Zero-dependency HTML5 Canvas Image Cropper with live white In-Card Preview
 * matching the Rentiq Admin theme. Opens above #globalModal (z-index: 12000).
 *
 * @param {object} opts
 * @param {File|Blob|string} opts.source - File, Blob, or CORS-enabled URL
 * @param {string} [opts.mode='product'] - 'product' | 'category' | 'banner'
 * @param {string} [opts.title='Your Product']
 * @param {string} [opts.subtitle='From ₹499/day']
 * @param {string} [opts.fileName='cropped-image.jpg']
 * @returns {Promise<File|null>}
 */
export function openImageCropper({
  source,
  mode = 'product',
  title = 'Preview Title',
  subtitle = 'From ₹499/day',
  fileName = 'rentiq-cropped.jpg',
}) {
  return new Promise((resolve) => {
    const presetRatios = {
      '1:1': 1,
      '4:3': 4 / 3,
      '16:9': 16 / 9,
      '4:5': 4 / 5,
    };
    let ratioKey = mode === 'banner' ? '16:9' : mode === 'category' ? '4:3' : '1:1';
    let fitContain = mode !== 'banner';
    let zoom = 1;
    let rotation = 0;
    let panX = 0;
    let panY = 0;
    let dragging = false;
    let dragStartX = 0;
    let dragStartY = 0;
    let img = null;
    let revokeUrl = null;
    let resolved = false;

    const finish = (file) => {
      if (resolved) return;
      resolved = true;
      document.removeEventListener('keydown', onEsc);
      overlay.remove();
      if (revokeUrl) URL.revokeObjectURL(revokeUrl);
      resolve(file);
    };

    const overlay = document.createElement('div');
    overlay.id = 'rentiqCropperOverlay';
    overlay.style.cssText = [
      'position:fixed', 'inset:0', 'z-index:12000',
      'background:rgba(4,16,52,0.62)', 'backdrop-filter:blur(4px)',
      'display:flex', 'align-items:center', 'justify-content:center',
      'padding:16px', 'font-family:var(--font-sans, sans-serif)',
    ].join(';');

    const cardRadius = mode === 'banner' ? '18px' : '20px';
    const previewInnerHtml = mode === 'banner'
      ? `
        <div style="width:100%;max-width:260px;background:#fff;border-radius:18px;border:2px solid #EBEAF8;overflow:hidden;box-shadow:0 4px 16px rgba(4,16,52,0.08);">
          <div style="position:relative;aspect-ratio:16/9;background:#fff;">
            <canvas id="rcPrevCanvas" style="width:100%;height:100%;display:block;"></canvas>
            <div style="position:absolute;inset:0;background:linear-gradient(90deg,rgba(4,16,52,0.68) 0%,rgba(4,16,52,0.12) 70%);display:flex;flex-direction:column;justify-content:center;padding:12px;">
              <div style="color:#fff;font-weight:800;font-size:13px;line-height:1.15;max-width:75%;">${escapeHtml(title)}</div>
              <div style="color:rgba(255,255,255,0.88);font-size:10px;margin-top:3px;">${escapeHtml(subtitle)}</div>
            </div>
          </div>
        </div>
      `
      : mode === 'category'
      ? `
        <div style="width:130px;padding:10px;background:#EAE0FD;border-radius:20px;display:flex;flex-direction:column;align-items:center;">
          <div style="width:88px;height:88px;background:#fff;border-radius:18px;border:3px solid #8A2BE1;overflow:hidden;box-shadow:0 3px 10px rgba(4,16,52,0.06);">
            <canvas id="rcPrevCanvas" style="width:100%;height:100%;display:block;"></canvas>
          </div>
          <div style="margin-top:6px;font-size:11.5px;font-weight:800;color:#4F2B92;text-align:center;">${escapeHtml(title)}</div>
        </div>
      `
      : `
        <div style="width:176px;padding:10px;background:#fff;border-radius:${cardRadius};border:1.6px solid #EBEAF8;box-shadow:0 4px 16px rgba(4,16,52,0.06);">
          <div style="position:relative;aspect-ratio:1/1;background:#fff;border-radius:14px;overflow:hidden;">
            <canvas id="rcPrevCanvas" style="width:100%;height:100%;display:block;"></canvas>
            <div style="position:absolute;top:4px;right:4px;width:24px;height:24px;border-radius:50%;background:#fff;border:1px solid #ECEEF2;display:flex;align-items:center;justify-content:center;font-size:12px;">♡</div>
          </div>
          <div style="font-size:10px;color:#6B6B73;margin-top:8px;">Starting rate</div>
          <div style="font-size:13px;font-weight:800;color:#041034;margin-top:1px;">${escapeHtml(subtitle)}</div>
          <div style="font-size:11.5px;font-weight:600;color:#192032;margin-top:2px;white-space:nowrap;overflow:hidden;text-overflow:ellipsis;">${escapeHtml(title)}</div>
        </div>
      `;

    overlay.innerHTML = `
      <div role="dialog" aria-modal="true" style="background:#fff;border-radius:24px;border:1px solid #ECEEF2;box-shadow:0 24px 48px rgba(4,16,52,0.25);max-width:760px;width:100%;max-height:92vh;overflow:auto;padding:20px;">
        <div style="display:flex;justify-content:space-between;align-items:center;margin-bottom:12px;">
          <div>
            <h3 style="margin:0;font-size:18px;font-weight:800;color:#041034;">Crop &amp; In-Card Preview</h3>
            <div style="font-size:12px;color:#6B6B73;">Drag to position, zoom or rotate. Output uses crisp pure white (#FFFFFF) background.</div>
          </div>
          <button type="button" id="rcClose" class="icon-btn" aria-label="Close" style="width:34px;height:34px;border-radius:50%;border:1px solid #ECEEF2;background:#F5F6F8;cursor:pointer;font-size:15px;">✕</button>
        </div>

        <div style="display:grid;grid-template-columns:minmax(0,1.4fr) minmax(200px,0.9fr);gap:18px;align-items:start;">
          <div>
            <div style="background:#F5F6F8;border-radius:18px;padding:12px;display:flex;align-items:center;justify-content:center;border:1px solid #ECEEF2;">
              <canvas id="rcCanvas" width="520" height="520" style="width:100%;max-width:380px;max-height:320px;border-radius:16px;border:2.5px solid #1945E6;background:#fff;cursor:grab;touch-action:none;display:block;"></canvas>
            </div>
            <div style="display:flex;flex-wrap:wrap;gap:6px;margin-top:10px;align-items:center;">
              ${Object.keys(presetRatios).map((k) => `
                <button type="button" class="rc-ratio-btn btn btn-sm ${k === ratioKey ? 'btn-dark' : 'btn-outline'}" data-ratio="${k}">${k}</button>
              `).join('')}
              <button type="button" id="rcFitBtn" class="btn btn-sm btn-outline">${fitContain ? 'Fit (White BG)' : 'Fill Frame'}</button>
              <button type="button" id="rcRotateBtn" class="btn btn-sm btn-outline">↻ 90°</button>
              <button type="button" id="rcResetBtn" class="btn btn-sm btn-outline">Reset</button>
            </div>
            <div style="display:flex;align-items:center;gap:10px;margin-top:10px;">
              <span style="font-size:12px;color:#4D4E52;font-weight:600;">Zoom</span>
              <input id="rcZoom" type="range" min="0.5" max="3.5" step="0.02" value="1" style="flex:1;accent-color:#1945E6;">
              <span id="rcZoomVal" style="font-size:12px;font-weight:700;color:#041034;min-width:36px;text-align:right;">1.0×</span>
            </div>
          </div>

          <div style="background:#F5F6F8;border:1px solid #ECEEF2;border-radius:18px;padding:14px;display:flex;flex-direction:column;align-items:center;gap:10px;">
            <div style="font-size:11.5px;font-weight:700;color:#1945E6;text-transform:uppercase;letter-spacing:0.4px;">Live In-Card Preview</div>
            ${previewInnerHtml}
            <div style="font-size:11px;color:#6B6B73;text-align:center;">Exact framing users see on Rentiq app cards.</div>
          </div>
        </div>

        <div style="display:flex;justify-content:flex-end;gap:10px;margin-top:16px;padding-top:12px;border-top:1px solid #ECEEF2;">
          <button type="button" id="rcCancel" class="btn btn-outline">Cancel</button>
          <button type="button" id="rcApply" class="btn btn-dark">Apply Crop &amp; Use Image</button>
        </div>
      </div>
    `;

    document.body.appendChild(overlay);
    overlay.addEventListener('click', (e) => e.stopPropagation());
    overlay.addEventListener('mousedown', (e) => e.stopPropagation());

    const canvas = overlay.querySelector('#rcCanvas');
    const prevCanvas = overlay.querySelector('#rcPrevCanvas');
    const ctx = canvas.getContext('2d');
    const prevCtx = prevCanvas.getContext('2d');
    const zoomInput = overlay.querySelector('#rcZoom');
    const zoomLabel = overlay.querySelector('#rcZoomVal');
    const fitBtn = overlay.querySelector('#rcFitBtn');

    function getOutputDims() {
      const ratio = presetRatios[ratioKey] || 1;
      const base = 900;
      return ratio >= 1
        ? { w: base, h: Math.round(base / ratio) }
        : { w: Math.round(base * ratio), h: base };
    }

    function drawToCanvas(targetCanvas, targetCtx, logicalW, logicalH, showGrid = false) {
      if (targetCanvas.width !== logicalW || targetCanvas.height !== logicalH) {
        targetCanvas.width = logicalW;
        targetCanvas.height = logicalH;
      }
      targetCtx.save();
      targetCtx.fillStyle = '#FFFFFF';
      targetCtx.fillRect(0, 0, logicalW, logicalH);

      if (img) {
        const isRot90 = Math.abs(rotation % 180) === 90;
        const srcW = isRot90 ? img.naturalHeight : img.naturalWidth;
        const srcH = isRot90 ? img.naturalWidth : img.naturalHeight;
        const baseScale = fitContain
          ? Math.min(logicalW / srcW, logicalH / srcH)
          : Math.max(logicalW / srcW, logicalH / srcH);
        const scale = baseScale * zoom;

        targetCtx.translate(logicalW / 2 + panX * (logicalW / 520), logicalH / 2 + panY * (logicalH / 520));
        targetCtx.rotate((rotation * Math.PI) / 180);
        targetCtx.scale(scale, scale);
        targetCtx.imageSmoothingEnabled = true;
        targetCtx.imageSmoothingQuality = 'high';
        targetCtx.drawImage(img, -img.naturalWidth / 2, -img.naturalHeight / 2);
      }
      targetCtx.restore();

      if (showGrid) {
        targetCtx.save();
        targetCtx.strokeStyle = 'rgba(25,69,230,0.22)';
        targetCtx.lineWidth = 1.5;
        for (let i = 1; i <= 2; i++) {
          targetCtx.beginPath();
          targetCtx.moveTo((logicalW * i) / 3, 0);
          targetCtx.lineTo((logicalW * i) / 3, logicalH);
          targetCtx.stroke();
          targetCtx.beginPath();
          targetCtx.moveTo(0, (logicalH * i) / 3);
          targetCtx.lineTo(logicalW, (logicalH * i) / 3);
          targetCtx.stroke();
        }
        targetCtx.restore();
      }
    }

    function renderAll() {
      const ratio = presetRatios[ratioKey] || 1;
      const cw = ratio >= 1 ? 520 : Math.round(520 * ratio);
      const ch = ratio >= 1 ? Math.round(520 / ratio) : 520;
      drawToCanvas(canvas, ctx, cw, ch, true);
      const pw = mode === 'banner' ? 480 : 320;
      const ph = mode === 'banner' ? 270 : mode === 'category' ? 320 : 320;
      drawToCanvas(prevCanvas, prevCtx, pw, ph, false);
    }

    const onEsc = (e) => {
      if (e.key === 'Escape') {
        e.stopPropagation();
        finish(null);
      }
    };
    document.addEventListener('keydown', onEsc);

    overlay.querySelector('#rcClose').onclick = () => finish(null);
    overlay.querySelector('#rcCancel').onclick = () => finish(null);

    overlay.querySelectorAll('.rc-ratio-btn').forEach((btn) => {
      btn.onclick = () => {
        ratioKey = btn.dataset.ratio;
        overlay.querySelectorAll('.rc-ratio-btn').forEach((b) => {
          b.className = `rc-ratio-btn btn btn-sm ${b.dataset.ratio === ratioKey ? 'btn-dark' : 'btn-outline'}`;
        });
        panX = 0;
        panY = 0;
        renderAll();
      };
    });

    fitBtn.onclick = () => {
      fitContain = !fitContain;
      fitBtn.textContent = fitContain ? 'Fit (White BG)' : 'Fill Frame';
      renderAll();
    };

    overlay.querySelector('#rcRotateBtn').onclick = () => {
      rotation = (rotation + 90) % 360;
      panX = 0;
      panY = 0;
      renderAll();
    };

    overlay.querySelector('#rcResetBtn').onclick = () => {
      zoom = 1;
      rotation = 0;
      panX = 0;
      panY = 0;
      zoomInput.value = '1';
      zoomLabel.textContent = '1.0×';
      renderAll();
    };

    zoomInput.oninput = () => {
      zoom = Number(zoomInput.value);
      zoomLabel.textContent = `${zoom.toFixed(1)}×`;
      renderAll();
    };

    canvas.addEventListener('pointerdown', (e) => {
      dragging = true;
      dragStartX = e.clientX;
      dragStartY = e.clientY;
      canvas.style.cursor = 'grabbing';
      canvas.setPointerCapture?.(e.pointerId);
    });
    canvas.addEventListener('pointermove', (e) => {
      if (!dragging) return;
      const dx = (e.clientX - dragStartX) * 1.4;
      const dy = (e.clientY - dragStartY) * 1.4;
      dragStartX = e.clientX;
      dragStartY = e.clientY;
      panX += dx;
      panY += dy;
      renderAll();
    });
    const endDrag = () => {
      dragging = false;
      canvas.style.cursor = 'grab';
    };
    canvas.addEventListener('pointerup', endDrag);
    canvas.addEventListener('pointercancel', endDrag);

    canvas.addEventListener('wheel', (e) => {
      e.preventDefault();
      zoom = Math.max(0.5, Math.min(3.5, zoom - e.deltaY * 0.0015));
      zoomInput.value = String(zoom.toFixed(2));
      zoomLabel.textContent = `${zoom.toFixed(1)}×`;
      renderAll();
    }, { passive: false });

    overlay.querySelector('#rcApply').onclick = () => {
      if (!img) {
        finish(null);
        return;
      }
      const { w, h } = getOutputDims();
      const out = document.createElement('canvas');
      const outCtx = out.getContext('2d');
      drawToCanvas(out, outCtx, w, h, false);
      try {
        out.toBlob((blob) => {
          if (!blob) {
            finish(null);
            return;
          }
          const safeName = fileName.replace(/\.[^.]+$/, '') + '.jpg';
          finish(new File([blob], safeName, { type: 'image/jpeg' }));
        }, 'image/jpeg', 0.92);
      } catch {
        // Cross-origin tainted canvas
        finish(null);
      }
    };

    const loadImg = new Image();
    loadImg.crossOrigin = 'anonymous';
    loadImg.onload = () => {
      img = loadImg;
      renderAll();
    };
    loadImg.onerror = () => {
      finish(null);
    };

    if (typeof source === 'string') {
      loadImg.src = source;
    } else if (source instanceof Blob) {
      revokeUrl = URL.createObjectURL(source);
      loadImg.src = revokeUrl;
    } else {
      finish(null);
    }
  });
}
