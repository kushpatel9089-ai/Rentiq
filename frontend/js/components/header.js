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
        <button type="button" class="icon-btn" id="notifBellBtn" title="Notifications">
          <svg width="16" height="16" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2">
            <path d="M18 8A6 6 0 0 0 6 8c0 7-3 9-3 9h18s-3-2-3-9"/><path d="M13.73 21a2 2 0 0 1-3.46 0"/>
          </svg>
          <span class="notif-dot"></span>
        </button>
        <img class="topbar-avatar" src="../assets/images/avatars/farhan.svg" alt="Admin">
      </div>
    </header>
  `;

  const menuBtn = host.querySelector('#mobileMenuBtn');
  if (menuBtn) {
    menuBtn.onclick = () => {
      document.getElementById('appSidebar')?.classList.toggle('open');
    };
  }

  const searchInput = host.querySelector('#topbarSearchInput');
  if (searchInput && onSearch) {
    let timer = null;
    searchInput.addEventListener('input', (e) => {
      clearTimeout(timer);
      timer = setTimeout(() => onSearch(e.target.value.trim()), 200);
    });
  }
}
