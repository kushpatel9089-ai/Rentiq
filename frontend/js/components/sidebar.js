import { logoutAndRedirect, getAdminProfile } from '../services/api.js';
import { openAdminProfileModal } from './header.js';
import { renderAvatarHtml } from '../utils/avatar.js';
import { escapeHtml } from '../utils/format.js';

const NAV_ITEMS = [
  { id: 'dashboard', label: 'Dashboard', href: 'dashboard.html', icon: '<rect x="3" y="3" width="7" height="7" rx="1.5"/><rect x="14" y="3" width="7" height="7" rx="1.5"/><rect x="3" y="14" width="7" height="7" rx="1.5"/><rect x="14" y="14" width="7" height="7" rx="1.5"/>' },
  { id: 'users', label: 'Users Control', href: 'users.html', icon: '<path d="M16 21v-2a4 4 0 0 0-4-4H6a4 4 0 0 0-4 4v2"/><circle cx="9" cy="7" r="4"/><path d="M22 21v-2a4 4 0 0 0-3-3.87"/><path d="M16 3.13a4 4 0 0 1 0 7.75"/>' },
  { id: 'providers', label: 'Providers Control', href: 'providers.html', icon: '<path d="M12 22s8-4 8-10V5l-8-3-8 3v7c0 6 8 10 8 10z"/><path d="m9 12 2 2 4-4"/>' },
  { id: 'categories', label: 'Manage Categories', href: 'categories.html', icon: '<path d="M4 4h6v6H4zM14 4h6v6h-6zM4 14h6v6H4z"/><circle cx="17" cy="17" r="3"/>' },
  { id: 'products', label: 'Manage Products', href: 'products.html', icon: '<path d="m7.5 4.27 9 5.15"/><path d="M21 8a2 2 0 0 0-1-1.73l-7-4a2 2 0 0 0-2 0l-7 4A2 2 0 0 0 3 8v8a2 2 0 0 0 1 1.73l7 4a2 2 0 0 0 2 0l7-4A2 2 0 0 0 21 16Z"/><path d="m3.3 7 8.7 5 8.7-5"/><path d="M12 22V12"/>' },
  { id: 'listings', label: 'Listings & Catalog', href: 'listings.html', icon: '<path d="M8 6h13M8 12h13M8 18h13M3 6h.01M3 12h.01M3 18h.01"/>' },
  { id: 'orders', label: 'Live Orders', href: 'orders.html', icon: '<circle cx="9" cy="21" r="1"/><circle cx="20" cy="21" r="1"/><path d="M1 1h4l2.68 13.39a2 2 0 0 0 2 1.61h9.72a2 2 0 0 0 2-1.61L23 6H6"/>' },
  { id: 'finance', label: 'Finance & Escrow', href: 'finance.html', icon: '<rect x="2" y="5" width="20" height="14" rx="2"/><path d="M2 10h20"/>' },
  { id: 'disputes', label: 'Disputes & Claims', href: 'disputes.html', icon: '<circle cx="12" cy="12" r="10"/><line x1="12" y1="8" x2="12" y2="12"/><line x1="12" y1="16" x2="12.01" y2="16"/>' },
  { id: 'settings', label: 'Settings & Roles', href: 'settings.html', icon: '<circle cx="12" cy="12" r="3"/><path d="M19.4 15a1.65 1.65 0 0 0 .33 1.82l.06.06a2 2 0 0 1-2.83 2.83l-.06-.06a1.65 1.65 0 0 0-1.82-.33 1.65 1.65 0 0 0-1 1.51V21a2 2 0 0 1-4 0v-.09A1.65 1.65 0 0 0 9 19.4a1.65 1.65 0 0 0-1.82.33l-.06.06a2 2 0 0 1-2.83-2.83l.06-.06a1.65 1.65 0 0 0 .33-1.82 1.65 1.65 0 0 0-1.51-1H3a2 2 0 0 1 0-4h.09A1.65 1.65 0 0 0 4.6 9a1.65 1.65 0 0 0-.33-1.82l-.06-.06a2 2 0 0 1 2.83-2.83l.06.06a1.65 1.65 0 0 0 1.82.33H9a1.65 1.65 0 0 0 1-1.51V3a2 2 0 0 1 4 0v.09a1.65 1.65 0 0 0 1 1.51 1.65 1.65 0 0 0 1.82-.33l.06-.06a2 2 0 0 1 2.83 2.83l-.06.06a1.65 1.65 0 0 0-.33 1.82V9a1.65 1.65 0 0 0 1.51 1H21a2 2 0 0 1 0 4h-.09a1.65 1.65 0 0 0-1.51 1z"/>' },
];

export function renderSidebar(activeId) {
  const host = document.getElementById('sidebarMount');
  if (!host) return;
  const admin = getAdminProfile() || { name: 'Admin', email: '', role: 'admin', avatarUrl: '' };

  host.innerHTML = `
    <div class="sidebar-backdrop" id="sidebarBackdrop"></div>
    <aside class="sidebar" id="appSidebar">
      <div>
        <a class="sidebar-brand" href="dashboard.html" title="Go to Dashboard" style="cursor:pointer;">
          <img src="../assets/logo/rentiq-logo.png" alt="Rentiq" width="34" height="34" style="border-radius:8px;object-fit:cover;">
          <div>
            <div class="sidebar-brand-title">Rentiq Admin</div>
            <div class="sidebar-brand-sub">Control Center</div>
          </div>
        </a>
        <nav class="sidebar-nav">
          ${NAV_ITEMS.map((item) => {
            const active = item.id === activeId ? 'active' : '';
            return `
              <a class="nav-item ${active}" href="${item.href}">
                <span class="nav-item-left">
                  <svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round">${item.icon}</svg>
                  <span>${item.label}</span>
                </span>
              </a>
            `;
          }).join('')}
        </nav>
      </div>
      <div class="sidebar-footer">
        <div class="sidebar-profile">
          <div class="sidebar-profile-left" id="sidebarProfileBtn" role="button" tabindex="0" title="Open Admin Profile" style="cursor:pointer;">
            <span id="sidebarAvatarWrap">${renderAvatarHtml({ url: admin.avatarUrl, name: admin.name, email: admin.email, className: 'sidebar-avatar', size: 34 })}</span>
            <div style="min-width:0">
              <div class="sidebar-user-name">${escapeHtml(admin.name)}</div>
              <div class="sidebar-user-role">${escapeHtml(admin.role === 'super_admin' ? 'Super Admin' : admin.role)}</div>
            </div>
          </div>
          <button type="button" class="logout-icon-btn" id="sidebarLogoutBtn" title="Logout">
            <svg width="16" height="16" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round">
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
}
