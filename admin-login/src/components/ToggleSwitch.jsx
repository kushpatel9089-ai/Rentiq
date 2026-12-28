import { motion } from 'framer-motion';

/**
 * Custom accessible animated switch toggle for Remember Me.
 */
export default function ToggleSwitch({ id, checked, onChange, label }) {
  return (
    <div className="inline-flex items-center gap-2.5">
      <button
        id={id}
        type="button"
        role="switch"
        aria-checked={checked}
        onClick={() => onChange(!checked)}
        className={`focus-ring-aurora relative inline-flex h-[22px] w-[40px] shrink-0 cursor-pointer items-center rounded-full border p-[2px] transition-all duration-200 ${
          checked
            ? 'border-transparent bg-gradient-to-r from-[#8B5CF6] via-[#3B82F6] to-[#22D3EE] shadow-[0_0_14px_rgba(34,211,238,0.42)]'
            : 'border-slate-300 bg-slate-200 md:border-white/20 md:bg-white/10'
        }`}
      >
        <motion.span
          animate={{ x: checked ? 18 : 0 }}
          transition={{ type: 'spring', stiffness: 520, damping: 32 }}
          className="h-[16px] w-[16px] rounded-full bg-white shadow-sm"
        />
      </button>
      <label
        htmlFor={id}
        className="cursor-pointer select-none text-[12.5px] font-medium text-slate-600 transition-colors hover:text-slate-900 md:text-[#A8B3CF] md:hover:text-white"
      >
        {label}
      </label>
    </div>
  );
}
