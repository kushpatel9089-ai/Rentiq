import { useEffect, useState } from 'react';

export function useReducedMotionSafe() {
  const [state, setState] = useState(() => {
    if (typeof window === 'undefined') {
      return { reducedMotion: false, isMobile: false, isCompact: false };
    }
    return {
      reducedMotion: window.matchMedia('(prefers-reduced-motion: reduce)').matches,
      isMobile: window.matchMedia('(max-width: 767px)').matches,
      isCompact: window.matchMedia('(max-width: 1120px)').matches,
    };
  });

  useEffect(() => {
    const mqReduce = window.matchMedia('(prefers-reduced-motion: reduce)');
    const mqMobile = window.matchMedia('(max-width: 767px)');
    const mqCompact = window.matchMedia('(max-width: 1120px)');

    const update = () => {
      setState({
        reducedMotion: mqReduce.matches,
        isMobile: mqMobile.matches,
        isCompact: mqCompact.matches,
      });
    };

    update();
    mqReduce.addEventListener('change', update);
    mqMobile.addEventListener('change', update);
    mqCompact.addEventListener('change', update);
    return () => {
      mqReduce.removeEventListener('change', update);
      mqMobile.removeEventListener('change', update);
      mqCompact.removeEventListener('change', update);
    };
  }, []);

  return state;
}
