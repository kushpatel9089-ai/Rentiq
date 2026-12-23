import { apiFetch, logoutAndRedirect, getAdminProfile, updateAdminProfile } from '../services/api.js';
import { openModal } from './modal.js';
import { showToast } from './toast.js';
import { escapeHtml, formatDateIST } from '../utils/format.js';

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

  const admin = getAdminProfile() || { name: 'Admin', email: '', role: 'admin', avatarUrl: '../assets/images/avatars/farhan.svg' };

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
            <img class="topbar-avatar" id="topbarAvatarImg" src="${escapeHtml(admin.avatarUrl || '../assets/images/avatars/farhan.svg')}" alt="${escapeHtml(admin.name)}" onerror="this.src='../assets/images/avatars/farhan.svg'">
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
          await apiFetch(`/notifications/${el.dataset.id}/read`, { method: 'PATCH' });
          refreshNotifications();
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
    const current = getAdminProfile() || admin;
    let uploadedAvatarUrl = current.avatarUrl || '../assets/images/avatars/farhan.svg';
    let uploadingAvatar = false;

    openModal({
      title: 'Admin Profile',
      bodyHtml: `
        <div style="display:flex;align-items:center;gap:14px;margin-bottom:14px;">
          <img id="modalAvatarPreview" src="${escapeHtml(uploadedAvatarUrl)}" width="64" height="64" style="border-radius:50%;object-fit:cover;border:1px solid var(--border-subtle);" onerror="this.src='../assets/images/avatars/farhan.svg'">
          <div>
            <div style="display:flex;gap:8px;flex-wrap:wrap;align-items:center;">
              <label class="btn btn-outline btn-sm" id="uploadAvatarLabel" style="cursor:pointer;">
                Upload / Change Avatar
                <input type="file" id="avatarFileInput" accept="image/*" style="display:none;">
              </label>
              <button type="button" class="btn btn-danger-outline btn-sm" id="resetAvatarBtn">Remove</button>
            </div>
            <div style="font-size:11px;color:var(--text-muted);margin-top:4px;" id="avatarUploadHint">PNG, JPG or WebP (max 8 MB)</div>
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
        updateAdminProfile(updated);
        const topImg = host.querySelector('#topbarAvatarImg');
        if (topImg) topImg.src = updated.avatarUrl || '../assets/images/avatars/farhan.svg';
        const sideName = document.querySelector('.sidebar-user-name');
        if (sideName) sideName.textContent = updated.name;
        const sideAvatar = document.querySelector('.sidebar-avatar');
        if (sideAvatar) sideAvatar.src = updated.avatarUrl || '../assets/images/avatars/farhan.svg';
        showToast('Profile updated');
      },
    });

    setTimeout(() => {
      const fileInput = document.getElementById('avatarFileInput');
      const hint = document.getElementById('avatarUploadHint');
      const preview = document.getElementById('modalAvatarPreview');
      const resetBtn = document.getElementById('resetAvatarBtn');

      if (resetBtn) {
        resetBtn.onclick = () => {
          uploadedAvatarUrl = '../assets/images/avatars/farhan.svg';
          if (preview) preview.src = uploadedAvatarUrl;
          if (hint) hint.textContent = 'Default avatar selected. Click Save Profile to apply.';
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
          if (file.size > 8 * 1024 * 1024) {
            showToast('Image must be 8 MB or smaller', 'error');
            return;
          }
          const localUrl = URL.createObjectURL(file);
          if (preview) preview.src = localUrl;
          uploadingAvatar = true;
          if (hint) hint.textContent = 'Uploading avatar...';
          const fd = new FormData();
          fd.append('file', file);
          try {
            const res = await apiFetch('/storage/upload?folder=avatars', { method: 'POST', body: fd });
            uploadedAvatarUrl = res.url;
            if (preview) preview.src = uploadedAvatarUrl;
            if (hint) hint.textContent = 'Avatar ready. Click Save Profile to apply.';
            showToast('Avatar uploaded');
          } catch (err) {
            uploadedAvatarUrl = current.avatarUrl || '../assets/images/avatars/farhan.svg';
            if (preview) preview.src = uploadedAvatarUrl;
            if (hint) hint.textContent = 'Upload failed. Try another image.';
            showToast(err.message, 'error');
          } finally {
            uploadingAvatar = false;
            URL.revokeObjectURL(localUrl);
          }
        };
      }
    }, 20);
  };

  document.addEventListener('click', (e) => {
    if (!host.contains(e.target)) {
      notifDropdown.classList.remove('open');
      profileDropdown.classList.remove('open');
    }
  });

  refreshNotifications();
}
