export default function AuroraBackground({ reducedMotion }) {
  return (
    <div
      className="pointer-events-none fixed inset-0 z-0 hidden overflow-hidden bg-[#05060F] md:block"
      aria-hidden="true"
    >
      {/* Pure feathered radial/conic aurora waves — no heavy blur filter passes for silky 60fps */}
      <div
        className={`absolute -left-[20%] -top-[28%] h-[92vh] w-[92vw] ${
          reducedMotion ? 'opacity-70' : 'aurora-wave-1'
        }`}
        style={{
          background:
            'radial-gradient(ellipse 52% 42% at 45% 45%, rgba(139,92,246,0.58) 0%, rgba(59,130,246,0.28) 38%, rgba(5,6,15,0) 74%)',
        }}
      />

      <div
        className={`absolute -bottom-[30%] -right-[18%] h-[96vh] w-[92vw] ${
          reducedMotion ? 'opacity-65' : 'aurora-wave-2'
        }`}
        style={{
          background:
            'radial-gradient(ellipse 54% 44% at 55% 55%, rgba(34,211,238,0.48) 0%, rgba(59,130,246,0.34) 36%, rgba(5,6,15,0) 74%)',
        }}
      />

      <div
        className={`absolute left-[8%] top-[8%] h-[78vh] w-[86vw] ${
          reducedMotion ? 'opacity-50' : 'aurora-wave-3'
        }`}
        style={{
          background:
            'radial-gradient(ellipse 50% 24% at 50% 50%, rgba(139,92,246,0.36) 0%, rgba(34,211,238,0.32) 42%, rgba(5,6,15,0) 76%)',
        }}
      />

      {/* Subtle electric-lime aurora glow echoing the Rentiq logo */}
      <div
        className={`absolute -bottom-[10%] left-[4%] h-[58vh] w-[58vw] ${
          reducedMotion ? 'opacity-30' : 'aurora-wave-lime'
        }`}
        style={{
          background:
            'radial-gradient(ellipse 46% 38% at 45% 55%, rgba(198,244,50,0.34) 0%, rgba(34,211,238,0.14) 40%, rgba(5,6,15,0) 74%)',
        }}
      />

      {/* Ultra-fine starfield dot field + gentle edge vignette */}
      <div className="aurora-star-grid absolute inset-0 opacity-35" />
      <div
        className="absolute inset-0"
        style={{
          background:
            'radial-gradient(ellipse 92% 88% at 50% 50%, rgba(5,6,15,0.0) 0%, rgba(5,6,15,0.62) 100%)',
        }}
      />
    </div>
  );
}
