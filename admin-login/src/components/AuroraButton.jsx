import { AnimatePresence, motion } from 'framer-motion';
import { ArrowRight, CheckCircle2, Loader2 } from 'lucide-react';

export default function AuroraButton({ status = 'idle', label }) {
  const isLoading = status === 'loading';
  const isSuccess = status === 'success';
  const disabled = isLoading || isSuccess;

  return (
    <motion.button
      type="submit"
      disabled={disabled}
      whileHover={disabled ? undefined : { y: -1.5, scale: 1.01 }}
      whileTap={disabled ? undefined : { y: 0.5, scale: 0.985 }}
      transition={{ type: 'spring', stiffness: 420, damping: 24 }}
      className={`shine-sweep-btn focus-ring-aurora relative flex h-[54px] w-full items-center justify-center overflow-hidden rounded-[16px] text-[15px] font-bold tracking-[0.01em] text-white transition-all duration-250 disabled:cursor-not-allowed ${
        isSuccess
          ? 'bg-gradient-to-r from-emerald-500 via-teal-500 to-cyan-500 shadow-[0_14px_34px_rgba(16,185,129,0.42)]'
          : 'bg-gradient-to-r from-[#8B5CF6] via-[#3B82F6] to-[#22D3EE] shadow-aurora-btn hover:shadow-[0_20px_48px_rgba(34,211,238,0.34),0_0_32px_rgba(139,92,246,0.42)] disabled:opacity-80'
      }`}
    >
      <AnimatePresence mode="wait" initial={false}>
        {isLoading ? (
          <motion.span
            key="loading"
            initial={{ opacity: 0, y: 6 }}
            animate={{ opacity: 1, y: 0 }}
            exit={{ opacity: 0, y: -6 }}
            transition={{ duration: 0.16 }}
            className="inline-flex items-center gap-2.5"
          >
            <Loader2 className="h-4 w-4 animate-spin" aria-hidden="true" />
            <span>{label || 'Signing in...'}</span>
          </motion.span>
        ) : isSuccess ? (
          <motion.span
            key="success"
            initial={{ opacity: 0, scale: 0.85 }}
            animate={{ opacity: 1, scale: 1 }}
            exit={{ opacity: 0 }}
            transition={{ type: 'spring', stiffness: 380, damping: 22 }}
            className="inline-flex items-center gap-2"
          >
            <CheckCircle2 className="h-5 w-5" aria-hidden="true" />
            <span>Authenticated • Entering</span>
          </motion.span>
        ) : (
          <motion.span
            key="idle"
            initial={{ opacity: 0, y: 4 }}
            animate={{ opacity: 1, y: 0 }}
            exit={{ opacity: 0, y: -4 }}
            transition={{ duration: 0.16 }}
            className="inline-flex items-center gap-2"
          >
            <span>Sign In to Control Center</span>
            <ArrowRight className="h-4 w-4" aria-hidden="true" />
          </motion.span>
        )}
      </AnimatePresence>
    </motion.button>
  );
}
