import { apiFetch, clearSession, getAdminProfile, getFirebaseAuth, setSession, getAuthToken } from '../services/api.js';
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

  const admin = getAdminProfile() || { name: 'Aarav Shah', email: 'aarav.shah@rentlux.in', role: 'super_admin', avatarUrl: '../assets/images/avatars/farhan.svg' };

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
            <button type="button" class="profile-menu-item" id="changePassMenuBtn">🔒 Change Password</button>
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
    clearSession();
    window.location.href = '../index.html';
  };

  host.querySelector('#editProfileMenuBtn').onclick = () => {
    profileDropdown.classList.remove('open');
    const current = getAdminProfile() || admin;
    let uploadedAvatarUrl = current.avatarUrl || '../assets/images/avatars/farhan.svg';

    openModal({
      title: 'Admin Profile',
      bodyHtml: `
        <div style="display:flex;align-items:center;gap:14px;margin-bottom:14px;">
          <img id="modalAvatarPreview" src="${escapeHtml(uploadedAvatarUrl)}" width="56" height="56" style="border-radius:50%;object-fit:cover;border:1px solid var(--border-subtle);" onerror="this.src='../assets/images/avatars/farhan.svg'">
          <div>
            <label class="btn btn-outline btn-sm" style="cursor:pointer;">
              Upload Avatar
              <input type="file" id="avatarFileInput" accept="image/*" style="display:none;">
            </label>
            <div style="font-size:11px;color:var(--text-muted);margin-top:4px;">Max 3 MB (PNG/JPG)</div>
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
        <div class="form-group">
          <label class="form-label">Role</label>
          <input class="form-control" value="${escapeHtml(current.role || 'super_admin')}" disabled>
        </div>
      `,
      confirmLabel: 'Save Profile',
      onConfirm: async (modal) => {
        const name = modal.querySelector('#profNameInput').value.trim();
        if (!name) {
          showToast('Name is required', 'error');
          return false;
        }
        const updated = await apiFetch('/auth/profile', {
          method: 'PATCH',
          body: JSON.stringify({ name, avatarUrl: uploadedAvatarUrl }),
        });
        setSession(getAuthToken(), updated);
        host.querySelector('#topbarAvatarImg').src = updated.avatarUrl || '../assets/images/avatars/farhan.svg';
        document.querySelector('.sidebar-user-name').textContent = updated.name;
        document.querySelector('.sidebar-avatar').src = updated.avatarUrl || '../assets/images/avatars/farhan.svg';
        showToast('Profile updated');
      },
    });

    setTimeout(() => {
      const fileInput = document.getElementById('avatarFileInput');
      if (fileInput) {
        fileInput.onchange = async () => {
          const file = fileInput.files?.[0];
          if (!file) return;
          const fd = new FormData();
          fd.append('file', file);
          try {
            const res = await apiFetch('/storage/upload?folder=avatars', { method: 'POST', body: fd });
            uploadedAvatarUrl = res.url;
            document.getElementById('modalAvatarPreview').src = uploadedAvatarUrl;
            showToast('Avatar uploaded');
          } catch (err) {
            showToast(err.message, 'error');
          }
        };
      }
    }, 20);
  };

  host.querySelector('#changePassMenuBtn').onclick = () => {
    profileDropdown.classList.remove('open');
    openModal({
      title: 'Change Admin Password',
      bodyHtml: `
        <div class="form-group">
          <label class="form-label">New Password (min 6 characters)</label>
          <input class="form-control" id="newPassInput" type="password" minlength="6" required>
        </div>
        <div class="form-group">
          <label class="form-label">Confirm New Password</label>
          <input class="form-control" id="confirmPassInput" type="password" minlength="6" required>
        </div>
      `,
      confirmLabel: 'Update Password',
      onConfirm: async (modal) => {
        const p1 = modal.querySelector('#newPassInput').value;
        const p2 = modal.querySelector('#confirmPassInput').value;
        if (p1.length < 6 || p1 !== p2) {
          showToast('Passwords must match and be at least 6 characters', 'error');
          return false;
        }
        try {
          const auth = await getFirebaseAuth();
          if (auth && auth.currentUser) {
            const { updatePassword } = await import('https://www.gstatic.com/firebasejs/10.14.1/firebase-auth.js');
            await updatePassword(auth.currentUser, p1);
            showToast('Password updated successfully');
          } else {
            showToast('Password update requires active Firebase Auth session', 'error');
          }
        } catch (err) {
          showToast(err.message || 'Re-login required to change password', 'error');
          return false;
        }
      },
    });
  };

  document.addEventListener('click', () => {
    notifDropdown.classList.remove('open');
    profileDropdown.classList.remove('open');
  });

  refreshNotifications();
}
