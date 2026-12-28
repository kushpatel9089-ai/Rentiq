/** @type {import('tailwindcss').Config} */
export default {
  content: ['./index.html', './src/**/*.{js,jsx,ts,tsx}'],
  theme: {
    extend: {
      colors: {
        aurora: {
          bg: '#05060F',
          violet: '#8B5CF6',
          blue: '#3B82F6',
          cyan: '#22D3EE',
          lime: '#C6F432',
          muted: '#A8B3CF',
        },
      },
      fontFamily: {
        sans: ['"Plus Jakarta Sans"', '"Inter"', 'system-ui', '-apple-system', 'sans-serif'],
      },
      boxShadow: {
        'aurora-panel':
          '0 40px 100px rgba(0, 0, 0, 0.72), 0 0 80px rgba(139, 92, 246, 0.16), 0 0 50px rgba(34, 211, 238, 0.08)',
        'aurora-chip':
          '0 18px 42px rgba(0, 0, 0, 0.55), 0 0 24px rgba(139, 92, 246, 0.18)',
        'aurora-btn':
          '0 16px 38px rgba(59, 130, 246, 0.36), 0 0 28px rgba(139, 92, 246, 0.28)',
      },
    },
  },
  plugins: [],
};
