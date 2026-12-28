import { useEffect, useState } from 'react';
import { AnimatePresence, motion, useAnimationControls } from 'framer-motion';
import { AlertCircle, CheckCircle2, Eye, EyeOff, Lock, Mail, ShieldCheck, X } from 'lucide-react';
import {
  checkExistingSession,
  friendlyAuthError,
  isValidEmail,
  loadRememberedEmail,
  prewarmBackend,
  requestPasswordReset,
  signInAdmin,
} from '../services/authService.js';
import AuroraButton from './AuroraButton.jsx';
import CarouselScene3D from './CarouselScene3D.jsx';
import FloatingLabelInput from './FloatingLabelInput.jsx';
import FloatingStatChips from './FloatingStatChips.jsx';
import ToggleSwitch from './ToggleSwitch.jsx';
import WebGLErrorBoundary from './WebGLErrorBoundary.jsx';

export default function AuroraLoginPanel({
  pointerRef,
  parallax,
  reducedMotion,
  isMobile,
  webglReady,
  onWebGLFail,
}) {
  const [email, setEmail] = useState(() => loadRememberedEmail().email);
  const [password, setPassword] = useState('');
  const [remember, setRemember] = useState(() => loadRememberedEmail().remember);
  const [showPassword, setShowPassword] = useState(false);

  const [emailError, setEmailError] = useState('');
  const [passwordError, setPasswordError] = useState('');
  const [banner, setBanner] = useState({ message: '', type: 'error' });

  const [submitStatus, setSubmitStatus] = useState('idle');
  const [loadingLabel, setLoadingLabel] = useState('Signing in...');
  const [resetBusy, setResetBusy] = useState(false);
  const shakeControls = useAnimationControls();

  useEffect(() => {
    const reasonParam = new URLSearchParams(window.location.search).get('reason');
    if (reasonParam === 'inactivity') {
      setBanner({
        message: 'You were logged out due to inactivity. Please sign in again.',
        type: 'error',
      });
    } else if (reasonParam === 'session_expired' || reasonParam === 'session_revoked') {
      setBanner({ message: 'Session expired, please log in again.', type: 'error' });
    } else if (reasonParam === 'unauthorized') {
      setBanner({
        message: 'Access denied: Admin privileges are required.',
        type: 'error',
      });
    }

    prewarmBackend();
    checkExistingSession({
      onExpired: (msg) => setBanner({ message: msg, type: 'error' }),
    });
  }, []);

  const triggerShake = () => {
    if (!reducedMotion) {
      shakeControls.start({
        x: [0, -10, 10, -8, 8, -4, 4, 0],
        transition: { duration: 0.42, ease: 'easeInOut' },
      });
    }
  };

  const handleEmailChange = (e) => {
    const val = e.target.value;
    setEmail(val);
    if (emailError && (!val.trim() || isValidEmail(val.trim()))) {
      setEmailError('');
    }
  };

  const handlePasswordChange = (e) => {
    const val = e.target.value;
    setPassword(val);
    if (passwordError && val.length >= 6) {
      setPasswordError('');
    }
  };

  const handleClearEmail = () => {
    setEmail('');
    setEmailError('');
    document.getElementById('emailInput')?.focus();
  };

  const handleForgotPassword = async () => {
    const trimmed = email.trim();
    setBanner({ message: '', type: 'error' });
    if (!trimmed || !isValidEmail(trimmed)) {
      setEmailError('Enter a valid admin email address to receive a reset link.');
      setBanner({
        message: 'Please enter your Admin Email above, then click Forgot Password.',
        type: 'error',
      });
      triggerShake();
      document.getElementById('emailInput')?.focus();
      return;
    }
    setEmailError('');
    setResetBusy(true);
    try {
      const msg = await requestPasswordReset(trimmed);
      setBanner({ message: msg, type: 'success' });
    } catch (err) {
      setBanner({ message: friendlyAuthError(err), type: 'error' });
      triggerShake();
    } finally {
      setResetBusy(false);
    }
  };

  const handleSubmit = async (e) => {
    e.preventDefault();
    if (submitStatus !== 'idle') return;
    setBanner({ message: '', type: 'error' });

    const trimmedEmail = email.trim();
    let valid = true;

    if (!trimmedEmail) {
      setEmailError('Admin email is required.');
      valid = false;
    } else if (!isValidEmail(trimmedEmail)) {
      setEmailError('Please enter a valid email address.');
      valid = false;
    } else {
      setEmailError('');
    }

    if (!password) {
      setPasswordError('Password is required.');
      valid = false;
    } else if (password.length < 6) {
      setPasswordError('Password must be at least 6 characters.');
      valid = false;
    } else {
      setPasswordError('');
    }

    if (!valid) {
      triggerShake();
      return;
    }

    setSubmitStatus('loading');
    setLoadingLabel('Signing in...');

    try {
      await signInAdmin({
        email: trimmedEmail,
        password,
        remember,
        onProgress: (msg) => setLoadingLabel(msg),
      });
      setSubmitStatus('success');
      setBanner({
        message: 'Signed in successfully! Redirecting to Control Center...',
        type: 'success',
      });
      setTimeout(() => {
        window.location.replace('pages/dashboard.html');
      }, 650);
    } catch (err) {
      setSubmitStatus('idle');
      setBanner({ message: friendlyAuthError(err), type: 'error' });
      triggerShake();
    }
  };

  const emailTrimmed = email.trim();
  const panelTx = reducedMotion || isMobile ? 0 : parallax.x * 6;
  const panelTy = reducedMotion || isMobile ? 0 : parallax.y * 4;

  return (
    <div className="relative z-10 mx-auto w-full max-w-[1220px]">
      {/* Floating 3D Stat Chips around outer perimeter of the desktop glass panel */}
      <FloatingStatChips reducedMotion={reducedMotion} parallax={parallax} />

      <motion.div
        initial={reducedMotion ? false : { opacity: 0, y: 20, scale: 0.98 }}
        animate={{ opacity: 1, y: 0, scale: 1 }}
        transition={{ duration: 0.65, ease: [0.22, 1, 0.36, 1] }}
      >
        <div
          style={{
            transform: `translate3d(${panelTx}px, ${panelTy}px, 0)`,
            transition: 'transform 220ms ease-out',
          }}
        >
          <motion.div animate={shakeControls}>
        {/* Outer thin glowing border on desktop/tablet; crisp white elevated card on mobile */}
        <div className="mx-auto w-full max-w-[440px] rounded-[28px] bg-white p-0 shadow-[0_24px_64px_rgba(15,23,42,0.09)] ring-1 ring-slate-200/80 md:aurora-glass-border-glow md:max-w-none md:rounded-[33px] md:p-[1.5px] md:shadow-aurora-panel md:ring-0">
          <div className="grid grid-cols-1 overflow-hidden rounded-[28px] bg-white md:aurora-glass-panel md:min-h-[590px] md:grid-cols-[58%_42%] md:rounded-[31.5px] md:bg-transparent lg:min-h-[620px] lg:grid-cols-[60%_40%]">
            {/* Left 60% — Aurora Glass Visuals & 3D Orbiting Carousel (desktop/tablet only) */}
            <section
              aria-label="Rentiq Rental Showcase"
              className="relative hidden flex-col justify-between overflow-hidden border-r border-white/[0.08] p-8 md:flex lg:p-11"
            >
              {/* Subtle internal aurora ambient sheen behind carousel */}
              <div
                className="pointer-events-none absolute inset-0"
                style={{
                  background:
                    'radial-gradient(ellipse 68% 58% at 50% 60%, rgba(139,92,246,0.16) 0%, rgba(34,211,238,0.08) 45%, transparent 74%)',
                }}
                aria-hidden="true"
              />

              {/* Headline & tagline */}
              <motion.div
                initial={reducedMotion ? false : { opacity: 0, y: 14 }}
                animate={{ opacity: 1, y: 0 }}
                transition={{ duration: 0.6, delay: 0.12, ease: [0.22, 1, 0.36, 1] }}
                className="relative z-20"
              >
                <h1 className="m-0 text-[34px] font-extrabold leading-[1.06] tracking-[-0.032em] text-white lg:text-[44px]">
                  Rent Smart. Live{' '}
                  <span className="aurora-gradient-text">Better</span>.
                </h1>
                <p className="mt-3 max-w-[540px] text-[14px] leading-relaxed text-[#A8B3CF] lg:text-[15px]">
                  Unified Control Over Users, Providers &amp; Escrow. Everything in One Place.
                </p>
              </motion.div>

              {/* 3D Orbiting Carousel Stage (unblurred, razor-sharp!) */}
              <div className="relative z-20 -mx-4 -mb-4 mt-2 flex-1 min-h-[340px] lg:min-h-[390px]">
                {!isMobile && webglReady ? (
                  <WebGLErrorBoundary
                    onError={onWebGLFail}
                    fallback={
                      <div className="flex h-full items-center justify-center p-6">
                        <img
                          src="/assets/images/rentiq-devices-hero.jpg"
                          alt="Rentiq rental items showcase"
                          className="max-h-[340px] w-auto object-contain mix-blend-lighten"
                          style={{
                            maskImage: 'radial-gradient(ellipse 52% 52% at 50% 50%, #000 68%, transparent 100%)',
                            WebkitMaskImage: 'radial-gradient(ellipse 52% 52% at 50% 50%, #000 68%, transparent 100%)',
                          }}
                        />
                      </div>
                    }
                  >
                    <CarouselScene3D
                      pointerRef={pointerRef}
                      reducedMotion={reducedMotion}
                      onContextLost={onWebGLFail}
                    />
                  </WebGLErrorBoundary>
                ) : (
                  <div className="flex h-full items-center justify-center p-6">
                    <img
                      src="/assets/images/rentiq-devices-hero.jpg"
                      alt="Rentiq rental items showcase"
                      className="max-h-[340px] w-auto object-contain mix-blend-lighten"
                      style={{
                        maskImage: 'radial-gradient(ellipse 52% 52% at 50% 50%, #000 68%, transparent 100%)',
                        WebkitMaskImage: 'radial-gradient(ellipse 52% 52% at 50% 50%, #000 68%, transparent 100%)',
                      }}
                    />
                  </div>
                )}
              </div>

              {/* Subtle item legend */}
              <div className="relative z-20 flex flex-wrap items-center gap-x-4 gap-y-1 text-[11px] font-medium tracking-[0.06em] uppercase text-[#A8B3CF]/80">
                <span>Laptop</span>
                <span className="text-[#C6F432]">•</span>
                <span>Camera</span>
                <span className="text-[#22D3EE]">•</span>
                <span>Phone</span>
                <span className="text-[#8B5CF6]">•</span>
                <span>Headphones</span>
                <span className="text-[#3B82F6]">•</span>
                <span>Smartwatch</span>
              </div>
            </section>

            {/* Right 40% — Clean Spacious Login Form (Sole View on Mobile Light Theme) */}
            <main className="relative z-20 flex flex-col justify-center px-7 py-10 sm:px-9 md:px-9 md:py-12 lg:px-12 lg:py-14">
              {/* Mobile-only clean logo & brand header on light background */}
              <div className="mb-7 flex flex-col items-center text-center md:hidden">
                <div className="mb-3 h-14 w-14 rounded-[16px] p-[2px] shadow-md" style={{ background: 'linear-gradient(135deg, #8B5CF6, #3B82F6, #22D3EE)' }}>
                  <img
                    src="/assets/logo/rentiq-logo.png"
                    alt="Rentiq"
                    className="h-full w-full rounded-[14px] bg-[#05060F] object-cover"
                  />
                </div>
                <div className="text-[18px] font-extrabold tracking-tight text-slate-900">Rentiq</div>
                <div className="text-[12px] font-medium text-slate-500">Admin Control Center</div>
              </div>

              {/* Desktop/tablet clean form heading */}
              <div className="mb-8">
                <h2 className="m-0 text-center text-[24px] font-extrabold tracking-[-0.025em] text-slate-900 md:text-left md:text-[28px] md:text-white">
                  Sign in
                </h2>
                <p className="mt-2 text-center text-[13.5px] leading-relaxed text-slate-500 md:text-left md:text-[#A8B3CF]">
                  Enter your credentials to access the control center.
                </p>
              </div>

              {/* Status Banner */}
              <AnimatePresence initial={false}>
                {banner.message && (
                  <motion.div
                    key={banner.message}
                    role="alert"
                    aria-live="polite"
                    initial={{ opacity: 0, y: -6, height: 0 }}
                    animate={{ opacity: 1, y: 0, height: 'auto' }}
                    exit={{ opacity: 0, y: -6, height: 0 }}
                    transition={{ duration: 0.2 }}
                    className="mb-5 overflow-hidden"
                  >
                    <div
                      className={`flex items-start gap-2.5 rounded-[14px] border px-3.5 py-3 text-[12.5px] font-medium leading-snug ${
                        banner.type === 'success'
                          ? 'border-emerald-200 bg-emerald-50 text-emerald-800 md:border-emerald-400/40 md:bg-emerald-500/15 md:text-emerald-100'
                          : 'border-rose-200 bg-rose-50 text-rose-700 md:border-rose-400/40 md:bg-rose-500/15 md:text-rose-100'
                      }`}
                    >
                      {banner.type === 'success' ? (
                        <CheckCircle2 className="mt-0.5 h-4 w-4 shrink-0 text-emerald-600 md:text-emerald-300" />
                      ) : (
                        <AlertCircle className="mt-0.5 h-4 w-4 shrink-0 text-rose-500 md:text-rose-300" />
                      )}
                      <span>{banner.message}</span>
                    </div>
                  </motion.div>
                )}
              </AnimatePresence>

              <form onSubmit={handleSubmit} noValidate>
                <FloatingLabelInput
                  id="emailInput"
                  label="Admin Email / ID"
                  type="email"
                  value={email}
                  onChange={handleEmailChange}
                  autoComplete="email"
                  icon={<Mail className="h-[18px] w-[18px]" />}
                  error={emailError}
                  valid={Boolean(emailTrimmed) && isValidEmail(emailTrimmed)}
                  rightAction={
                    email ? (
                      <button
                        type="button"
                        onClick={handleClearEmail}
                        aria-label="Clear email"
                        className="focus-ring-aurora rounded-lg p-1.5 text-slate-400 transition-colors hover:bg-slate-100 hover:text-slate-700 md:text-[#A8B3CF] md:hover:bg-white/10 md:hover:text-white"
                      >
                        <X className="h-4 w-4" />
                      </button>
                    ) : null
                  }
                />

                <FloatingLabelInput
                  id="passwordInput"
                  label="Password"
                  type={showPassword ? 'text' : 'password'}
                  value={password}
                  onChange={handlePasswordChange}
                  autoComplete="current-password"
                  icon={<Lock className="h-[18px] w-[18px]" />}
                  error={passwordError}
                  valid={password.length >= 6}
                  rightAction={
                    <button
                      type="button"
                      onClick={() => setShowPassword((prev) => !prev)}
                      aria-label={showPassword ? 'Hide password' : 'Show password'}
                      aria-pressed={showPassword}
                      className="focus-ring-aurora rounded-lg p-1.5 text-slate-400 transition-colors hover:bg-slate-100 hover:text-slate-700 md:text-[#A8B3CF] md:hover:bg-white/10 md:hover:text-white"
                    >
                      {showPassword ? (
                        <EyeOff className="h-[18px] w-[18px]" />
                      ) : (
                        <Eye className="h-[18px] w-[18px]" />
                      )}
                    </button>
                  }
                />

                <div className="mb-7 mt-1 flex flex-wrap items-center justify-between gap-3">
                  <ToggleSwitch
                    id="rememberMeSwitch"
                    checked={remember}
                    onChange={setRemember}
                    label="Remember Me"
                  />

                  <button
                    type="button"
                    onClick={handleForgotPassword}
                    disabled={resetBusy}
                    className="focus-ring-aurora rounded px-1 py-0.5 text-[12.5px] font-semibold text-blue-600 transition-colors hover:text-violet-600 hover:underline disabled:cursor-not-allowed disabled:opacity-60 md:text-[#22D3EE] md:hover:text-[#C6F432]"
                  >
                    {resetBusy ? 'Sending link...' : 'Forgot Password?'}
                  </button>
                </div>

                <AuroraButton status={submitStatus} label={loadingLabel} />
              </form>

              <div className="mt-7 flex items-center justify-center gap-1.5 text-center text-[11.5px] text-slate-500 md:justify-start md:text-[#A8B3CF]/85">
                <ShieldCheck
                  className="h-3.5 w-3.5 shrink-0 text-emerald-600 md:text-[#C6F432]"
                  aria-hidden="true"
                />
                <span>Encrypted admin access • All sessions audited</span>
              </div>
            </main>
          </div>
        </div>
          </motion.div>
        </div>
      </motion.div>
    </div>
  );
}
