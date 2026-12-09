import { clearSession, getAdminProfile } from '../services/api.js';

const NAV_ITEMS = [
  { id: 'dashboard', label: 'Dashboard', href: 'dashboard.html', icon: '<rect x="3" y="3" width="7" height="7" rx="1.5"/><rect x="14" y="3" width="7" height="7" rx="1.5"/><rect x="3" y="14" width="7" height="7" rx="1.5"/><rect x="14" y="14" width="7" height="7" rx="1.5"/>' },
  { id: 'users', label: 'Users Control', href: 'users.html', icon: '<path d="M16 21v-2a4 4 0 0 0-4-4H6a4 4 0 0 0-4 4v2"/><circle cx="9" cy="7" r="4"/><path d="M22 21v-2a4 4 0 0 0-3-3.87"/><path d="M16 3.13a4 4 0 0 1 0 7.75"/>' },
  { id: 'providers', label: 'Providers Control', href: 'providers.html', icon: '<path d="M12 22s8-4 8-10V5l-8-3-8 3v7c0 6 8 10 8 10z"/><path d="m9 12 2 2 4-4"/>' },
  { id: 'listings', label: 'Listings & Catalog', href: 'listings.html', badge: '04', badgeClass: '', icon: '<path d="M8 6h13M8 12h13M8 18h13M3 6h.01M3 12h.01M3 18h.01"/>' },
  { id: 'orders', label: 'Live Orders', href: 'orders.html', badge: '42', badgeClass: '', icon: '<circle cx="9" cy="21" r="1"/><circle cx="20" cy="21" r="1"/><path d="M1 1h4l2.68 13.39a2 2 0 0 0 2 1.61h9.72a2 2 0 0 0 2-1.61L23 6H6"/>' },
  { id: 'finance', label: 'Finance & Escrow', href: 'finance.html', icon: '<rect x="2" y="5" width="20" height="14" rx="2"/><path d="M2 10h20"/>' },
  { id: 'disputes', label: 'Disputes & Claims', href: 'disputes.html', badge: '6', badgeClass: 'lavender', icon: '<circle cx="12" cy="12" r="10"/><line x1="12" y1="8" x2="12" y2="12"/><line x1="12" y1="16" x2="12.01" y2="16"/>' },
  { id: 'settings', label: 'Settings & Roles', href: 'settings.html', icon: '<circle cx="12" cy="12" r="3"/><path d="M19.4 15a1.65 1.65 0 0 0 .33 1.82l.06.06a2 2 0 0 1-2.83 2.83l-.06-.06a1.65 1.65 0 0 0-1.82-.33 1.65 1.65 0 0 0-1 1.51V21a2 2 0 0 1-4 0v-.09A1.65 1.65 0 0 0 9 19.4a1.65 1.65 0 0 0-1.82.33l-.06.06a2 2 0 0 1-2.83-2.83l.06-.06a1.65 1.65 0 0 0 .33-1.82 1.65 1.65 0 0 0-1.51-1H3a2 2 0 0 1 0-4h.09A1.65 1.65 0 0 0 4.6 9a1.65 1.65 0 0 0-.33-1.82l-.06-.06a2 2 0 0 1 2.83-2.83l.06.06a1.65 1.65 0 0 0 1.82.33H9a1.65 1.65 0 0 0 1-1.51V3a2 2 0 0 1 4 0v.09a1.65 1.65 0 0 0 1 1.51 1.65 1.65 0 0 0 1.82-.33l.06-.06a2 2 0 0 1 2.83 2.83l-.06.06a1.65 1.65 0 0 0-.33 1.82V9a1.65 1.65 0 0 0 1.51 1H21a2 2 0 0 1 0 4h-.09a1.65 1.65 0 0 0-1.51 1z"/>' },
];

export function renderSidebar(activeId) {
  const host = document.getElementById('sidebarMount');
  if (!host) return;
  const admin = getAdminProfile() || { name: 'Aarav Shah', role: 'Super Admin' };

  host.innerHTML = `
    <aside class="sidebar" id="appSidebar">
      <div>
        <div class="sidebar-brand">
          <img src="../assets/logo/rentlux-logo.svg" alt="RentLux" width="34" height="34">
          <div>
            <div class="sidebar-brand-title">RentLux Admin</div>
            <div class="sidebar-brand-sub">Control Center</div>
          </div>
        </div>
        <nav class="sidebar-nav">
          ${NAV_ITEMS.map((item) => {
            const active = item.id === activeId ? 'active' : '';
            const badge = item.badge
              ? `<span class="nav-badge ${item.badgeClass || ''}">${item.badge}</span>`
              : '';
            return `
              <a class="nav-item ${active}" href="${item.href}">
                <span class="nav-item-left">
                  <svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round">${item.icon}</svg>
                  <span>${item.label}</span>
                </span>
                ${badge}
              </a>
            `;
          }).join('')}
        </nav>
      </div>
      <div class="sidebar-footer">
        <div class="sidebar-profile">
          <div class="sidebar-profile-left">
            <img class="sidebar-avatar" src="../assets/images/avatars/farhan.svg" alt="${admin.name}">
            <div style="min-width:0">
              <div class="sidebar-user-name">${admin.name}</div>
              <div class="sidebar-user-role">${admin.role === 'super_admin' ? 'Super Admin' : admin.role}</div>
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

  host.querySelector('#sidebarLogoutBtn').addEventListener('click', () => {
    clearSession();
    window.location.href = '../index.html';
  });
}
