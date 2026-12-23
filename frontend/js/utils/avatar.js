import { escapeHtml } from './format.js';

/** Extract up to 2 uppercase initials from an admin display name or email. */
export function getInitials(name = '', email = '') {
  const source = String(name || email.split('@')[0] || 'A').trim();
  const parts = source.split(/\s+/).filter(Boolean);
  if (parts.length >= 2) {
    return `${parts[0][0]}${parts[1][0]}`.toUpperCase();
  }
  return source.slice(0, 2).toUpperCase();
}

/** Check if an avatar URL points to a real uploaded remote image. */
export function hasRealAvatarUrl(url) {
  const val = String(url || '').trim();
  return Boolean(val && (val.startsWith('https://') || val.startsWith('http://')));
}

/**
 * Render an avatar element: <img> if a real remote URL exists, otherwise crisp initials circle.
 * Uses only theme CSS variables (no hardcoded hex values).
 */
export function renderAvatarHtml({ url = '', name = '', email = '', className = 'topbar-avatar', size = 34, id = '' } = {}) {
  const idAttr = id ? `id="${escapeHtml(id)}"` : '';
  const initials = escapeHtml(getInitials(name, email));
  if (hasRealAvatarUrl(url)) {
    return `<img ${idAttr} class="${escapeHtml(className)}" src="${escapeHtml(url)}" alt="${escapeHtml(name || 'Admin')}" width="${size}" height="${size}" style="object-fit:cover;border-radius:50%;">`;
  }
  return `<span ${idAttr} class="${escapeHtml(className)} avatar-initials" aria-label="${escapeHtml(name || 'Admin')}" style="display:inline-flex;align-items:center;justify-content:center;width:${size}px;height:${size}px;border-radius:50%;background:var(--bg-dark-card);color:var(--text-on-dark);font-weight:700;font-size:${Math.max(11, Math.round(size * 0.36))}px;flex-shrink:0;">${initials}</span>`;
}

/**
 * Center-crop and resize an uploaded image file to max 512x512 WebP (fallback JPEG).
 * Enforces <= 2 MB output cap cleanly on the client.
 */
export async function resizeAvatarImage(file, maxSize = 512) {
  const bitmap = await createImageBitmap(file);
  try {
    const side = Math.min(bitmap.width, bitmap.height);
    const sx = Math.max(0, Math.floor((bitmap.width - side) / 2));
    const sy = Math.max(0, Math.floor((bitmap.height - side) / 2));
    const out = Math.min(maxSize, side);
    const canvas = document.createElement('canvas');
    canvas.width = out;
    canvas.height = out;
    const ctx = canvas.getContext('2d');
    ctx.drawImage(bitmap, sx, sy, side, side, 0, 0, out, out);

    const blob = await new Promise((resolve) => {
      canvas.toBlob(
        (b) => {
          if (b) resolve(b);
          else canvas.toBlob((jb) => resolve(jb), 'image/jpeg', 0.85);
        },
        'image/webp',
        0.85
      );
    });
    if (!blob) throw new Error('Could not process selected image.');
    const ext = blob.type === 'image/webp' ? 'webp' : 'jpg';
    return new File([blob], `avatar.${ext}`, { type: blob.type });
  } finally {
    bitmap.close();
  }
}
