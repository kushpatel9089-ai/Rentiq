import { motion } from 'framer-motion';

export default function TopBar({ reducedMotion }) {
  return (
    <motion.header
      initial={reducedMotion ? false : { opacity: 0, y: -12 }}
      animate={{ opacity: 1, y: 0 }}
      transition={{ duration: 0.55, ease: [0.22, 1, 0.36, 1] }}
      className="relative z-20 mx-auto hidden w-full max-w-[1220px] items-center justify-between px-2 pb-8 pt-1 md:flex"
    >
      {/* Left: Brand logo + name */}
      <div className="flex items-center gap-3">
        <div
          className="h-10 w-10 rounded-[12px] p-[1.5px]"
          style={{
            background: 'linear-gradient(135deg, #8B5CF6 0%, #3B82F6 50%, #22D3EE 80%, #C6F432 100%)',
            boxShadow: '0 0 24px rgba(139, 92, 246, 0.42)',
          }}
        >
          <img
            src="/assets/logo/rentiq-logo.png"
            alt="Rentiq Logo"
            className="h-full w-full rounded-[10.5px] bg-[#05060F] object-cover"
          />
        </div>
        <div className="leading-tight">
          <div className="text-[19px] font-extrabold tracking-[-0.02em] text-white">Rentiq</div>
          <div className="text-[11px] font-medium tracking-[0.02em] text-[#A8B3CF]">
            Admin Control Center
          </div>
        </div>
      </div>

      {/* Right: Next-Gen Rental Platform pill */}
      <div className="aurora-glass-chip inline-flex items-center gap-2 rounded-full px-4 py-1.5 text-[12px] font-semibold tracking-[0.01em] text-slate-100 shadow-[0_8px_24px_rgba(0,0,0,0.35)]">
        <span
          className="h-2 w-2 rounded-full bg-[#C6F432] shadow-[0_0_10px_#C6F432]"
          aria-hidden="true"
        />
        <span>Next-Gen Rental Platform</span>
      </div>
    </motion.header>
  );
}
