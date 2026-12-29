import { logoutAndRedirect, getAdminProfile } from '../services/api.js';
import { openAdminProfileModal } from './header.js';
import { renderAvatarHtml } from '../utils/avatar.js';
import { escapeHtml } from '../utils/format.js';
import { loadStrings, t } from '../utils/i18n.js';

const NAV_ITEMS = [
  { id: 'dashboard', key: 'nav.home', fallback: 'Home', href: 'dashboard.html', icon: '<path d="M3 10.5 12 3l9 7.5"/><path d="M5 9.5V20h14V9.5"/>' },
  { id: 'approvals', key: 'nav.approvals', fallback: 'Approvals', href: 'approvals.html', icon: '<path d="m9 12 2 2 4-4"/><rect x="3" y="4" width="18" height="16" rx="2"/>' },
  { id: 'orders', key: 'nav.orders', fallback: 'Orders', href: 'orders.html', icon: '<circle cx="9" cy="21" r="1"/><circle cx="20" cy="21" r="1"/><path d="M1 1h4l2.68 13.39a2 2 0 0 0 2 1.61h9.72a2 2 0 0 0 2-1.61L23 6H6"/>' },
  { id: 'products', key: 'nav.products', fallback: 'Products', href: 'products.html', icon: '<path d="m7.5 4.27 9 5.15"/><path d="M21 8a2 2 0 0 0-1-1.73l-7-4a2 2 0 0 0-2 0l-7 4A2 2 0 0 0 3 8v8a2 2 0 0 0 1 1.73l7 4a2 2 0 0 0 2 0l7-4A2 2 0 0 0 21 16Z"/><path d="m3.3 7 8.7 5 8.7-5"/><path d="M12 22V12"/>' },
  { id: 'users', key: 'nav.people', fallback: 'People', href: 'users.html', icon: '<path d="M16 21v-2a4 4 0 0 0-4-4H6a4 4 0 0 0-4 4v2"/><circle cx="9" cy="7" r="4"/><path d="M22 21v-2a4 4 0 0 0-3-3.87"/><path d="M16 3.13a4 4 0 0 1 0 7.75"/>' },
  { id: 'disputes', key: 'nav.support', fallback: 'Support', href: 'disputes.html', icon: '<path d="M21 15a2 2 0 0 1-2 2H7l-4 4V5a2 2 0 0 1 2-2h14a2 2 0 0 1 2 2z"/>' },
  { id: 'content', key: 'nav.content', fallback: 'Content', href: 'content.html', icon: '<rect x="3" y="4" width="18" height="16" rx="2"/><path d="M3 10h18"/><path d="M9 10v10"/>' },
  { id: 'settings', key: 'nav.settings', fallback: 'Settings', href: 'settings.html', icon: '<circle cx="12" cy="12" r="3"/><path d="M19.4 15a1.65 1.65 0 0 0 .33 1.82l.06.06a2 2 0 0 1-2.83 2.83l-.06-.06a1.65 1.65 0 0 0-1.82-.33 1.65 1.65 0 0 0-1 1.51V21a2 2 0 0 1-4 0v-.09A1.65 1.65 0 0 0 9 19.4a1.65 1.65 0 0 0-1.82.33l-.06.06a2 2 0 0 1-2.83-2.83l.06-.06a1.65 1.65 0 0 0 .33-1.82 1.65 1.65 0 0 0-1.51-1H3a2 2 0 0 1 0-4h.09A1.65 1.65 0 0 0 4.6 9a1.65 1.65 0 0 0-.33-1.82l-.06-.06a2 2 0 0 1 2.83-2.83l.06.06a1.65 1.65 0 0 0 1.82.33H9a1.65 1.65 0 0 0 1-1.51V3a2 2 0 0 1 4 0v.09a1.65 1.65 0 0 0 1 1.51 1.65 1.65 0 0 0 1.82-.33l.06-.06a2 2 0 0 1 2.83 2.83l-.06.06a1.65 1.65 0 0 0-.33 1.82V9a1.65 1.65 0 0 0 1.51 1H21a2 2 0 0 1 0 4h-.09a1.65 1.65 0 0 0-1.51 1z"/>' },
];

const ROLE_LABELS = {
  super_admin: 'Owner / Main Admin',
  admin: 'Admin',
  kyc_officer: 'ID Checker',
  finance_ops: 'Money Helper',
  support_lead: 'Support Helper',
};

const ALIAS_ACTIVE = {
  providers: 'users',
  categories: 'content',
  listings: 'approvals',
  finance: 'approvals',
  activity: 'settings',
};

export function renderSidebar(activeId) {
  const host = document.getElementById('sidebarMount');
  if (!host) return;
  const normalizedActive = ALIAS_ACTIVE[activeId] || activeId;
  const admin = getAdminProfile() || { name: 'Admin', email: '', role: 'admin', avatarUrl: '' };

  const paint = () => {
    host.innerHTML = `
      <div class="sidebar-backdrop" id="sidebarBackdrop"></div>
      <aside class="sidebar" id="appSidebar">
        <div>
          <a class="sidebar-brand" href="dashboard.html" title="Go to Home" style="cursor:pointer;">
            <img src="../assets/logo/rentiq-logo.png" alt="Rentiq" width="36" height="36" style="border-radius:10px;object-fit:cover;">
            <div>
              <div class="sidebar-brand-title">${escapeHtml(t('appTitle', 'Rentiq Admin'))}</div>
              <div class="sidebar-brand-sub">${escapeHtml(t('appSubtitle', 'Simple Control Center'))}</div>
            </div>
          </a>
          <nav class="sidebar-nav" aria-label="Main menu">
            ${NAV_ITEMS.map((item) => {
              const active = item.id === normalizedActive ? 'active' : '';
              return `
                <a class="nav-item ${active}" href="${item.href}">
                  <span class="nav-item-left">
                    <svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.9" stroke-linecap="round" stroke-linejoin="round">${item.icon}</svg>
                    <span>${escapeHtml(t(item.key, item.fallback))}</span>
                  </span>
                </a>
              `;
            }).join('')}
          </nav>
        </div>
        <div class="sidebar-footer">
          <div class="sidebar-profile">
            <div class="sidebar-profile-left" id="sidebarProfileBtn" role="button" tabindex="0" title="Open your profile" style="cursor:pointer;">
              <span id="sidebarAvatarWrap">${renderAvatarHtml({ url: admin.avatarUrl, name: admin.name, email: admin.email, className: 'sidebar-avatar', size: 36 })}</span>
              <div style="min-width:0">
                <div class="sidebar-user-name">${escapeHtml(admin.name)}</div>
                <div class="sidebar-user-role">${escapeHtml(ROLE_LABELS[admin.role] || 'Admin')}</div>
              </div>
            </div>
            <button type="button" class="logout-icon-btn" id="sidebarLogoutBtn" title="${escapeHtml(t('nav.logout', 'Sign out'))}" aria-label="${escapeHtml(t('nav.logout', 'Sign out'))}">
              <svg width="18" height="18" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round">
                <path d="M9 21H5a2 2 0 0 1-2-2V5a2 2 0 0 1 2-2h4"/><polyline points="16 17 21 12 16 7"/><line x1="21" y1="12" x2="9" y2="12"/>
              </svg>
            </button>
          </div>
        </div>
      </aside>
    `;

    host.querySelector('#sidebarBackdrop').onclick = () => {
      host.querySelector('#appSidebar')?.classList.remove('open');
      host.querySelector('#sidebarBackdrop')?.classList.remove('open');
    };

    const profileTrigger = host.querySelector('#sidebarProfileBtn');
    if (profileTrigger) {
      profileTrigger.addEventListener('click', () => openAdminProfileModal());
      profileTrigger.addEventListener('keydown', (e) => {
        if (e.key === 'Enter' || e.key === ' ') {
          e.preventDefault();
          openAdminProfileModal();
        }
      });
    }

    host.querySelector('#sidebarLogoutBtn').addEventListener('click', () => {
      logoutAndRedirect();
    });
  };

  paint();
  loadStrings().then(() => paint()).catch(() => {});
}
