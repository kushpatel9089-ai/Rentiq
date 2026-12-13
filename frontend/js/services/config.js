// Runtime configuration for Rentiq Admin Frontend
const isLocalhost = ['localhost', '127.0.0.1'].includes(window.location.hostname);

export const APP_CONFIG = {
  // Replace the production URL with your live Render Web Service URL after deploy
  apiBaseUrl:
    window.RENTIQ_API_URL || window.RENTLUX_API_URL ||
    (isLocalhost
      ? 'http://127.0.0.1:8000/api/v1'
      : 'https://rentlux-admin-api.onrender.com/api/v1'),

  firebaseConfig: {
    apiKey: 'AIzaSyBjJpRX-fzlD62hdtp4ArmwCQ1yK8cQS8I',
    authDomain: 'rentiq-8220f.firebaseapp.com',
    projectId: 'rentiq-8220f',
    storageBucket: 'rentiq-8220f.firebasestorage.app',
    messagingSenderId: '8627158144',
    appId: '1:8627158144:web:799c973f3f9cd04c427a65',
    measurementId: 'G-GQR7375K1W',
  },
};
