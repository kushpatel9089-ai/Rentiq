import { useEffect, useRef } from 'react';

/**
 * Tracks normalized pointer coordinates (-1..1) in a ref to avoid React re-renders on mousemove.
 */
export function usePointerParallax({ enabled = true } = {}) {
  const pointerRef = useRef({ x: 0, y: 0 });

  useEffect(() => {
    if (!enabled || typeof window === 'undefined') {
      pointerRef.current.x = 0;
      pointerRef.current.y = 0;
      return;
    }

    const onMove = (e) => {
      if (e.pointerType && e.pointerType !== 'mouse') return;
      const nx = (e.clientX / window.innerWidth) * 2 - 1;
      const ny = (e.clientY / window.innerHeight) * 2 - 1;
      pointerRef.current.x = Math.max(-1, Math.min(1, nx));
      pointerRef.current.y = Math.max(-1, Math.min(1, ny));
    };

    const onLeave = () => {
      pointerRef.current.x = 0;
      pointerRef.current.y = 0;
    };

    window.addEventListener('pointermove', onMove, { passive: true });
    window.addEventListener('pointerleave', onLeave);
    return () => {
      window.removeEventListener('pointermove', onMove);
      window.removeEventListener('pointerleave', onLeave);
    };
  }, [enabled]);

  return pointerRef;
}
