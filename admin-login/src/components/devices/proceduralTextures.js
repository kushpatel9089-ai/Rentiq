import * as THREE from 'three';

function makeCanvas(w, h) {
  const canvas = document.createElement('canvas');
  canvas.width = w;
  canvas.height = h;
  return [canvas, canvas.getContext('2d')];
}

export function createLaptopScreenTexture() {
  const [canvas, ctx] = makeCanvas(512, 320);
  const bg = ctx.createLinearGradient(0, 0, 512, 320);
  bg.addColorStop(0, '#070A1A');
  bg.addColorStop(0.5, '#1D1B5E');
  bg.addColorStop(1, '#092B5C');
  ctx.fillStyle = bg;
  ctx.fillRect(0, 0, 512, 320);

  // Flowing purple-blue-cyan silk ribbons
  const drawWave = (yOffset, color1, color2, amp, phase) => {
    ctx.beginPath();
    ctx.moveTo(0, 320);
    for (let x = 0; x <= 512; x += 8) {
      const y = yOffset + Math.sin((x / 512) * Math.PI * 2.2 + phase) * amp;
      ctx.lineTo(x, y);
    }
    ctx.lineTo(512, 320);
    ctx.closePath();
    const g = ctx.createLinearGradient(0, yOffset - amp, 512, yOffset + amp + 110);
    g.addColorStop(0, color1);
    g.addColorStop(1, color2);
    ctx.fillStyle = g;
    ctx.fill();
  };

  drawWave(118, 'rgba(124,58,237,0.88)', 'rgba(37,99,235,0.18)', 44, 0.2);
  drawWave(165, 'rgba(37,99,235,0.78)', 'rgba(34,211,238,0.18)', 38, 1.8);
  drawWave(215, 'rgba(34,211,238,0.58)', 'rgba(124,58,237,0.14)', 30, 3.1);

  // Subtle top bar & glowing UI cards
  ctx.fillStyle = 'rgba(255,255,255,0.10)';
  ctx.fillRect(28, 22, 130, 12);
  ctx.fillStyle = 'rgba(34,211,238,0.55)';
  ctx.beginPath();
  ctx.arc(470, 28, 5, 0, Math.PI * 2);
  ctx.fill();

  const tex = new THREE.CanvasTexture(canvas);
  tex.colorSpace = THREE.SRGBColorSpace;
  tex.needsUpdate = true;
  return tex;
}

export function createKeyboardTexture() {
  const [canvas, ctx] = makeCanvas(512, 256);
  ctx.fillStyle = '#0F1426';
  ctx.fillRect(0, 0, 512, 256);

  // Keyboard well
  ctx.fillStyle = '#070B18';
  ctx.beginPath();
  ctx.roundRect(26, 20, 460, 134, 8);
  ctx.fill();

  // Key rows
  for (let row = 0; row < 5; row++) {
    const cols = row === 4 ? 10 : 14;
    const gap = 5;
    const y = 30 + row * 23;
    const keyW = (438 - gap * (cols - 1)) / cols;
    for (let col = 0; col < cols; col++) {
      const x = 37 + col * (keyW + gap);
      ctx.fillStyle = '#18203A';
      ctx.beginPath();
      ctx.roundRect(x, y, keyW, 18, 3);
      ctx.fill();
      ctx.strokeStyle = 'rgba(124, 58, 237, 0.35)';
      ctx.lineWidth = 0.8;
      ctx.stroke();
    }
  }

  // Trackpad
  ctx.fillStyle = '#161D36';
  ctx.beginPath();
  ctx.roundRect(178, 170, 156, 68, 8);
  ctx.fill();
  ctx.strokeStyle = 'rgba(34, 211, 238, 0.25)';
  ctx.lineWidth = 1.5;
  ctx.stroke();

  const tex = new THREE.CanvasTexture(canvas);
  tex.colorSpace = THREE.SRGBColorSpace;
  return tex;
}

export function createPhoneScreenTexture() {
  const [canvas, ctx] = makeCanvas(256, 512);
  const g = ctx.createLinearGradient(0, 0, 256, 512);
  g.addColorStop(0, '#101433');
  g.addColorStop(0.45, '#5B21B6');
  g.addColorStop(0.78, '#1D4ED8');
  g.addColorStop(1, '#0891B2');
  ctx.fillStyle = g;
  ctx.fillRect(0, 0, 256, 512);

  // Soft glowing orb
  const orb = ctx.createRadialGradient(135, 220, 10, 135, 220, 145);
  orb.addColorStop(0, 'rgba(34, 211, 238, 0.65)');
  orb.addColorStop(0.5, 'rgba(124, 58, 237, 0.35)');
  orb.addColorStop(1, 'rgba(7, 10, 26, 0)');
  ctx.fillStyle = orb;
  ctx.fillRect(0, 0, 256, 512);

  // Dynamic island
  ctx.fillStyle = '#050712';
  ctx.beginPath();
  ctx.roundRect(88, 18, 80, 22, 11);
  ctx.fill();

  // Minimal app tiles
  ctx.fillStyle = 'rgba(255,255,255,0.16)';
  ctx.beginPath();
  ctx.roundRect(24, 340, 208, 62, 16);
  ctx.fill();
  ctx.beginPath();
  ctx.roundRect(24, 418, 98, 56, 14);
  ctx.fill();
  ctx.beginPath();
  ctx.roundRect(134, 418, 98, 56, 14);
  ctx.fill();

  const tex = new THREE.CanvasTexture(canvas);
  tex.colorSpace = THREE.SRGBColorSpace;
  return tex;
}

export function createWatchFaceTexture() {
  const [canvas, ctx] = makeCanvas(256, 256);
  ctx.fillStyle = '#060916';
  ctx.fillRect(0, 0, 256, 256);

  const cx = 128;
  const cy = 128;

  // Concentric neon activity rings
  const rings = [
    { r: 88, color: '#7C3AED', start: -1.4, end: 3.7 },
    { r: 68, color: '#2563EB', start: -1.2, end: 2.8 },
    { r: 48, color: '#22D3EE', start: -1.5, end: 4.1 },
  ];
  rings.forEach(({ r, color, start, end }) => {
    ctx.beginPath();
    ctx.arc(cx, cy, r, 0, Math.PI * 2);
    ctx.strokeStyle = 'rgba(255,255,255,0.08)';
    ctx.lineWidth = 11;
    ctx.stroke();

    ctx.beginPath();
    ctx.arc(cx, cy, r, start, end);
    ctx.strokeStyle = color;
    ctx.lineCap = 'round';
    ctx.lineWidth = 11;
    ctx.shadowColor = color;
    ctx.shadowBlur = 12;
    ctx.stroke();
    ctx.shadowBlur = 0;
  });

  // Minimal clock dots
  ctx.fillStyle = '#FFFFFF';
  ctx.beginPath();
  ctx.arc(cx, cy, 8, 0, Math.PI * 2);
  ctx.fill();

  const tex = new THREE.CanvasTexture(canvas);
  tex.colorSpace = THREE.SRGBColorSpace;
  return tex;
}

export function createPlatformDiscTexture() {
  const [canvas, ctx] = makeCanvas(512, 512);
  const cx = 256;
  const cy = 256;

  const bg = ctx.createRadialGradient(cx, cy, 12, cx, cy, 256);
  bg.addColorStop(0, 'rgba(124, 58, 237, 0.42)');
  bg.addColorStop(0.45, 'rgba(37, 99, 235, 0.24)');
  bg.addColorStop(0.76, 'rgba(34, 211, 238, 0.16)');
  bg.addColorStop(1, 'rgba(7, 10, 26, 0.92)');
  ctx.fillStyle = bg;
  ctx.fillRect(0, 0, 512, 512);

  // Polar grid lines
  ctx.strokeStyle = 'rgba(34, 211, 238, 0.22)';
  ctx.lineWidth = 1.5;
  [58, 104, 152, 198, 236].forEach((r) => {
    ctx.beginPath();
    ctx.arc(cx, cy, r, 0, Math.PI * 2);
    ctx.stroke();
  });

  ctx.strokeStyle = 'rgba(124, 58, 237, 0.24)';
  for (let i = 0; i < 16; i++) {
    const a = (i / 16) * Math.PI * 2;
    ctx.beginPath();
    ctx.moveTo(cx + Math.cos(a) * 58, cy + Math.sin(a) * 58);
    ctx.lineTo(cx + Math.cos(a) * 238, cy + Math.sin(a) * 238);
    ctx.stroke();
  }

  const tex = new THREE.CanvasTexture(canvas);
  tex.colorSpace = THREE.SRGBColorSpace;
  return tex;
}

export function createParticleSpriteTexture() {
  const [canvas, ctx] = makeCanvas(64, 64);
  const g = ctx.createRadialGradient(32, 32, 0, 32, 32, 32);
  g.addColorStop(0, 'rgba(255,255,255,1)');
  g.addColorStop(0.32, 'rgba(255,255,255,0.75)');
  g.addColorStop(0.7, 'rgba(255,255,255,0.16)');
  g.addColorStop(1, 'rgba(255,255,255,0)');
  ctx.fillStyle = g;
  ctx.fillRect(0, 0, 64, 64);
  const tex = new THREE.CanvasTexture(canvas);
  tex.needsUpdate = true;
  return tex;
}
