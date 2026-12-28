import { useCallback, useEffect, useState } from 'react';
import { MotionConfig } from 'framer-motion';
import AuroraBackground from './components/AuroraBackground.jsx';
import AuroraLoginPanel from './components/AuroraLoginPanel.jsx';
import TopBar from './components/TopBar.jsx';
import { usePointerParallax } from './hooks/usePointerParallax.js';
import { useReducedMotionSafe } from './hooks/useReducedMotionSafe.js';

function detectWebGLSupport() {
  try {
    const canvas = document.createElement('canvas');
    return Boolean(
      window.WebGLRenderingContext &&
        (canvas.getContext('webgl2') || canvas.getContext('webgl'))
    );
  } catch {
    return false;
  }
}

export default function App() {
  const { reducedMotion, isMobile } = useReducedMotionSafe();
  const pointerRef = usePointerParallax({ enabled: !reducedMotion && !isMobile });
  const [parallax, setParallax] = useState({ x: 0, y: 0 });
  const [webglReady, setWebglReady] = useState(true);

  useEffect(() => {
    setWebglReady(detectWebGLSupport());
  }, []);

  // Gentle throttled pointer parallax state for panel + floating 3D chips on desktop.
  useEffect(() => {
    if (reducedMotion || isMobile) {
      setParallax({ x: 0, y: 0 });
      return;
    }
    let raf = 0;
    const onMove = (e) => {
      if (e.pointerType && e.pointerType !== 'mouse') return;
      if (raf) return;
      raf = requestAnimationFrame(() => {
        raf = 0;
        const nx = (e.clientX / window.innerWidth) * 2 - 1;
        const ny = (e.clientY / window.innerHeight) * 2 - 1;
        setParallax({
          x: Math.max(-1, Math.min(1, nx)),
          y: Math.max(-1, Math.min(1, ny)),
        });
      });
    };
    const onLeave = () => setParallax({ x: 0, y: 0 });
    window.addEventListener('pointermove', onMove, { passive: true });
    window.addEventListener('pointerleave', onLeave);
    return () => {
      if (raf) cancelAnimationFrame(raf);
      window.removeEventListener('pointermove', onMove);
      window.removeEventListener('pointerleave', onLeave);
    };
  }, [reducedMotion, isMobile]);

  const handleWebGLFail = useCallback(() => {
    setWebglReady(false);
  }, []);

  return (
    <MotionConfig reducedMotion="user">
      <div className="relative flex min-h-[100dvh] flex-col items-center justify-center overflow-x-hidden bg-[#F4F6FB] px-4 py-8 text-slate-900 md:bg-[#05060F] md:px-8 md:py-7 md:text-white">
        <AuroraBackground reducedMotion={reducedMotion} />
        <TopBar reducedMotion={reducedMotion} />
        <AuroraLoginPanel
          pointerRef={pointerRef}
          parallax={parallax}
          reducedMotion={reducedMotion}
          isMobile={isMobile}
          webglReady={webglReady}
          onWebGLFail={handleWebGLFail}
        />
      </div>
    </MotionConfig>
  );
}
