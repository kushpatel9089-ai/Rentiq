import { motion } from 'framer-motion';
import { Store, Users } from 'lucide-react';

const CHIPS = [
  {
    id: 'users',
    label: '10K+ Users',
    icon: Users,
    dot: 'bg-[#22D3EE] shadow-[0_0_10px_#22D3EE]',
    pos: 'left-8 -top-5 xl:left-10',
    floatY: [0, -5, 0],
    duration: 5.4,
    delay: 0,
    depth: 14,
  },
  {
    id: 'providers',
    label: '5K+ Providers',
    icon: Store,
    dot: 'bg-[#8B5CF6] shadow-[0_0_10px_#8B5CF6]',
    pos: 'left-10 -bottom-5 xl:left-12',
    floatY: [0, 5, 0],
    duration: 6.2,
    delay: 0.7,
    depth: 18,
  },
  {
    id: 'rating',
    label: '4.9★ Rating',
    icon: null,
    dot: 'bg-[#C6F432] shadow-[0_0_10px_#C6F432]',
    pos: 'right-10 -top-5 xl:right-12',
    floatY: [0, -5, 0],
    duration: 5.8,
    delay: 0.35,
    depth: 16,
  },
];

/**
 * Floating 3D frosted glass metric chips orbiting the perimeter of the centered panel.
 * Anchored along the top/bottom panel edges so they never collide with headline or form text.
 */
export default function FloatingStatChips({ reducedMotion, parallax = { x: 0, y: 0 } }) {
  return (
    <div className="pointer-events-none hidden md:block" aria-label="Platform highlights">
      {CHIPS.map((chip) => {
        const Icon = chip.icon;
        const tx = reducedMotion ? 0 : parallax.x * chip.depth;
        const ty = reducedMotion ? 0 : parallax.y * (chip.depth * 0.55);

        return (
          <motion.div
            key={chip.id}
            initial={reducedMotion ? false : { opacity: 0, scale: 0.9 }}
            animate={{ opacity: 1, scale: 1 }}
            transition={{ duration: 0.55, delay: 0.25 + chip.delay * 0.25, ease: [0.22, 1, 0.36, 1] }}
            className={`absolute z-30 ${chip.pos}`}
            style={{
              transform: `translate3d(${tx}px, ${ty}px, 0)`,
              transition: 'transform 160ms ease-out',
            }}
          >
            <motion.div
              animate={reducedMotion ? undefined : { y: chip.floatY }}
              transition={{
                duration: chip.duration,
                repeat: Infinity,
                ease: 'easeInOut',
                delay: chip.delay,
              }}
              className="aurora-glass-chip flex items-center gap-2 rounded-full px-4 py-1.5 text-[12px] font-bold text-white shadow-aurora-chip"
            >
              <span className={`h-2 w-2 rounded-full ${chip.dot}`} aria-hidden="true" />
              {Icon && <Icon className="h-3.5 w-3.5 text-slate-200" aria-hidden="true" />}
              <span className="whitespace-nowrap tracking-[-0.01em]">{chip.label}</span>
            </motion.div>
          </motion.div>
        );
      })}
    </div>
  );
}
