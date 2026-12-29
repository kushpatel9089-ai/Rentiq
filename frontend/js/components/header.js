import { apiFetch, logoutAndRedirect, getAdminProfile, updateAdminProfile } from '../services/api.js';
import { openModal } from './modal.js';
import { showToast } from './toast.js';
import { hasRealAvatarUrl, renderAvatarHtml, resizeAvatarImage } from '../utils/avatar.js';
import { escapeHtml, formatDateIST } from '../utils/format.js';
import { getLang, setLang, showHelpBubble } from '../utils/i18n.js';

export function openAdminProfileModal() {
  const current = getAdminProfile() || { name: 'Admin', email: '', role: 'admin', avatarUrl: '' };
  const initialAvatarUrl = hasRealAvatarUrl(current.avatarUrl) ? current.avatarUrl : '';
  let uploadedAvatarUrl = initialAvatarUrl;
  let uploadingAvatar = false;

  openModal({
    title: 'Admin Profile',
    bodyHtml: `
      <div style="display:flex;align-items:center;gap:14px;margin-bottom:14px;">
        <span id="modalAvatarWrap">${renderAvatarHtml({ url: uploadedAvatarUrl, name: current.name, email: current.email, className: 'modal-avatar', size: 64 })}</span>
        <div>
          <div style="display:flex;gap:8px;flex-wrap:wrap;align-items:center;">
            <label class="btn btn-outline btn-sm" id="uploadAvatarLabel" style="cursor:pointer;">
              Upload / Change Avatar
              <input type="file" id="avatarFileInput" accept="image/*" style="display:none;">
            </label>
            <button type="button" class="btn btn-danger-outline btn-sm" id="resetAvatarBtn">Remove</button>
          </div>
          <div style="font-size:11px;color:var(--text-muted);margin-top:4px;" id="avatarUploadHint">PNG, JPG or WebP (max 2 MB, resized to 512px)</div>
        </div>
      </div>
      <div class="form-group">
        <label class="form-label">Display Name</label>
        <input class="form-control" id="profNameInput" value="${escapeHtml(current.name || '')}" required>
      </div>
      <div class="form-group">
        <label class="form-label">Email</label>
        <input class="form-control" value="${escapeHtml(current.email || '')}" disabled>
      </div>
    `,
    confirmLabel: 'Save Profile',
    onConfirm: async (modal) => {
      if (uploadingAvatar) {
        showToast('Please wait for avatar upload to finish', 'error');
        return false;
      }
      const name = modal.querySelector('#profNameInput').value.trim();
      if (!name) {
        showToast('Name is required', 'error');
        return false;
      }
      const updated = await apiFetch('/auth/profile', {
        method: 'PATCH',
        body: JSON.stringify({ name, avatarUrl: uploadedAvatarUrl }),
      });
      // Delete superseded remote avatar file to prevent orphaned storage assets.
      if (initialAvatarUrl && initialAvatarUrl !== uploadedAvatarUrl) {
        apiFetch('/storage/delete', {
          method: 'POST',
          body: JSON.stringify({ url: initialAvatarUrl }),
        }).catch(() => {});
      }
      updateAdminProfile(updated);
      const topWrap = document.getElementById('topbarAvatarWrap');
      if (topWrap) {
        topWrap.innerHTML = renderAvatarHtml({ url: updated.avatarUrl, name: updated.name, email: updated.email, className: 'topbar-avatar', size: 34 });
      }
      const sideName = document.querySelector('.sidebar-user-name');
      if (sideName) sideName.textContent = updated.name;
      const sideWrap = document.getElementById('sidebarAvatarWrap');
      if (sideWrap) {
        sideWrap.innerHTML = renderAvatarHtml({ url: updated.avatarUrl, name: updated.name, email: updated.email, className: 'sidebar-avatar', size: 34 });
      }
      showToast('Profile updated');
    },
  });

  setTimeout(() => {
    const fileInput = document.getElementById('avatarFileInput');
    const hint = document.getElementById('avatarUploadHint');
    const previewWrap = document.getElementById('modalAvatarWrap');
    const resetBtn = document.getElementById('resetAvatarBtn');

    if (resetBtn) {
      resetBtn.onclick = () => {
        uploadedAvatarUrl = '';
        if (previewWrap) {
          previewWrap.innerHTML = renderAvatarHtml({ url: '', name: current.name, email: current.email, className: 'modal-avatar', size: 64 });
        }
        if (hint) hint.textContent = 'Initials fallback selected. Click Save Profile to apply.';
      };
    }

    if (fileInput) {
      fileInput.onchange = async () => {
        const file = fileInput.files?.[0];
        if (!file) return;
        if (!file.type.startsWith('image/')) {
          showToast('Please select a valid image file', 'error');
          return;
        }
        if (file.size > 2 * 1024 * 1024) {
          showToast('Image must be 2 MB or smaller', 'error');
          return;
        }
        uploadingAvatar = true;
        if (hint) hint.textContent = 'Resizing & uploading avatar...';
        let localUrl = '';
        try {
          const resized = await resizeAvatarImage(file, 512);
          localUrl = URL.createObjectURL(resized);
          if (previewWrap) {
            previewWrap.innerHTML = `<img src="${escapeHtml(localUrl)}" width="64" height="64" style="border-radius:50%;object-fit:cover;">`;
          }
          const fd = new FormData();
          fd.append('file', resized);
          const res = await apiFetch('/storage/upload?folder=avatars', { method: 'POST', body: fd });
          uploadedAvatarUrl = res.url;
          if (previewWrap) {
            previewWrap.innerHTML = renderAvatarHtml({ url: uploadedAvatarUrl, name: current.name, email: current.email, className: 'modal-avatar', size: 64 });
          }
          if (hint) hint.textContent = 'Avatar ready (512px). Click Save Profile to apply.';
          showToast('Avatar uploaded');
        } catch (err) {
          uploadedAvatarUrl = initialAvatarUrl;
          if (previewWrap) {
            previewWrap.innerHTML = renderAvatarHtml({ url: uploadedAvatarUrl, name: current.name, email: current.email, className: 'modal-avatar', size: 64 });
          }
          if (hint) hint.textContent = 'Upload failed. Try another image.';
          showToast(err.message, 'error');
        } finally {
          uploadingAvatar = false;
          if (localUrl) URL.revokeObjectURL(localUrl);
        }
      };
    }
  }, 20);
}

export function renderHeader({
  breadcrumb,
  title,
  statusPillHtml = '',
  searchPlaceholder = 'Search...',
  actionsHtml = '',
  onSearch = null,
}) {
  const host = document.getElementById('headerMount');
  if (!host) return;

  const admin = getAdminProfile() || { name: 'Admin', email: '', role: 'admin', avatarUrl: '' };

  host.innerHTML = `
    <header class="topbar">
      <div class="topbar-left">
        <button type="button" class="mobile-menu-btn" id="mobileMenuBtn" aria-label="Menu">
          <svg width="18" height="18" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2">
            <line x1="3" y1="6" x2="21" y2="6"/><line x1="3" y1="12" x2="21" y2="12"/><line x1="3" y1="18" x2="21" y2="18"/>
          </svg>
        </button>
        <div>
          <div class="topbar-breadcrumb">${breadcrumb}</div>
          <div class="topbar-title-row">
            <h1 class="topbar-title">${title}</h1>
            ${statusPillHtml}
          </div>
        </div>
      </div>
      <div class="topbar-right">
        ${searchPlaceholder ? `
          <div class="search-box">
            <svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2">
              <circle cx="11" cy="11" r="8"/><line x1="21" y1="21" x2="16.65" y2="16.65"/>
            </svg>
            <input type="text" id="topbarSearchInput" placeholder="${searchPlaceholder}">
          </div>
        ` : ''}
        ${actionsHtml}

        <!-- Language Switch (EN / Hindi) -->
        <div class="lang-switch" role="group" aria-label="Language">
          <button type="button" class="lang-pill ${getLang() === 'en' ? 'active' : ''}" id="langEnBtn">EN</button>
          <button type="button" class="lang-pill ${getLang() === 'hi' ? 'active' : ''}" id="langHiBtn">हिं</button>
        </div>

        <!-- One-line Page Help Button -->
        <button type="button" class="icon-btn" id="pageHelpBtn" title="How this page works" aria-label="How this page works" style="font-weight:800;font-size:15px;">?</button>

        <!-- Notifications Bell + Dropdown -->
        <div class="header-popover-wrap">
          <button type="button" class="icon-btn" id="notifBellBtn" title="Notifications" aria-expanded="false">
            <svg width="16" height="16" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2">
              <path d="M18 8A6 6 0 0 0 6 8c0 7-3 9-3 9h18s-3-2-3-9"/><path d="M13.73 21a2 2 0 0 1-3.46 0"/>
            </svg>
            <span class="notif-count-badge hidden" id="notifCountBadge">0</span>
          </button>
          <div class="header-dropdown" id="notifDropdown">
            <div class="dropdown-head">
              <span>Notifications</span>
              <button type="button" class="dropdown-link" id="markAllReadBtn">Mark all as read</button>
            </div>
            <div class="notif-list" id="notifListBody">
              <div style="padding:18px;text-align:center;color:var(--text-muted);font-size:12px;">Loading...</div>
            </div>
          </div>
        </div>

        <!-- Profile Avatar + Dropdown -->
        <div class="header-popover-wrap">
          <button type="button" class="topbar-avatar-btn" id="profileMenuBtn" title="Admin Profile" aria-expanded="false">
            <span id="topbarAvatarWrap">${renderAvatarHtml({ url: admin.avatarUrl, name: admin.name, email: admin.email, className: 'topbar-avatar', size: 34 })}</span>
          </button>
          <div class="header-dropdown profile-menu" id="profileDropdown">
            <div class="dropdown-head" style="flex-direction:column;align-items:flex-start;gap:2px;">
              <strong>${escapeHtml(admin.name || 'Admin')}</strong>
              <span style="font-size:11px;color:var(--text-muted);font-weight:400;">${escapeHtml(admin.email || '')}</span>
            </div>
            <button type="button" class="profile-menu-item" id="editProfileMenuBtn">👤 View &amp; Edit Profile</button>
            <button type="button" class="profile-menu-item danger" id="headerLogoutBtn">↩ Logout</button>
          </div>
        </div>
      </div>
    </header>
  `;

  // Mobile sidebar toggle
  const menuBtn = host.querySelector('#mobileMenuBtn');
  if (menuBtn) {
    menuBtn.onclick = () => {
      document.getElementById('appSidebar')?.classList.toggle('open');
      document.getElementById('sidebarBackdrop')?.classList.toggle('open');
    };
  }

  // Search debounce
  const searchInput = host.querySelector('#topbarSearchInput');
  if (searchInput && onSearch) {
    let timer = null;
    searchInput.addEventListener('input', (e) => {
      clearTimeout(timer);
      timer = setTimeout(() => onSearch(e.target.value.trim()), 250);
    });
  }

  const langEnBtn = host.querySelector('#langEnBtn');
  const langHiBtn = host.querySelector('#langHiBtn');
  if (langEnBtn) langEnBtn.onclick = () => { if (getLang() !== 'en') setLang('en'); };
  if (langHiBtn) langHiBtn.onclick = () => { if (getLang() !== 'hi') setLang('hi'); };

  const pageHelpBtn = host.querySelector('#pageHelpBtn');
  if (pageHelpBtn) {
    const pageHelpText = {
      'dashboard.html': 'See what needs your attention today and jump straight into any task.',
      'approvals.html': 'Review new products, check ID photos, and approve money requests in one place.',
      'orders.html': 'Track every rental from confirmation through delivery, return, and completion.',
      'products.html': 'View, hide, edit prices, or remove products listed on Rentiq.',
      'users.html': 'See all renters and providers, check their history, or block an account.',
      'providers.html': 'See all providers, check their verification status, or manage their listings.',
      'disputes.html': 'Answer help requests and solve order problems fairly.',
      'content.html': 'Update home banners, categories, customer reviews, help questions, policies, and send messages.',
      'settings.html': 'Change fees, delivery rules, cities, app updates, and view Activity history.',
      'activity.html': 'A clear record of who approved, changed, viewed, or blocked anything in Rentiq Admin.',
    };
    const file = (window.location.pathname.split('/').pop() || 'dashboard.html').toLowerCase();
    pageHelpBtn.onclick = () => showHelpBubble(pageHelpText[file] || 'Use the menu on the left to move between daily tasks.');
  }

  // Notifications Logic
  const bellBtn = host.querySelector('#notifBellBtn');
  const notifDropdown = host.querySelector('#notifDropdown');
  const profileBtn = host.querySelector('#profileMenuBtn');
  const profileDropdown = host.querySelector('#profileDropdown');

  async function refreshNotifications() {
    try {
      const data = await apiFetch('/notifications');
      const badge = host.querySelector('#notifCountBadge');
      if (data.unreadCount > 0) {
        badge.textContent = data.unreadCount > 9 ? '9+' : String(data.unreadCount);
        badge.classList.remove('hidden');
      } else {
        badge.classList.add('hidden');
      }
      const list = host.querySelector('#notifListBody');
      if (!data.items.length) {
        list.innerHTML = `<div style="padding:18px;text-align:center;color:var(--text-muted);font-size:12px;">No notifications yet.</div>`;
        return;
      }
      list.innerHTML = data.items
        .map((n) => `
          <div class="notif-item ${n.read ? '' : 'unread'}" data-id="${escapeHtml(n.id)}">
            <div class="notif-item-title">${escapeHtml(n.title)}</div>
            <div class="notif-item-body">${escapeHtml(n.body)}</div>
            <div style="font-size:10.5px;color:var(--text-muted);margin-top:4px;">${formatDateIST(n.createdAt, true)}</div>
          </div>
        `)
        .join('');

      list.querySelectorAll('.notif-item').forEach((el) => {
        el.onclick = async () => {
          try {
            await apiFetch(`/notifications/${encodeURIComponent(el.dataset.id)}/read`, { method: 'PATCH' });
            refreshNotifications();
          } catch (err) {
            showToast(err.message || 'Failed to mark notification read', 'error');
          }
        };
      });
    } catch {
      // ignore silent background poll errors
    }
  }

  bellBtn.onclick = (e) => {
    e.stopPropagation();
    profileDropdown.classList.remove('open');
    const opening = !notifDropdown.classList.contains('open');
    notifDropdown.classList.toggle('open', opening);
    if (opening) refreshNotifications();
  };

  host.querySelector('#markAllReadBtn').onclick = async (e) => {
    e.stopPropagation();
    try {
      await apiFetch('/notifications/read-all', { method: 'POST' });
      showToast('All notifications marked as read');
      refreshNotifications();
    } catch (err) {
      showToast(err.message, 'error');
    }
  };

  // Profile Menu Logic
  profileBtn.onclick = (e) => {
    e.stopPropagation();
    notifDropdown.classList.remove('open');
    profileDropdown.classList.toggle('open');
  };

  host.querySelector('#headerLogoutBtn').onclick = () => {
    logoutAndRedirect();
  };

  host.querySelector('#editProfileMenuBtn').onclick = () => {
    profileDropdown.classList.remove('open');
    openAdminProfileModal();
  };

  document.addEventListener('click', (e) => {
    if (!host.contains(e.target)) {
      notifDropdown.classList.remove('open');
      profileDropdown.classList.remove('open');
    }
  });

  refreshNotifications();
}
