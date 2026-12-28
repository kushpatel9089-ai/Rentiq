import { useState } from 'react';

/**
 * Accessible floating-label input adapted for desktop aurora dark glass and mobile light surface.
 */
export default function FloatingLabelInput({
  id,
  label,
  type = 'text',
  value,
  onChange,
  autoComplete,
  icon,
  error,
  valid,
  rightAction,
}) {
  const [focused, setFocused] = useState(false);
  const floated = focused || String(value || '').length > 0;
  const errorId = `${id}-error`;

  return (
    <div className="mb-5">
      <div
        className={`relative flex items-center rounded-[16px] border transition-all duration-200 ${
          error
            ? 'border-rose-500/80 bg-rose-50/70 shadow-[0_0_0_3px_rgba(244,63,94,0.14)] md:bg-rose-950/20 md:shadow-[0_0_0_3px_rgba(244,63,94,0.18)]'
            : focused
            ? 'border-blue-600 bg-white shadow-[0_0_0_4px_rgba(59,130,246,0.14)] md:border-[#22D3EE]/85 md:bg-[#0B0F26]/80 md:shadow-[0_0_0_3px_rgba(34,211,238,0.20),0_0_24px_rgba(139,92,246,0.22)]'
            : valid
            ? 'border-emerald-500/60 bg-white md:border-emerald-400/55 md:bg-[#0B0F26]/55'
            : 'border-slate-300/90 bg-white hover:border-slate-400 md:border-white/15 md:bg-white/[0.045] md:hover:border-white/28'
        }`}
      >
        <span
          className={`pointer-events-none absolute left-4 inline-flex transition-colors duration-200 ${
            error
              ? 'text-rose-500 md:text-rose-400'
              : focused
              ? 'text-blue-600 md:text-[#22D3EE]'
              : 'text-slate-400 md:text-[#A8B3CF]'
          }`}
          aria-hidden="true"
        >
          {icon}
        </span>

        <input
          id={id}
          type={type}
          value={value}
          onChange={onChange}
          onFocus={() => setFocused(true)}
          onBlur={() => setFocused(false)}
          placeholder=" "
          autoComplete={autoComplete}
          required
          aria-invalid={Boolean(error)}
          aria-describedby={error ? errorId : undefined}
          className="aurora-input peer h-[58px] w-full rounded-[16px] bg-transparent pl-12 pr-12 pt-4 text-[14.5px] font-medium text-slate-900 focus:outline-none md:text-white"
        />

        <label
          htmlFor={id}
          className={`pointer-events-none absolute left-12 origin-left transition-all duration-200 ${
            floated
              ? 'top-[9px] text-[10.5px] font-bold tracking-[0.03em]'
              : 'top-1/2 -translate-y-1/2 text-[14px] font-medium'
          } ${
            error
              ? 'text-rose-500 md:text-rose-300'
              : focused
              ? 'text-blue-600 md:text-[#22D3EE]'
              : floated
              ? 'text-slate-500 md:text-[#C4B5FD]'
              : 'text-slate-400 md:text-[#A8B3CF]'
          }`}
        >
          {label}
        </label>

        {rightAction && <div className="absolute right-3 flex items-center">{rightAction}</div>}
      </div>

      {error && (
        <p
          id={errorId}
          role="alert"
          className="mt-1.5 pl-1 text-[11.5px] font-medium text-rose-600 md:text-rose-300"
        >
          {error}
        </p>
      )}
    </div>
  );
}
