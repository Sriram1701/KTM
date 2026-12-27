// READY TO NAVIGATE – ADMIN CONTROL CENTER CLIENT APPLICATION
// Production-Ready SPA with 16 Modules and RBAC Navigation

(function() {
  'use strict';

  // State
  let authToken = localStorage.getItem('rn_admin_token') || null;
  let currentUser = null;
  let currentView = 'dashboard';
  let refreshTimer = null;

  // DOM Elements
  const loginView = document.getElementById('login-view');
  const appLayout = document.getElementById('app-layout');
  const loginErrorBox = document.getElementById('login-error-box');
  const allowedAdminEmailEl = document.getElementById('allowed-admin-email');
  const googleBtnContainer = document.getElementById('google-signin-btn-container');
  const googleFallbackBtn = document.getElementById('btn-google-fallback');
  const viewContainer = document.getElementById('view-container');
  const viewTitle = document.getElementById('current-view-title');
  const liveClock = document.getElementById('live-clock');
  const btnLogout = document.getElementById('btn-logout');
  const btnRefresh = document.getElementById('btn-refresh-data');
  const btnMobileToggle = document.getElementById('btn-toggle-sidebar');
  const sidebar = document.getElementById('sidebar');

  // Modal Elements
  const modalOverlay = document.getElementById('common-modal');
  const modalTitle = document.getElementById('modal-title');
  const modalBody = document.getElementById('modal-body');
  const modalFooter = document.getElementById('modal-footer');
  const modalCloseBtn = document.getElementById('modal-close-btn');
  const modalCancelBtn = document.getElementById('modal-cancel-btn');

  // ================= API CLIENT =================
  async function api(endpoint, options = {}) {
    const headers = options.headers || {};
    if (authToken) {
      headers['Authorization'] = `Bearer ${authToken}`;
    }
    if (!(options.body instanceof FormData)) {
      headers['Content-Type'] = 'application/json';
    }

    try {
      const res = await fetch(`/api/v1${endpoint}`, {
        ...options,
        headers
      });

      if (res.status === 401) {
        showToast('Session expired or unauthorized. Please sign in again.');
        logout();
        throw new Error('Unauthorized');
      }

      const data = await res.json();
      if (!res.ok) {
        throw new Error(data.error || data.message || `Request failed (${res.status})`);
      }
      return data;
    } catch (err) {
      if (err.message !== 'Unauthorized') {
        showToast(`Error: ${err.message}`);
      }
      throw err;
    }
  }

  function showToast(msg, type = 'info') {
    const container = document.getElementById('toast-container');
    const toast = document.createElement('div');
    toast.className = 'toast';
    if (type === 'error') {
      toast.style.borderColor = 'var(--status-failed)';
      toast.style.color = '#FFB4B4';
    }
    toast.textContent = msg;
    container.appendChild(toast);
    setTimeout(() => {
      toast.remove();
    }, 4000);
  }

  async function downloadAuthenticatedFile(endpoint, fallbackFilename) {
    try {
      const headers = {};
      if (authToken) {
        headers['Authorization'] = `Bearer ${authToken}`;
      }
      const res = await fetch(`/api/v1${endpoint}`, { headers });
      if (res.status === 401) {
        showToast('Session expired. Please sign in again.', 'error');
        logout();
        return;
      }
      if (!res.ok) {
        let errMsg = `Export failed (${res.status})`;
        try {
          const errData = await res.json();
          errMsg = errData.error || errMsg;
        } catch (_) {}
        showToast(errMsg, 'error');
        return;
      }
      const blob = await res.blob();
      const disposition = res.headers.get('Content-Disposition') || '';
      const match = disposition.match(/filename="([^"]+)"/);
      const filename = match ? match[1] : fallbackFilename;
      const url = URL.createObjectURL(blob);
      const a = document.createElement('a');
      a.href = url;
      a.download = filename;
      document.body.appendChild(a);
      a.click();
      a.remove();
      URL.revokeObjectURL(url);
      showToast(`Downloaded ${filename}`);
    } catch (err) {
      showToast(`Download error: ${err.message}`, 'error');
    }
  }

  window.downloadExport = function(type, format) {
    const datePart = new Date().toISOString().split('T')[0];
    return downloadAuthenticatedFile(`/system/export/${type}?format=${format}`, `ready-to-navigate-${type}-${datePart}.${format}`);
  };

  window.downloadDiagnosticExport = function(reportId) {
    return downloadAuthenticatedFile(`/diagnostics/${encodeURIComponent(reportId)}/export`, `${reportId}.json`);
  };

  // ================= MODAL HELPERS =================
  function openModal(title, bodyHtml, footerHtml = '', isLarge = false) {
    modalTitle.textContent = title;
    modalBody.innerHTML = bodyHtml;
    modalFooter.innerHTML = footerHtml || '<button class="btn btn-secondary" onclick="window.closeModal()">Close</button>';
    const modalBox = modalOverlay.querySelector('.modal-box');
    if (modalBox) {
      if (isLarge) modalBox.classList.add('modal-lg');
      else modalBox.classList.remove('modal-lg');
    }
    modalOverlay.classList.add('active');
  }

  window.closeModal = function() {
    modalOverlay.classList.remove('active');
  };

  modalCloseBtn.addEventListener('click', window.closeModal);
  modalCancelBtn.addEventListener('click', window.closeModal);
  modalOverlay.addEventListener('click', (e) => {
    if (e.target === modalOverlay) window.closeModal();
  });

  // ================= CLOCK & REFRESH =================
  function updateClock() {
    const now = new Date();
    liveClock.textContent = now.toLocaleTimeString();
  }
  setInterval(updateClock, 1000);
  updateClock();

  // ================= AUTHENTICATION FLOW =================
  async function initAuth() {
    if (!authToken) {
      showLoginView();
      return;
    }

    try {
      const data = await api('/auth/me');
      currentUser = data.user;
      showAppLayout();
      updateUserSidebar();
      loadView(currentView);
    } catch (err) {
      showLoginView();
    }
  }

  function escapeHtml(str) {
    if (str === null || str === undefined) return '';
    return String(str)
      .replace(/&/g, '&amp;')
      .replace(/</g, '&lt;')
      .replace(/>/g, '&gt;')
      .replace(/"/g, '&quot;')
      .replace(/'/g, '&#39;');
  }

  let googleInitStarted = false;

  async function setupGoogleSignIn() {
    if (googleInitStarted) return;
    googleInitStarted = true;

    try {
      const res = await fetch('/api/v1/auth/google-config');
      const cfg = await res.json();
      if (allowedAdminEmailEl && cfg.allowedEmail) {
        allowedAdminEmailEl.textContent = cfg.allowedEmail;
      }

      const renderGsi = () => {
        if (!window.google || !window.google.accounts || !window.google.accounts.id) {
          return false;
        }
        window.google.accounts.id.initialize({
          client_id: cfg.clientId,
          callback: handleGoogleCredentialResponse,
          auto_select: false,
          cancel_on_tap_outside: true
        });
        if (googleBtnContainer) {
          googleBtnContainer.innerHTML = '';
          window.google.accounts.id.renderButton(googleBtnContainer, {
            theme: 'filled_black',
            size: 'large',
            shape: 'pill',
            text: 'continue_with',
            width: 320
          });
        }
        return true;
      };

      if (!renderGsi()) {
        let attempts = 0;
        const timer = setInterval(() => {
          attempts++;
          if (renderGsi() || attempts > 20) {
            clearInterval(timer);
            if (attempts > 20 && googleFallbackBtn) {
              googleFallbackBtn.style.display = 'inline-flex';
              googleFallbackBtn.onclick = () => {
                showLoginError('Google Sign-In script could not load. Verify internet connectivity and Authorized JavaScript Origins for this URL.');
              };
            }
          }
        }, 250);
      }
    } catch (err) {
      showLoginError(`Unable to load Google Sign-In configuration: ${err.message}`);
    }
  }

  function showLoginError(message) {
    if (!loginErrorBox) return;
    if (!message) {
      loginErrorBox.style.display = 'none';
      loginErrorBox.textContent = '';
      return;
    }
    loginErrorBox.style.display = 'block';
    loginErrorBox.textContent = message;
  }

  async function handleGoogleCredentialResponse(response) {
    showLoginError('');
    try {
      const data = await api('/auth/google', {
        method: 'POST',
        body: JSON.stringify({ credential: response.credential })
      });

      authToken = data.token;
      currentUser = data.user;
      localStorage.setItem('rn_admin_token', authToken);
      showToast(`Welcome, ${currentUser.email}!`);
      showAppLayout();
      updateUserSidebar();
      loadView('dashboard');
    } catch (err) {
      showLoginError(err.message || 'Access denied.');
    }
  }

  function showLoginView() {
    loginView.style.display = 'flex';
    appLayout.style.display = 'none';
    setupGoogleSignIn();
  }

  function showAppLayout() {
    loginView.style.display = 'none';
    appLayout.style.display = 'flex';
  }

  function updateUserSidebar() {
    if (!currentUser) return;
    document.getElementById('sidebar-name').textContent = currentUser.full_name || currentUser.email || currentUser.username;
    document.getElementById('sidebar-role').textContent = (currentUser.role || 'ADMIN').toUpperCase().replace('_', ' ');
    const initials = (currentUser.full_name || currentUser.username).slice(0, 2).toUpperCase();
    document.getElementById('sidebar-avatar').textContent = initials;
  }

  function logout() {
    authToken = null;
    currentUser = null;
    localStorage.removeItem('rn_admin_token');
    if (window.google && window.google.accounts && window.google.accounts.id) {
      window.google.accounts.id.disableAutoSelect();
    }
    showLoginView();
  }

  btnLogout.addEventListener('click', logout);

  // ================= ROUTING & SIDEBAR =================
  document.querySelectorAll('.sidebar-nav .nav-item').forEach(item => {
    item.addEventListener('click', () => {
      document.querySelectorAll('.sidebar-nav .nav-item').forEach(i => i.classList.remove('active'));
      item.classList.add('active');
      const view = item.getAttribute('data-view');
      loadView(view);
      if (window.innerWidth <= 900) {
        sidebar.classList.remove('open');
      }
    });
  });

  btnMobileToggle.addEventListener('click', () => {
    sidebar.classList.toggle('open');
  });

  btnRefresh.addEventListener('click', () => {
    loadView(currentView, true);
    showToast('View refreshed');
  });

  // ================= MODULE CONTROLLERS (ALL 16 MODULES) =================
  async function loadView(view, isRefresh = false) {
    currentView = view;
    if (!isRefresh) {
      viewContainer.innerHTML = '<div style="padding: 40px; text-align: center; color: var(--text-muted);">Loading view data...</div>';
    }

    switch (view) {
      case 'dashboard':
        viewTitle.textContent = 'Dashboard Overview';
        await renderDashboard();
        break;
      case 'users':
        viewTitle.textContent = 'User Management (Registered Riders)';
        await renderUsers();
        break;
      case 'downloads':
        viewTitle.textContent = 'Downloads & App Installs Analytics';
        await renderDownloads();
        break;
      case 'bugs':
        viewTitle.textContent = 'Bugs & Crash Monitoring Center';
        await renderBugs();
        break;
      case 'diagnostics':
        viewTitle.textContent = 'Diagnostic Report Center';
        await renderDiagnostics();
        break;
      case 'support':
        viewTitle.textContent = 'Customer Support Ticket Management';
        await renderSupport();
        break;
      case 'compatibility':
        viewTitle.textContent = 'Motorcycle & Android Device Matrix';
        await renderCompatibility();
        break;
      case 'maps':
        viewTitle.textContent = 'Google Maps & Places Health';
        await renderMaps();
        break;
      case 'voice':
        viewTitle.textContent = 'AI Voice Assistant Health';
        await renderVoice();
        break;
      case 'versions':
        viewTitle.textContent = 'App Versions & Release Notes';
        await renderVersions();
        break;
      case 'notifications':
        viewTitle.textContent = 'Broadcast Announcements';
        await renderNotifications();
        break;
      case 'system':
        viewTitle.textContent = 'System Health Monitoring';
        await renderSystem();
        break;
      case 'admins':
        viewTitle.textContent = 'Admin Users & Role Permissions';
        await renderAdmins();
        break;
      case 'audit':
        viewTitle.textContent = 'System Audit Logs';
        await renderAudit();
        break;
      case 'exports':
        viewTitle.textContent = 'Reports & Data Exports';
        await renderExports();
        break;
      case 'settings':
        viewTitle.textContent = 'Settings & Integration Guides';
        await renderSettings();
        break;
      default:
        viewContainer.innerHTML = '<div>Module under construction.</div>';
    }
  }

  // 1. DASHBOARD OVERVIEW MODULE
  async function renderDashboard() {
    try {
      const data = await api('/dashboard/metrics');
      const m = data.metrics;

      viewContainer.innerHTML = `
        <div class="metrics-grid">
          <div class="metric-card accent">
            <div class="metric-header">Registered Users</div>
            <div class="metric-value">${m.registeredUsers.total}</div>
            <div class="metric-subtitle">+${m.registeredUsers.newToday} today • +${m.registeredUsers.newThisMonth} this month</div>
          </div>

          <div class="metric-card">
            <div class="metric-header">Active Devices (DAU / MAU)</div>
            <div class="metric-value">${m.installations.dau} <span style="font-size: 14px; font-weight: 500; color: var(--text-muted);">/ ${m.installations.mau}</span></div>
            <div class="metric-subtitle">Total active installations: ${m.installations.totalActiveDevices}</div>
          </div>

          <div class="metric-card">
            <div class="metric-header">Diagnostic Reports</div>
            <div class="metric-value">${m.diagnostics.totalReports}</div>
            <div class="metric-subtitle">+${m.diagnostics.reportsToday} submitted today</div>
          </div>

          <div class="metric-card">
            <div class="metric-header">Open Support Tickets</div>
            <div class="metric-value" style="color: ${m.support.openTickets > 0 ? 'var(--accent-orange)' : '#fff'};">${m.support.openTickets}</div>
            <div class="metric-subtitle">${m.support.totalTickets} lifetime tickets</div>
          </div>

          <div class="metric-card">
            <div class="metric-header">Crash-Free Sessions</div>
            <div class="metric-value" style="color: var(--status-healthy);">${m.qualityAndCrashes.crashFreeSessionRate}</div>
            <div class="metric-subtitle">${m.qualityAndCrashes.criticalCrashes} critical crash events</div>
          </div>

          <div class="metric-card">
            <div class="metric-header">Database Storage</div>
            <div class="metric-value" style="font-size: 15px; color: ${m.backendStatus.isEphemeralServerless ? 'var(--status-warning)' : 'var(--status-healthy)'}; line-height: 28px;">${m.backendStatus.isEphemeralServerless ? 'Temporary (/tmp)' : 'Connected'}</div>
            <div class="metric-subtitle">${escapeHtml(m.backendStatus.databaseEngine)}</div>
          </div>
        </div>

        ${m.backendStatus.isEphemeralServerless ? `
          <div style="background: rgba(255, 179, 0, 0.08); border: 1px solid rgba(255, 179, 0, 0.3); border-radius: var(--radius-lg); padding: 12px 16px; margin-bottom: 18px; font-size: 12px; color: #FFCC66;">
            ⚠️ <strong>Ephemeral Serverless Storage:</strong> Vercel is currently using temporary <code>/tmp</code> SQLite storage that resets on cold restarts. Add <code>FIREBASE_SERVICE_ACCOUNT_JSON</code> in Vercel Environment Variables to persist riders and reports in Firebase Cloud Firestore.
          </div>
        ` : ''}

        <div style="display: grid; grid-template-columns: 2fr 1fr; gap: 20px;">
          <!-- Recent Diagnostic Reports -->
          <div class="panel">
            <div class="panel-header">
              <div class="panel-title">Recent Ingested Diagnostic Reports</div>
              <button class="btn btn-secondary btn-sm" onclick="window.navigateModule('diagnostics')">View All</button>
            </div>
            <div class="table-responsive">
              <table class="data-table">
                <thead>
                  <tr>
                    <th>Report ID</th>
                    <th>Bike Model</th>
                    <th>Pass / Fail</th>
                    <th>Status</th>
                    <th>Submitted</th>
                  </tr>
                </thead>
                <tbody>
                  ${data.recent.reports.length === 0 ? '<tr><td colspan="5" style="text-align: center; color: var(--text-muted);">No diagnostic reports submitted yet.</td></tr>' :
                    data.recent.reports.map(r => `
                      <tr>
                        <td><strong>${r.report_id}</strong></td>
                        <td>${r.bike_model || 'Unspecified'}</td>
                        <td><span style="color: var(--status-healthy); font-weight: 700;">${r.modules_passed} Pass</span> / <span style="color: var(--status-failed); font-weight: 700;">${r.modules_failed} Fail</span></td>
                        <td><span class="badge ${r.status}">${r.status}</span></td>
                        <td>${new Date(r.submitted_at).toLocaleString()}</td>
                      </tr>
                    `).join('')}
                </tbody>
              </table>
            </div>
          </div>

          <!-- App Version Distribution -->
          <div class="panel">
            <div class="panel-header">
              <div class="panel-title">Active Versions</div>
            </div>
            <div style="padding: 16px;">
              ${m.versionDistribution.length === 0 ? '<div style="color: var(--text-muted); font-size: 12px;">No active device heartbeats.</div>' :
                m.versionDistribution.map(v => `
                  <div style="margin-bottom: 12px;">
                    <div style="display: flex; justify-content: space-between; font-size: 12px; margin-bottom: 4px;">
                      <span><strong>${v.version}</strong></span>
                      <span style="color: var(--text-muted);">${v.count} devices</span>
                    </div>
                    <div style="height: 6px; background-color: var(--bg-hover); border-radius: 3px; overflow: hidden;">
                      <div style="width: ${Math.min(100, (v.count / (m.installations.totalActiveDevices || 1)) * 100)}%; height: 100%; background-color: var(--accent-orange);"></div>
                    </div>
                  </div>
                `).join('')}
            </div>
          </div>
        </div>
      `;
    } catch (err) {
      viewContainer.innerHTML = `<div style="color: var(--status-failed); padding: 20px;">Failed to load dashboard metrics: ${err.message}</div>`;
    }
  }

  // 2. USER MANAGEMENT MODULE
  let usersSearchQuery = '';
  let usersStatusFilter = 'all';

  async function renderUsers() {
    try {
      const params = new URLSearchParams({ limit: '100', status: usersStatusFilter });
      if (usersSearchQuery.trim()) {
        params.set('search', usersSearchQuery.trim());
      }
      const data = await api(`/users?${params.toString()}`);
      viewContainer.innerHTML = `
        <div class="panel">
          <div class="panel-header" style="flex-wrap: wrap; gap: 12px;">
            <div>
              <div class="panel-title">Registered Motorcycle Riders (${data.pagination.total})</div>
              <div style="font-size: 11px; color: var(--text-muted);">Manage riders synced from READY TO NAVIGATE or added manually</div>
            </div>
            <div style="display: flex; flex-wrap: wrap; gap: 8px; align-items: center;">
              <input type="text" id="users-search-input" class="form-control" style="width: 210px; padding: 7px 10px; font-size: 12px;" placeholder="Search name, email, bike..." value="${escapeHtml(usersSearchQuery)}">
              <select id="users-status-filter" class="form-control" style="width: 145px; padding: 7px 10px; font-size: 12px;">
                <option value="all" ${usersStatusFilter === 'all' ? 'selected' : ''}>All Status</option>
                <option value="active" ${usersStatusFilter === 'active' ? 'selected' : ''}>Active</option>
                <option value="inactive" ${usersStatusFilter === 'inactive' ? 'selected' : ''}>Inactive</option>
                <option value="deletion_pending" ${usersStatusFilter === 'deletion_pending' ? 'selected' : ''}>Deletion Pending</option>
              </select>
              <button class="btn btn-primary btn-sm" id="btn-add-rider">+ Add Rider</button>
            </div>
          </div>
          <div class="table-responsive">
            <table class="data-table">
              <thead>
                <tr>
                  <th>Rider Name</th>
                  <th>Email</th>
                  <th>Motorcycle</th>
                  <th>App Version</th>
                  <th>Status</th>
                  <th>Last Active</th>
                  <th>Actions</th>
                </tr>
              </thead>
              <tbody>
                ${data.users.length === 0 ? '<tr><td colspan="7" style="text-align: center; color: var(--text-muted);">No matching riders found. Riders sync automatically when they sign in or can be added above.</td></tr>' :
                  data.users.map(u => `
                    <tr>
                      <td>
                        <strong>${escapeHtml(u.rider_name)}</strong>
                        <div style="font-size: 10.5px; color: var(--text-muted);"><code>${escapeHtml(u.id)}</code></div>
                      </td>
                      <td>${u.email ? escapeHtml(u.email) : '<span style="color: var(--text-muted);">Not shared</span>'}</td>
                      <td>${u.bike_model ? `${escapeHtml(u.bike_model)} (${escapeHtml(u.bike_nickname || 'Default')})` : '<span style="color: var(--text-muted);">Not provided</span>'}</td>
                      <td>${escapeHtml(u.app_version)}</td>
                      <td><span class="badge ${escapeHtml(u.status)}">${escapeHtml(u.status)}</span></td>
                      <td>${new Date(u.last_active_at || u.registered_at).toLocaleDateString()}</td>
                      <td style="white-space: nowrap;">
                        <button class="btn btn-secondary btn-sm" onclick="window.inspectUser('${escapeHtml(u.id)}')">Inspect</button>
                        <button class="btn btn-secondary btn-sm" onclick="window.openEditUserModal('${escapeHtml(u.id)}')">Edit</button>
                        ${u.status === 'active'
                          ? `<button class="btn btn-secondary btn-sm" onclick="window.setUserStatus('${escapeHtml(u.id)}', 'inactive')">Suspend</button>`
                          : `<button class="btn btn-primary btn-sm" onclick="window.setUserStatus('${escapeHtml(u.id)}', 'active')">Activate</button>`}
                        ${u.status !== 'deletion_pending'
                          ? `<button class="btn btn-danger btn-sm" onclick="window.requestUserDeletion('${escapeHtml(u.id)}', '${escapeHtml(u.rider_name)}')">Request Deletion</button>`
                          : `<button class="btn btn-danger btn-sm" onclick="window.purgeUser('${escapeHtml(u.id)}', '${escapeHtml(u.rider_name)}')">Purge</button>`}
                      </td>
                    </tr>
                  `).join('')}
              </tbody>
            </table>
          </div>
        </div>
      `;

      const searchInput = document.getElementById('users-search-input');
      const statusSelect = document.getElementById('users-status-filter');
      const addBtn = document.getElementById('btn-add-rider');

      if (searchInput) {
        searchInput.addEventListener('keydown', (e) => {
          if (e.key === 'Enter') {
            usersSearchQuery = searchInput.value;
            renderUsers();
          }
        });
      }
      if (statusSelect) {
        statusSelect.addEventListener('change', () => {
          usersStatusFilter = statusSelect.value;
          renderUsers();
        });
      }
      if (addBtn) {
        addBtn.addEventListener('click', window.openAddUserModal);
      }
    } catch (err) {
      viewContainer.innerHTML = `<div style="color: var(--status-failed);">Error loading users: ${escapeHtml(err.message)}</div>`;
    }
  }

  window.openAddUserModal = function() {
    const html = `
      <form id="add-user-form">
        <div class="form-group">
          <label class="form-label">Rider Name *</label>
          <input type="text" id="new-rider-name" class="form-control" required placeholder="e.g. Sriram KTM">
        </div>
        <div class="form-group">
          <label class="form-label">Email</label>
          <input type="email" id="new-rider-email" class="form-control" placeholder="rider@gmail.com">
        </div>
        <div class="form-group">
          <label class="form-label">Phone</label>
          <input type="text" id="new-rider-phone" class="form-control" placeholder="+91...">
        </div>
        <div class="form-group">
          <label class="form-label">Motorcycle Model</label>
          <input type="text" id="new-rider-bike" class="form-control" placeholder="KTM 390 Duke">
        </div>
        <div class="form-group">
          <label class="form-label">Bike Nickname</label>
          <input type="text" id="new-rider-nickname" class="form-control" placeholder="Orange Beast">
        </div>
      </form>
    `;
    const footer = `
      <button class="btn btn-secondary" onclick="window.closeModal()">Cancel</button>
      <button class="btn btn-primary" onclick="window.submitAddUser()">Create Rider</button>
    `;
    openModal('Add New Rider', html, footer);
  };

  window.submitAddUser = async function() {
    const riderName = document.getElementById('new-rider-name').value.trim();
    const email = document.getElementById('new-rider-email').value.trim();
    const phone = document.getElementById('new-rider-phone').value.trim();
    const bikeModel = document.getElementById('new-rider-bike').value.trim();
    const bikeNickname = document.getElementById('new-rider-nickname').value.trim();
    if (!riderName) {
      showToast('Rider name is required');
      return;
    }
    try {
      await api('/users/register', {
        method: 'POST',
        body: JSON.stringify({ riderName, email, phone, bikeModel, bikeNickname })
      });
      window.closeModal();
      showToast('Rider created successfully');
      renderUsers();
    } catch (err) {}
  };

  window.openEditUserModal = async function(id) {
    try {
      const data = await api(`/users/${id}`);
      const u = data.user;
      const html = `
        <form id="edit-user-form">
          <div class="form-group">
            <label class="form-label">Rider Name *</label>
            <input type="text" id="edit-rider-name" class="form-control" required value="${escapeHtml(u.rider_name)}">
          </div>
          <div class="form-group">
            <label class="form-label">Email</label>
            <input type="email" id="edit-rider-email" class="form-control" value="${escapeHtml(u.email || '')}">
          </div>
          <div class="form-group">
            <label class="form-label">Phone</label>
            <input type="text" id="edit-rider-phone" class="form-control" value="${escapeHtml(u.phone || '')}">
          </div>
          <div class="form-group">
            <label class="form-label">Motorcycle Model</label>
            <input type="text" id="edit-rider-bike" class="form-control" value="${escapeHtml(u.bike_model || '')}">
          </div>
          <div class="form-group">
            <label class="form-label">Bike Nickname</label>
            <input type="text" id="edit-rider-nickname" class="form-control" value="${escapeHtml(u.bike_nickname || '')}">
          </div>
          <div class="form-group">
            <label class="form-label">Account Status</label>
            <select id="edit-rider-status" class="form-control">
              <option value="active" ${u.status === 'active' ? 'selected' : ''}>Active</option>
              <option value="inactive" ${u.status === 'inactive' ? 'selected' : ''}>Inactive</option>
              <option value="deletion_pending" ${u.status === 'deletion_pending' ? 'selected' : ''}>Deletion Pending</option>
            </select>
          </div>
        </form>
      `;
      const footer = `
        <button class="btn btn-secondary" onclick="window.closeModal()">Cancel</button>
        <button class="btn btn-primary" onclick="window.submitEditUser('${escapeHtml(u.id)}')">Save Changes</button>
      `;
      openModal(`Edit Rider: ${u.rider_name}`, html, footer);
    } catch (err) {}
  };

  window.submitEditUser = async function(id) {
    const riderName = document.getElementById('edit-rider-name').value.trim();
    const email = document.getElementById('edit-rider-email').value.trim();
    const phone = document.getElementById('edit-rider-phone').value.trim();
    const bikeModel = document.getElementById('edit-rider-bike').value.trim();
    const bikeNickname = document.getElementById('edit-rider-nickname').value.trim();
    const status = document.getElementById('edit-rider-status').value;
    if (!riderName) {
      showToast('Rider name is required');
      return;
    }
    try {
      await api(`/users/${id}`, {
        method: 'PATCH',
        body: JSON.stringify({ riderName, email, phone, bikeModel, bikeNickname, status })
      });
      window.closeModal();
      showToast('Rider profile updated');
      renderUsers();
    } catch (err) {}
  };

  window.setUserStatus = async function(id, status) {
    try {
      await api(`/users/${id}`, {
        method: 'PATCH',
        body: JSON.stringify({ status })
      });
      showToast(`Rider status updated to ${status}`);
      renderUsers();
    } catch (err) {}
  };

  window.inspectUser = async function(id) {
    try {
      const data = await api(`/users/${id}`);
      const u = data.user;
      const html = `
        <div style="font-size: 12.5px; line-height: 1.6;">
          <div style="display: grid; grid-template-columns: 1fr 1fr; gap: 10px; margin-bottom: 16px;">
            <div><strong>Rider Name:</strong> ${escapeHtml(u.rider_name)}</div>
            <div><strong>Account ID:</strong> <code>${escapeHtml(u.id)}</code></div>
            <div><strong>Email:</strong> ${escapeHtml(u.email || 'None')}</div>
            <div><strong>Phone:</strong> ${escapeHtml(u.phone || 'None')}</div>
            <div><strong>Registered Bike:</strong> ${escapeHtml(u.bike_model || 'None')}</div>
            <div><strong>Bike Nickname:</strong> ${escapeHtml(u.bike_nickname || 'None')}</div>
            <div><strong>Status:</strong> <span class="badge ${escapeHtml(u.status)}">${escapeHtml(u.status)}</span></div>
            <div><strong>Registered Date:</strong> ${new Date(u.registered_at).toLocaleString()}</div>
          </div>
          <hr style="border: none; border-top: 1px solid var(--border-color); margin: 14px 0;">
          <h4 style="font-size: 12px; font-weight: 800; text-transform: uppercase; margin-bottom: 8px;">Associated Diagnostic Reports (${data.reports.length})</h4>
          ${data.reports.length === 0 ? '<div style="color: var(--text-muted);">No diagnostic reports sent by this rider.</div>' :
            data.reports.map(r => `<div>• <strong>${escapeHtml(r.report_id)}</strong> (${new Date(r.submitted_at).toLocaleDateString()}) - ${r.modules_passed} Pass / ${r.modules_failed} Fail</div>`).join('')}
        </div>
      `;
      openModal(`Rider Profile: ${u.rider_name}`, html);
    } catch (err) {}
  };

  window.requestUserDeletion = async function(id, name) {
    if (!confirm(`Are you sure you want to mark rider "${name}" for DPDP Act deletion?`)) return;
    try {
      await api(`/users/${id}/request-deletion`, { method: 'POST' });
      showToast(`User ${name} marked for deletion`);
      renderUsers();
    } catch (err) {}
  };

  window.purgeUser = async function(id, name) {
    if (!confirm(`PERMANENT WARNING: This will permanently delete all records for rider "${name}". This cannot be undone.`)) return;
    try {
      await api(`/users/${id}/purge`, { method: 'DELETE' });
      showToast(`User records permanently purged`);
      renderUsers();
    } catch (err) {}
  };

  // 3. DOWNLOADS & APP INSTALLS MODULE
  async function renderDownloads() {
    try {
      const data = await api('/telemetry/installations?limit=50');
      const agg = data.aggregations;

      viewContainer.innerHTML = `
        <div class="metrics-grid">
          <div class="metric-card accent">
            <div class="metric-header">Active App Installations</div>
            <div class="metric-value">${data.pagination.total}</div>
            <div class="metric-subtitle">Direct APK Heartbeats</div>
          </div>

          <div class="metric-card">
            <div class="metric-header">Google Play Store Status</div>
            <div class="metric-value" style="font-size: 15px; color: var(--status-warning);">Not Connected</div>
            <div class="metric-subtitle">Pending Store Release</div>
          </div>

          <div class="metric-card">
            <div class="metric-header">Installation Source</div>
            <div class="metric-value" style="font-size: 16px;">Direct APK (100%)</div>
            <div class="metric-subtitle">Sideload / Local Distribution</div>
          </div>
        </div>

        <div style="background: rgba(255, 179, 0, 0.08); border: 1px solid rgba(255, 179, 0, 0.25); border-radius: var(--radius-lg); padding: 14px 18px; margin-bottom: 20px; font-size: 12px; color: #FFCC66;">
          ⚠️ <strong>Store Transparency Notice:</strong> The READY TO NAVIGATE companion application is currently distributed directly via compiled APK builds. Play Store download statistics, conversion funnels, and store uninstall metrics will automatically connect once the application is published on the Google Play Console.
        </div>

        <div class="panel">
          <div class="panel-header">
            <div class="panel-title">Anonymous Device Installations (Consent Verified)</div>
          </div>
          <div class="table-responsive">
            <table class="data-table">
              <thead>
                <tr>
                  <th>Anonymous Device Hash</th>
                  <th>Device Model</th>
                  <th>Manufacturer</th>
                  <th>Android OS Version</th>
                  <th>App Version</th>
                  <th>Last Active</th>
                </tr>
              </thead>
              <tbody>
                ${data.installations.length === 0 ? '<tr><td colspan="6" style="text-align: center; color: var(--text-muted);">No device telemetry heartbeats received yet. When users run the app, anonymous heartbeats will appear here.</td></tr>' :
                  data.installations.map(d => `
                    <tr>
                      <td><code>${d.device_id.substring(0, 16)}...</code></td>
                      <td><strong>${d.device_model}</strong></td>
                      <td>${d.manufacturer}</td>
                      <td>${d.os_version}</td>
                      <td>${d.app_version}</td>
                      <td>${new Date(d.last_heartbeat_at).toLocaleString()}</td>
                    </tr>
                  `).join('')}
              </tbody>
            </table>
          </div>
        </div>
      `;
    } catch (err) {
      viewContainer.innerHTML = `<div style="color: var(--status-failed);">Error: ${err.message}</div>`;
    }
  }

  // 4. BUGS & CRASH ANALYTICS MODULE
  let bugsSeverityFilter = 'all';

  async function renderBugs() {
    try {
      const params = new URLSearchParams({ limit: '50' });
      if (bugsSeverityFilter && bugsSeverityFilter !== 'all') {
        params.set('severity', bugsSeverityFilter);
      }
      const data = await api(`/errors?${params.toString()}`);
      viewContainer.innerHTML = `
        <div class="panel">
          <div class="panel-header">
            <div class="panel-title">Reported Application Exceptions & Crashes (${data.pagination.total})</div>
            <div class="panel-actions">
              <select class="form-control" style="width: auto; padding: 4px 8px;" id="filter-bug-severity" onchange="window.filterBugs()">
                <option value="all" ${bugsSeverityFilter === 'all' ? 'selected' : ''}>All Severities</option>
                <option value="critical" ${bugsSeverityFilter === 'critical' ? 'selected' : ''}>Critical</option>
                <option value="high" ${bugsSeverityFilter === 'high' ? 'selected' : ''}>High</option>
                <option value="medium" ${bugsSeverityFilter === 'medium' ? 'selected' : ''}>Medium</option>
                <option value="low" ${bugsSeverityFilter === 'low' ? 'selected' : ''}>Low</option>
              </select>
            </div>
          </div>
          <div class="table-responsive">
            <table class="data-table">
              <thead>
                <tr>
                  <th>Bug ID</th>
                  <th>Severity</th>
                  <th>Category</th>
                  <th>Error Message</th>
                  <th>Affected Module</th>
                  <th>Occurrences</th>
                  <th>Status</th>
                  <th>Last Seen</th>
                  <th>Action</th>
                </tr>
              </thead>
              <tbody>
                ${data.bugs.length === 0 ? '<tr><td colspan="9" style="text-align: center; color: var(--text-muted);">No crash or exception reports matching filter.</td></tr>' :
                  data.bugs.map(b => `
                    <tr>
                      <td><code>${escapeHtml(b.error_id)}</code></td>
                      <td><span class="badge ${escapeHtml(b.severity)}">${escapeHtml(b.severity)}</span></td>
                      <td>${escapeHtml(b.category)}</td>
                      <td style="max-width: 280px; overflow: hidden; text-overflow: ellipsis; white-space: nowrap;">${escapeHtml(b.error_message)}</td>
                      <td><strong>${escapeHtml(b.affected_module)}</strong></td>
                      <td><span class="badge info">${b.occurrences}x</span></td>
                      <td><span class="badge ${escapeHtml(b.status)}">${escapeHtml(b.status)}</span></td>
                      <td>${new Date(b.last_seen_at).toLocaleString()}</td>
                      <td>
                        <button class="btn btn-secondary btn-sm" onclick="window.inspectBug('${escapeHtml(b.error_id)}')">Inspect</button>
                      </td>
                    </tr>
                  `).join('')}
              </tbody>
            </table>
          </div>
        </div>
      `;
    } catch (err) {
      viewContainer.innerHTML = `<div style="color: var(--status-failed);">Error: ${escapeHtml(err.message)}</div>`;
    }
  }

  window.filterBugs = function() {
    const el = document.getElementById('filter-bug-severity');
    bugsSeverityFilter = el ? el.value : 'all';
    renderBugs();
  };

  window.inspectBug = async function(id) {
    try {
      const data = await api(`/errors/${id}`);
      const b = data.bug;
      const html = `
        <div style="font-size: 12.5px; line-height: 1.5;">
          <div style="margin-bottom: 12px;"><strong>Error Message:</strong><br><code style="color: #FF5555; background: #000; padding: 6px; display: block; border-radius: 6px; margin-top: 4px;">${b.error_message}</code></div>
          <div style="display: grid; grid-template-columns: 1fr 1fr; gap: 8px; margin-bottom: 12px;">
            <div><strong>Severity:</strong> <span class="badge ${b.severity}">${b.severity}</span></div>
            <div><strong>Occurrences:</strong> ${b.occurrences}</div>
            <div><strong>Module:</strong> ${b.affected_module}</div>
            <div><strong>App Version:</strong> ${b.app_version}</div>
            <div><strong>Device:</strong> ${b.device_model} (${b.os_version})</div>
            <div><strong>Status:</strong> <span class="badge ${b.status}">${b.status}</span></div>
          </div>
          <div><strong>Sanitized Stack Trace:</strong><pre style="background: #000; color: #88C0D0; padding: 10px; border-radius: 6px; font-size: 11px; max-height: 180px; overflow-y: auto; white-space: pre-wrap; margin-top: 4px;">${b.sanitized_stack_trace || 'No stack trace captured.'}</pre></div>
          <div style="margin-top: 14px;">
            <label class="form-label">Update Status & Resolution</label>
            <div style="display: flex; gap: 10px;">
              <select class="form-control" id="modal-bug-status" style="width: 140px;">
                <option value="new" ${b.status === 'new' ? 'selected' : ''}>New</option>
                <option value="investigating" ${b.status === 'investigating' ? 'selected' : ''}>Investigating</option>
                <option value="fixed" ${b.status === 'fixed' ? 'selected' : ''}>Fixed</option>
                <option value="closed" ${b.status === 'closed' ? 'selected' : ''}>Closed</option>
              </select>
              <input type="text" class="form-control" id="modal-bug-notes" placeholder="Resolution notes..." value="${b.resolution_notes || ''}">
            </div>
          </div>
        </div>
      `;
      const footer = `
        <button class="btn btn-secondary" onclick="window.closeModal()">Cancel</button>
        <button class="btn btn-primary" onclick="window.saveBugUpdate('${b.error_id}')">Save Changes</button>
      `;
      openModal(`Bug Details: ${b.error_id}`, html, footer);
    } catch (err) {}
  };

  window.saveBugUpdate = async function(id) {
    const status = document.getElementById('modal-bug-status').value;
    const resolution_notes = document.getElementById('modal-bug-notes').value;
    try {
      await api(`/errors/${id}`, {
        method: 'PATCH',
        body: JSON.stringify({ status, resolution_notes })
      });
      showToast('Bug status updated');
      window.closeModal();
      renderBugs();
    } catch (err) {}
  };

  // 5. DIAGNOSTIC REPORT CENTER MODULE
  let diagFilterStatus = 'all';
  let diagSearchQuery = '';

  async function renderDiagnostics() {
    try {
      let url = '/diagnostics?limit=50';
      if (diagFilterStatus && diagFilterStatus !== 'all') url += `&status=${encodeURIComponent(diagFilterStatus)}`;
      if (diagSearchQuery.trim()) url += `&search=${encodeURIComponent(diagSearchQuery.trim())}`;

      const data = await api(url);
      viewContainer.innerHTML = `
        <div class="panel">
          <div class="panel-header" style="flex-wrap: wrap; gap: 10px;">
            <div>
              <div class="panel-title">DIAGNOSTIC REPORTS (${data.pagination.total})</div>
              <div style="font-size: 11px; color: var(--text-muted);">Centralized Diagnostic Reporting System • Real-Time Rider Telemetry & Logs</div>
            </div>
            <div style="display: flex; gap: 8px; flex-wrap: wrap; align-items: center;">
              <input type="text" id="diag-search-input" class="form-control" style="width: 230px; font-size: 12px;" placeholder="Search Report ID, App ID, Rider..." value="${diagSearchQuery}">
              <select id="diag-status-filter" class="form-control" style="width: 140px; font-size: 12px;">
                <option value="all" ${diagFilterStatus === 'all' ? 'selected' : ''}>All Statuses</option>
                <option value="New" ${diagFilterStatus === 'New' ? 'selected' : ''}>New</option>
                <option value="Reviewing" ${diagFilterStatus === 'Reviewing' ? 'selected' : ''}>Reviewing</option>
                <option value="Resolved" ${diagFilterStatus === 'Resolved' ? 'selected' : ''}>Resolved</option>
              </select>
              <button class="btn btn-primary btn-sm" onclick="window.applyDiagFilters()">Filter</button>
              <button class="btn btn-secondary btn-sm" onclick="window.resetDiagFilters()">Reset</button>
            </div>
          </div>
          <div class="table-responsive">
            <table class="data-table">
              <thead>
                <tr>
                  <th>Report ID</th>
                  <th>App ID</th>
                  <th>Rider Name</th>
                  <th>Motorcycle</th>
                  <th>App Version</th>
                  <th>Submitted At</th>
                  <th style="text-align: center;">Total Events</th>
                  <th style="text-align: center;">Warnings</th>
                  <th style="text-align: center;">Errors</th>
                  <th>Status</th>
                  <th>Action</th>
                </tr>
              </thead>
              <tbody>
                ${data.reports.length === 0 ? '<tr><td colspan="11" style="text-align: center; padding: 24px; color: var(--text-muted);">No diagnostic reports found. Submitted reports from riders will appear here.</td></tr>' :
                  data.reports.map(r => `
                    <tr>
                      <td><code style="color: var(--accent); font-weight: 700;">${r.report_id}</code></td>
                      <td><code>${r.app_id}</code></td>
                      <td><strong>${r.rider_name}</strong></td>
                      <td>${r.bike_model}</td>
                      <td><span style="font-size: 11.5px; opacity: 0.9;">${r.app_version}</span></td>
                      <td style="font-size: 11.5px; color: var(--text-muted);">${new Date(r.submitted_at).toLocaleString()}</td>
                      <td style="text-align: center; font-weight: 700;">${r.total_events}</td>
                      <td style="text-align: center;">
                        <span style="color: var(--status-warning); font-weight: 700;">${r.warnings_count}</span>
                      </td>
                      <td style="text-align: center;">
                        <span style="color: var(--status-failed); font-weight: 700;">${r.errors_count}</span>
                      </td>
                      <td><span class="badge ${r.status ? r.status.toLowerCase() : 'new'}">${r.status || 'New'}</span></td>
                      <td>
                        <button class="btn btn-secondary btn-sm" onclick="window.inspectDiagnostic('${r.report_id}')">Inspect</button>
                      </td>
                    </tr>
                  `).join('')}
              </tbody>
            </table>
          </div>
        </div>
      `;

      // Enter key triggers filter
      const sInput = document.getElementById('diag-search-input');
      if (sInput) {
        sInput.addEventListener('keydown', (e) => {
          if (e.key === 'Enter') window.applyDiagFilters();
        });
      }
    } catch (err) {
      viewContainer.innerHTML = `<div style="color: var(--status-failed);">Error loading diagnostic reports: ${err.message}</div>`;
    }
  }

  window.applyDiagFilters = function() {
    diagSearchQuery = (document.getElementById('diag-search-input')?.value || '').trim();
    diagFilterStatus = document.getElementById('diag-status-filter')?.value || 'all';
    renderDiagnostics();
  };

  window.resetDiagFilters = function() {
    diagSearchQuery = '';
    diagFilterStatus = 'all';
    renderDiagnostics();
  };

  window.inspectDiagnostic = async function(id) {
    try {
      const data = await api(`/diagnostics/${id}`);
      const r = data.report;
      const logs = data.categorized_logs || {};
      const problems = data.detected_problems || [];

      window._currentDiagLogs = logs;

      const logCategories = [
        { key: 'bluetooth', title: 'Bluetooth Logs', count: (logs.bluetooth || []).length, icon: '📶' },
        { key: 'gps', title: 'GPS & Location Logs', count: (logs.gps || []).length, icon: '📍' },
        { key: 'navigation', title: 'Navigation Logs', count: (logs.navigation || []).length, icon: '🧭' },
        { key: 'rideRecording', title: 'Ride Recording Logs', count: (logs.rideRecording || []).length, icon: '🏍️' },
        { key: 'tftGatt', title: 'TFT / GATT Logs', count: (logs.tftGatt || []).length, icon: '📟' },
        { key: 'fuelExpenses', title: 'Fuel & Expenses Logs', count: (logs.fuelExpenses || []).length, icon: '⛽' },
        { key: 'applicationErrors', title: 'Errors & Crash Logs', count: (logs.applicationErrors || []).length, icon: '⚠️' }
      ];

      const html = `
        <div style="font-size: 12.5px; line-height: 1.5;">
          <!-- 1. User Information Card -->
          <div style="background: rgba(255,255,255,0.03); border: 1px solid var(--border-color); border-radius: 8px; padding: 12px 16px; margin-bottom: 12px;">
            <div style="font-size: 11px; text-transform: uppercase; font-weight: 800; color: var(--accent); letter-spacing: 0.8px; margin-bottom: 8px;">
              User Information
            </div>
            <div style="display: grid; grid-template-columns: repeat(auto-fit, minmax(180px, 1fr)); gap: 10px;">
              <div><span style="color: var(--text-muted);">Rider Name:</span> <strong>${r.rider_name}</strong></div>
              <div><span style="color: var(--text-muted);">Unique App ID:</span> <code>${r.app_id}</code></div>
              <div><span style="color: var(--text-muted);">Motorcycle:</span> <strong>${r.bike_model}</strong></div>
              <div><span style="color: var(--text-muted);">App Version:</span> <strong>${r.app_version}</strong></div>
              <div><span style="color: var(--text-muted);">Android Version:</span> <strong>${r.android_version}</strong></div>
              <div><span style="color: var(--text-muted);">Submitted At:</span> ${new Date(r.submitted_at).toLocaleString()}</div>
            </div>
          </div>

          <!-- 2. Diagnostic Summary -->
          <div style="display: grid; grid-template-columns: repeat(4, 1fr); gap: 10px; margin-bottom: 14px;">
            <div style="background: rgba(41, 121, 255, 0.08); border: 1px solid rgba(41, 121, 255, 0.25); border-radius: 8px; padding: 10px; text-align: center;">
              <div style="font-size: 10px; color: var(--text-muted); text-transform: uppercase; font-weight: 700;">Total Events</div>
              <div style="font-size: 20px; font-weight: 900; color: #2979FF; margin-top: 2px;">${r.total_events}</div>
            </div>
            <div style="background: rgba(255, 179, 0, 0.08); border: 1px solid rgba(255, 179, 0, 0.25); border-radius: 8px; padding: 10px; text-align: center;">
              <div style="font-size: 10px; color: var(--text-muted); text-transform: uppercase; font-weight: 700;">Warnings</div>
              <div style="font-size: 20px; font-weight: 900; color: #FFB300; margin-top: 2px;">${r.warnings_count}</div>
            </div>
            <div style="background: rgba(255, 61, 0, 0.08); border: 1px solid rgba(255, 61, 0, 0.25); border-radius: 8px; padding: 10px; text-align: center;">
              <div style="font-size: 10px; color: var(--text-muted); text-transform: uppercase; font-weight: 700;">Errors</div>
              <div style="font-size: 20px; font-weight: 900; color: #FF3D00; margin-top: 2px;">${r.errors_count}</div>
            </div>
            <div style="background: rgba(0, 230, 118, 0.08); border: 1px solid rgba(0, 230, 118, 0.25); border-radius: 8px; padding: 10px; text-align: center;">
              <div style="font-size: 10px; color: var(--text-muted); text-transform: uppercase; font-weight: 700;">Report Status</div>
              <div style="font-size: 16px; font-weight: 900; color: ${r.status === 'Resolved' ? '#00E676' : (r.status === 'Reviewing' ? '#FFB300' : '#2979FF')}; margin-top: 5px;">${r.status}</div>
            </div>
          </div>

          <!-- 3. Automatic Problem Identification -->
          ${problems.length > 0 ? `
            <div style="background: rgba(255, 61, 0, 0.05); border: 1px solid rgba(255, 61, 0, 0.3); border-radius: 8px; padding: 12px 16px; margin-bottom: 14px;">
              <div style="display: flex; align-items: center; justify-content: space-between; margin-bottom: 8px;">
                <div style="font-size: 11px; font-weight: 800; color: #FF3D00; text-transform: uppercase; letter-spacing: 0.8px;">
                  ⚠️ Automatic Problem Identification (${problems.length} Detected)
                </div>
                <span class="badge critical" style="font-size: 10px;">Action Required</span>
              </div>
              <div style="display: flex; flex-direction: column; gap: 8px;">
                ${problems.map(p => `
                  <div style="background: rgba(0,0,0,0.4); border-left: 3px solid ${p.severity === 'critical' ? '#FF3D00' : '#FFB300'}; padding: 8px 12px; border-radius: 0 6px 6px 0;">
                    <div style="display: flex; justify-content: space-between; font-weight: 700; color: #fff;">
                      <span>[${p.category}] ${p.title}</span>
                      <span style="font-size: 11px; color: var(--text-muted);">${new Date(p.timestamp).toLocaleTimeString()}</span>
                    </div>
                    <div style="color: rgba(255,255,255,0.8); font-size: 11.5px; margin-top: 2px;">${p.details}</div>
                  </div>
                `).join('')}
              </div>
            </div>
          ` : `
            <div style="background: rgba(0, 230, 118, 0.05); border: 1px solid rgba(0, 230, 118, 0.2); border-radius: 8px; padding: 10px 14px; margin-bottom: 14px; color: #00E676; font-size: 12px;">
              ✓ No critical recurring problems identified in this session. All subsystems operated within baseline parameters.
            </div>
          `}

          <!-- 4. Separate Log Categories -->
          <div style="margin-bottom: 14px;">
            <div style="display: flex; justify-content: space-between; align-items: center; margin-bottom: 8px;">
              <div style="font-size: 11px; font-weight: 800; color: var(--accent); text-transform: uppercase; letter-spacing: 0.8px;">
                Separate Log Categories
              </div>
              <input type="text" id="diag-modal-log-filter" class="form-control" style="width: 180px; font-size: 11px; padding: 4px 8px;" placeholder="Filter events in category..." oninput="window.filterDiagCategoryEvents()">
            </div>
            <!-- Category Chips -->
            <div style="display: flex; gap: 6px; overflow-x: auto; padding-bottom: 6px; border-bottom: 1px solid var(--border-color); margin-bottom: 10px;">
              ${logCategories.map((c, idx) => `
                <button type="button" class="btn btn-sm ${idx === 0 ? 'btn-primary' : 'btn-secondary'}" id="diag-tab-btn-${c.key}" onclick="window.switchDiagCategoryTab('${c.key}')" style="font-size: 11px; padding: 5px 10px; white-space: nowrap;">
                  ${c.icon} ${c.title} (${c.count})
                </button>
              `).join('')}
            </div>
            <!-- Log Entries Viewer -->
            <div id="diag-category-events-container" style="background: #090A0F; border: 1px solid var(--border-color); border-radius: 8px; max-height: 220px; overflow-y: auto; padding: 8px; font-family: monospace; font-size: 11px;">
              <!-- Populated by window.switchDiagCategoryTab -->
            </div>
          </div>

          <!-- 5. Triage Status & Resolution Notes -->
          <div style="background: rgba(255,255,255,0.03); border: 1px solid var(--border-color); border-radius: 8px; padding: 12px 16px;">
            <label class="form-label" style="font-weight: 800; color: #fff; margin-bottom: 6px;">Support Triage & Troubleshooting Notes</label>
            <div style="display: flex; gap: 10px; flex-wrap: wrap;">
              <select class="form-control" id="modal-diag-status" style="width: 160px;">
                <option value="New" ${r.status === 'New' ? 'selected' : ''}>New</option>
                <option value="Reviewing" ${r.status === 'Reviewing' ? 'selected' : ''}>Reviewing</option>
                <option value="Resolved" ${r.status === 'Resolved' ? 'selected' : ''}>Resolved</option>
              </select>
              <input type="text" class="form-control" id="modal-diag-notes" style="flex: 1; min-width: 200px;" placeholder="Add internal troubleshooting notes..." value="${r.resolution_notes || ''}">
            </div>
          </div>
        </div>
      `;

      const footer = `
        <button class="btn btn-secondary" onclick="window.closeModal()">Close</button>
        <button type="button" class="btn btn-secondary" onclick="window.downloadDiagnosticExport('${escapeHtml(r.report_id)}')">📥 Export Report JSON</button>
        <button class="btn btn-primary" onclick="window.saveDiagnosticUpdate('${escapeHtml(r.report_id)}')">Save Status & Notes</button>
      `;

      openModal(`Diagnostic Report Inspector: ${r.report_id}`, html, footer, true);

      // Render initial category tab
      window.switchDiagCategoryTab('bluetooth');
    } catch (err) {
      showToast('Error loading report: ' + err.message, 'error');
    }
  };

  window.switchDiagCategoryTab = function(categoryKey) {
    window._activeDiagCategory = categoryKey;
    const allBtns = document.querySelectorAll('[id^="diag-tab-btn-"]');
    allBtns.forEach(btn => {
      btn.className = 'btn btn-sm btn-secondary';
    });
    const targetBtn = document.getElementById(`diag-tab-btn-${categoryKey}`);
    if (targetBtn) targetBtn.className = 'btn btn-sm btn-primary';

    window.filterDiagCategoryEvents();
  };

  window.filterDiagCategoryEvents = function() {
    const key = window._activeDiagCategory || 'bluetooth';
    const logs = window._currentDiagLogs || {};
    const events = logs[key] || [];
    const filterText = (document.getElementById('diag-modal-log-filter')?.value || '').toLowerCase().trim();
    const container = document.getElementById('diag-category-events-container');
    if (!container) return;

    const filtered = filterText ? events.filter(e => {
      const str = `${e.timestamp || ''} ${e.eventType || ''} ${JSON.stringify(e.details || {})}`.toLowerCase();
      return str.includes(filterText);
    }) : events;

    if (filtered.length === 0) {
      container.innerHTML = `<div style="color: var(--text-muted); padding: 12px; text-align: center;">No recorded events in this category${filterText ? ' matching filter' : ''}.</div>`;
      return;
    }

    container.innerHTML = filtered.map(e => {
      const sev = (e.severity || 'info').toLowerCase();
      const color = sev === 'error' ? '#FF3D00' : (sev === 'warning' ? '#FFB300' : '#00E676');
      const detailsStr = e.details && Object.keys(e.details).length > 0 ? JSON.stringify(e.details) : '';
      return `
        <div style="padding: 4px 6px; border-bottom: 1px solid rgba(255,255,255,0.05); display: flex; gap: 8px; align-items: flex-start;">
          <span style="color: var(--text-muted); font-size: 10px; min-width: 130px;">${e.timestamp ? new Date(e.timestamp).toLocaleTimeString() : 'N/A'}</span>
          <span style="color: ${color}; font-weight: bold; min-width: 50px;">[${(e.severity || 'INFO').toUpperCase()}]</span>
          <span style="color: #fff; font-weight: 600; min-width: 140px;">${e.eventType || 'EVENT'}</span>
          <span style="color: rgba(255,255,255,0.7); flex: 1; word-break: break-all;">${detailsStr}</span>
        </div>
      `;
    }).join('');
  };

  window.saveDiagnosticUpdate = async function(id) {
    const status = document.getElementById('modal-diag-status').value;
    const resolution_notes = document.getElementById('modal-diag-notes').value;
    try {
      await api(`/diagnostics/${id}`, {
        method: 'PATCH',
        body: JSON.stringify({ status, resolution_notes })
      });
      showToast('Diagnostic status and notes saved successfully');
      window.closeModal();
      renderDiagnostics();
    } catch (err) {
      showToast('Error saving update: ' + err.message, 'error');
    }
  };

  // 6. SUPPORT TICKETS MODULE
  async function renderSupport() {
    try {
      const data = await api('/support/tickets?limit=50');
      viewContainer.innerHTML = `
        <div class="panel">
          <div class="panel-header">
            <div class="panel-title">Customer Support Tickets (${data.pagination.total})</div>
          </div>
          <div class="table-responsive">
            <table class="data-table">
              <thead>
                <tr>
                  <th>Ticket ID</th>
                  <th>Rider</th>
                  <th>Category</th>
                  <th>Subject</th>
                  <th>Priority</th>
                  <th>Status</th>
                  <th>Created</th>
                  <th>Action</th>
                </tr>
              </thead>
              <tbody>
                ${data.tickets.length === 0 ? '<tr><td colspan="8" style="text-align: center; color: var(--text-muted);">No support tickets open.</td></tr>' :
                  data.tickets.map(t => `
                    <tr>
                      <td><code>${t.ticket_id}</code></td>
                      <td><strong>${t.rider_name}</strong></td>
                      <td>${t.category}</td>
                      <td><strong>${t.subject}</strong></td>
                      <td><span class="badge ${t.priority}">${t.priority}</span></td>
                      <td><span class="badge ${t.status}">${t.status}</span></td>
                      <td>${new Date(t.created_at).toLocaleString()}</td>
                      <td>
                        <button class="btn btn-primary btn-sm" onclick="window.openSupportTicket('${t.ticket_id}')">Open & Reply</button>
                      </td>
                    </tr>
                  `).join('')}
              </tbody>
            </table>
          </div>
        </div>
      `;
    } catch (err) {
      viewContainer.innerHTML = `<div style="color: var(--status-failed);">Error: ${err.message}</div>`;
    }
  }

  window.openSupportTicket = async function(id) {
    try {
      const data = await api(`/support/tickets/${id}`);
      const t = data.ticket;
      const replies = data.replies;

      const html = `
        <div style="font-size: 12.5px; line-height: 1.5;">
          <div style="display: grid; grid-template-columns: 1fr 1fr; gap: 8px; margin-bottom: 12px;">
            <div><strong>Rider:</strong> ${t.rider_name} (${t.contact_email || 'No email'})</div>
            <div><strong>Motorcycle:</strong> ${t.bike_model || 'Unspecified'}</div>
            <div><strong>Category:</strong> ${t.category}</div>
            <div><strong>Priority:</strong> <span class="badge ${t.priority}">${t.priority}</span></div>
          </div>
          <div style="margin-bottom: 14px;">
            <strong>Initial Problem Statement:</strong>
            <div style="background: rgba(255,255,255,0.05); padding: 10px; border-radius: 6px; margin-top: 4px;">${t.description}</div>
          </div>
          <hr style="border: none; border-top: 1px solid var(--border-color); margin: 12px 0;">
          <h4 style="font-size: 11.5px; font-weight: 800; text-transform: uppercase; margin-bottom: 8px;">Conversation History (${replies.length})</h4>
          <div style="max-height: 180px; overflow-y: auto; display: flex; flex-direction: column; gap: 8px; margin-bottom: 12px;">
            ${replies.length === 0 ? '<div style="color: var(--text-muted); font-size: 11.5px;">No replies recorded yet.</div>' :
              replies.map(r => `
                <div style="background: ${r.is_internal_note ? 'rgba(255, 179, 0, 0.1)' : 'rgba(41, 121, 255, 0.1)'}; border-left: 3px solid ${r.is_internal_note ? '#FFB300' : '#2979FF'}; padding: 8px 12px; border-radius: 4px;">
                  <div style="display: flex; justify-content: space-between; font-size: 10.5px; margin-bottom: 3px; color: var(--text-muted);">
                    <span><strong>${r.author_name}</strong> (${r.is_internal_note ? 'Internal Note' : r.author_role})</span>
                    <span>${new Date(r.created_at).toLocaleString()}</span>
                  </div>
                  <div>${r.message}</div>
                </div>
              `).join('')}
          </div>
          <div>
            <label class="form-label">Update Ticket Status & Priority</label>
            <div style="display: flex; gap: 10px; margin-bottom: 12px;">
              <select class="form-control" id="modal-ticket-status" style="flex: 1;">
                <option value="received" ${t.status === 'received' ? 'selected' : ''}>Received</option>
                <option value="underReview" ${t.status === 'underReview' ? 'selected' : ''}>Under Review</option>
                <option value="troubleshootingSuggested" ${t.status === 'troubleshootingSuggested' ? 'selected' : ''}>Troubleshooting Suggested</option>
                <option value="waitingForRider" ${t.status === 'waitingForRider' ? 'selected' : ''}>Waiting For Rider</option>
                <option value="resolved" ${t.status === 'resolved' ? 'selected' : ''}>Resolved</option>
                <option value="closed" ${t.status === 'closed' ? 'selected' : ''}>Closed</option>
              </select>
              <select class="form-control" id="modal-ticket-priority" style="width: 140px;">
                <option value="low" ${t.priority === 'low' ? 'selected' : ''}>Low</option>
                <option value="medium" ${t.priority === 'medium' ? 'selected' : ''}>Medium</option>
                <option value="high" ${t.priority === 'high' ? 'selected' : ''}>High</option>
                <option value="critical" ${t.priority === 'critical' ? 'selected' : ''}>Critical</option>
              </select>
              <button type="button" class="btn btn-secondary btn-sm" onclick="window.saveSupportTicketStatus('${escapeHtml(t.ticket_id)}')">Save Status</button>
            </div>
            <label class="form-label">Add Reply or Internal Note</label>
            <textarea class="form-control" id="modal-ticket-reply" rows="3" placeholder="Type customer response or internal technical note..."></textarea>
            <label style="display: flex; align-items: center; gap: 8px; font-size: 11.5px; margin-top: 8px; cursor: pointer;">
              <input type="checkbox" id="modal-ticket-is-note"> Save as Internal Note (hidden from rider)
            </label>
          </div>
        </div>
      `;
      const footer = `
        <button class="btn btn-secondary" onclick="window.closeModal()">Close</button>
        <button class="btn btn-primary" onclick="window.sendTicketReply('${escapeHtml(t.ticket_id)}')">Send Response</button>
      `;
      openModal(`Ticket: ${t.ticket_id} - ${t.subject}`, html, footer);
    } catch (err) {}
  };

  window.saveSupportTicketStatus = async function(id) {
    const status = document.getElementById('modal-ticket-status').value;
    const priority = document.getElementById('modal-ticket-priority').value;
    try {
      await api(`/support/tickets/${id}`, {
        method: 'PATCH',
        body: JSON.stringify({ status, priority })
      });
      showToast(`Ticket updated to ${status}`);
      renderSupport();
      window.openSupportTicket(id);
    } catch (err) {}
  };

  window.sendTicketReply = async function(id) {
    const message = document.getElementById('modal-ticket-reply').value.trim();
    const is_internal_note = document.getElementById('modal-ticket-is-note').checked ? 1 : 0;
    if (!message) return showToast('Please enter a response message');

    try {
      await api(`/support/tickets/${id}/replies`, {
        method: 'POST',
        body: JSON.stringify({ message, is_internal_note })
      });
      showToast(is_internal_note ? 'Internal note added' : 'Reply sent to rider');
      window.openSupportTicket(id);
    } catch (err) {}
  };

  // 7. BIKE & DEVICE COMPATIBILITY MATRIX
  async function renderCompatibility() {
    try {
      const data = await api('/compatibility/models');
      viewContainer.innerHTML = `
        <div class="panel">
          <div class="panel-header">
            <div class="panel-title">Tested Motorcycle Model Compatibility & BLE Success Rates</div>
          </div>
          <div class="table-responsive">
            <table class="data-table">
              <thead>
                <tr>
                  <th>Motorcycle Model</th>
                  <th>BLE Connect Success</th>
                  <th>TFT Protocol Rate</th>
                  <th>Display Mode</th>
                  <th>Compatibility Status</th>
                  <th>Last Reported</th>
                </tr>
              </thead>
              <tbody>
                ${data.bikeModels.map(m => `
                  <tr>
                    <td><strong>${m.bike_model}</strong></td>
                    <td><span style="color: var(--status-healthy); font-weight: 700;">${m.bleSuccessRate}</span> (${m.ble_success_count}/${m.ble_success_count + m.ble_fail_count})</td>
                    <td>${m.tftSuccessRate}</td>
                    <td>${m.hud_mode_count > 0 ? '<span class="badge info">Smartphone HUD Mode</span>' : '<span class="badge healthy">Full-Color TFT</span>'}</td>
                    <td><span class="badge ${m.compatibility_status.toLowerCase()}">${m.compatibility_status}</span></td>
                    <td>${new Date(m.last_reported_at).toLocaleDateString()}</td>
                  </tr>
                `).join('')}
              </tbody>
            </table>
          </div>
        </div>

        <div style="display: grid; grid-template-columns: 1fr 1fr; gap: 20px;">
          <div class="panel">
            <div class="panel-header">
              <div class="panel-title">Top Active Android Devices</div>
            </div>
            <div style="padding: 16px;">
              ${data.topDevices.length === 0 ? '<div style="color: var(--text-muted);">No device telemetry recorded yet.</div>' :
                data.topDevices.map(d => `
                  <div style="display: flex; justify-content: space-between; padding: 8px 0; border-bottom: 1px solid var(--border-color); font-size: 12px;">
                    <span><strong>${d.manufacturer}</strong> ${d.device_model}</span>
                    <span class="badge info">${d.active_count} active</span>
                  </div>
                `).join('')}
            </div>
          </div>

          <div class="panel">
            <div class="panel-header">
              <div class="panel-title">Android OS Distribution</div>
            </div>
            <div style="padding: 16px;">
              ${data.osVersions.length === 0 ? '<div style="color: var(--text-muted);">No OS distribution records.</div>' :
                data.osVersions.map(o => `
                  <div style="display: flex; justify-content: space-between; padding: 8px 0; border-bottom: 1px solid var(--border-color); font-size: 12px;">
                    <span>${o.os_version}</span>
                    <span class="badge healthy">${o.count} devices</span>
                  </div>
                `).join('')}
            </div>
          </div>
        </div>
      `;
    } catch (err) {
      viewContainer.innerHTML = `<div style="color: var(--status-failed);">Error: ${err.message}</div>`;
    }
  }

  // 8. GOOGLE MAPS HEALTH MODULE
  async function renderMaps() {
    try {
      const data = await api('/maps/health');
      const s = data.mapsStatus;
      viewContainer.innerHTML = `
        <div class="panel">
          <div class="panel-header">
            <div class="panel-title">Google Maps & Geolocation Infrastructure Health</div>
          </div>
          <div style="padding: 20px;">
            <div style="display: grid; grid-template-columns: repeat(auto-fit, minmax(260px, 1fr)); gap: 16px; margin-bottom: 20px;">
              <div style="background: var(--bg-hover); padding: 14px; border-radius: 8px;">
                <div style="font-size: 11px; color: var(--text-muted); text-transform: uppercase;">Tile Server Connectivity</div>
                <div style="font-size: 14px; font-weight: 700; color: var(--status-healthy); margin-top: 4px;">${s.tileServerStatus}</div>
              </div>
              <div style="background: var(--bg-hover); padding: 14px; border-radius: 8px;">
                <div style="font-size: 11px; color: var(--text-muted); text-transform: uppercase;">Places Search Engine</div>
                <div style="font-size: 14px; font-weight: 700; color: #fff; margin-top: 4px;">${s.placesSearchEngine}</div>
              </div>
              <div style="background: var(--bg-hover); padding: 14px; border-radius: 8px;">
                <div style="font-size: 11px; color: var(--text-muted); text-transform: uppercase;">Offline Cache Fallback</div>
                <div style="font-size: 14px; font-weight: 700; color: var(--accent-orange); margin-top: 4px;">${s.offlineFallback}</div>
              </div>
              <div style="background: var(--bg-hover); padding: 14px; border-radius: 8px;">
                <div style="font-size: 11px; color: var(--text-muted); text-transform: uppercase;">API Key Security</div>
                <div style="font-size: 14px; font-weight: 700; color: var(--status-healthy); margin-top: 4px;">${s.apiKeySecurity}</div>
              </div>
            </div>
            <div style="font-size: 12px; color: var(--text-muted);">
              Total reported maps incidents: <strong>${s.totalReportedIncidents}</strong>
            </div>
          </div>
        </div>
      `;
    } catch (err) {}
  }

  // 9. VOICE ASSISTANT HEALTH MODULE
  async function renderVoice() {
    try {
      const data = await api('/voice/health');
      const v = data.voiceHealth;
      viewContainer.innerHTML = `
        <div class="panel">
          <div class="panel-header">
            <div class="panel-title">AI Voice Assistant Health & Configuration</div>
          </div>
          <div style="padding: 20px;">
            <div style="display: grid; grid-template-columns: repeat(auto-fit, minmax(260px, 1fr)); gap: 16px; margin-bottom: 20px;">
              <div style="background: var(--bg-hover); padding: 14px; border-radius: 8px;">
                <div style="font-size: 11px; color: var(--text-muted); text-transform: uppercase;">NLU Pipeline Status</div>
                <div style="font-size: 14px; font-weight: 700; color: var(--status-healthy); margin-top: 4px;">${v.engineStatus}</div>
              </div>
              <div style="background: var(--bg-hover); padding: 14px; border-radius: 8px;">
                <div style="font-size: 11px; color: var(--text-muted); text-transform: uppercase;">Privacy Architecture</div>
                <div style="font-size: 12px; font-weight: 700; color: #fff; margin-top: 4px;">${v.privacyCompliance}</div>
              </div>
              <div style="background: var(--bg-hover); padding: 14px; border-radius: 8px;">
                <div style="font-size: 11px; color: var(--text-muted); text-transform: uppercase;">Supported Locales</div>
                <div style="font-size: 13px; font-weight: 700; color: var(--accent-orange); margin-top: 4px;">Tamil (தமிழ்) & English (India)</div>
              </div>
              <div style="background: var(--bg-hover); padding: 14px; border-radius: 8px;">
                <div style="font-size: 11px; color: var(--text-muted); text-transform: uppercase;">Mic Permission Issues</div>
                <div style="font-size: 14px; font-weight: 700; color: ${v.microphonePermissionDenials > 0 ? 'var(--status-warning)' : 'var(--status-healthy)'}; margin-top: 4px;">${v.microphonePermissionDenials} recorded</div>
              </div>
            </div>
          </div>
        </div>
      `;
    } catch (err) {}
  }

  // 10. APP VERSIONS & RELEASES MODULE
  async function renderVersions() {
    try {
      const data = await api('/versions');
      viewContainer.innerHTML = `
        <div class="panel">
          <div class="panel-header">
            <div class="panel-title">App Version Releases & Deployment Status</div>
            <button class="btn btn-primary btn-sm" onclick="window.openNewReleaseModal()">+ Publish New Release</button>
          </div>
          <div class="table-responsive">
            <table class="data-table">
              <thead>
                <tr>
                  <th>Version</th>
                  <th>Version Code</th>
                  <th>Release Date</th>
                  <th>Release Notes</th>
                  <th>Adoption Rate</th>
                  <th>Production Status</th>
                </tr>
              </thead>
              <tbody>
                ${data.releases.map(r => `
                  <tr>
                    <td><strong>${r.version_name}</strong></td>
                    <td>${r.version_code}</td>
                    <td>${r.release_date}</td>
                    <td style="max-width: 300px; font-size: 11.5px;">${r.release_notes}</td>
                    <td><span class="badge info">${r.adoptionRate} (${r.activeDevices} devices)</span></td>
                    <td>${r.is_current_production ? '<span class="badge healthy">Current Production</span>' : '<span class="badge not-connected">Archived</span>'}</td>
                  </tr>
                `).join('')}
              </tbody>
            </table>
          </div>
        </div>
      `;
    } catch (err) {}
  }

  window.openNewReleaseModal = function() {
    const html = `
      <div>
        <div class="form-group">
          <label class="form-label">Version Name</label>
          <input type="text" class="form-control" id="new-version-name" placeholder="v1.1.0" required>
        </div>
        <div class="form-group">
          <label class="form-label">Version Code</label>
          <input type="number" class="form-control" id="new-version-code" placeholder="101" required>
        </div>
        <div class="form-group">
          <label class="form-label">Release Notes</label>
          <textarea class="form-control" id="new-release-notes" rows="4" placeholder="Detail changes, bug fixes, and new features..." required></textarea>
        </div>
        <label style="display: flex; align-items: center; gap: 8px; font-size: 12px; cursor: pointer;">
          <input type="checkbox" id="new-is-prod" checked> Set as Current Production Version
        </label>
      </div>
    `;
    const footer = `
      <button class="btn btn-secondary" onclick="window.closeModal()">Cancel</button>
      <button class="btn btn-primary" onclick="window.submitNewRelease()">Publish Release</button>
    `;
    openModal('Publish New App Release', html, footer);
  };

  window.submitNewRelease = async function() {
    const versionName = document.getElementById('new-version-name').value.trim();
    const versionCode = document.getElementById('new-version-code').value.trim();
    const releaseNotes = document.getElementById('new-release-notes').value.trim();
    const isCurrentProduction = document.getElementById('new-is-prod').checked ? 1 : 0;

    if (!versionName || !versionCode || !releaseNotes) return showToast('All fields are required');

    try {
      await api('/versions', {
        method: 'POST',
        body: JSON.stringify({ versionName, versionCode, releaseNotes, isCurrentProduction })
      });
      showToast('App release published');
      window.closeModal();
      renderVersions();
    } catch (err) {}
  };

  // 11. ANNOUNCEMENTS MODULE
  async function renderNotifications() {
    try {
      const data = await api('/notifications');
      viewContainer.innerHTML = `
        <div class="panel">
          <div class="panel-header">
            <div class="panel-title">Broadcast App Announcements & Alerts</div>
            <button class="btn btn-primary btn-sm" onclick="window.openNewAnnouncementModal()">+ Create Announcement</button>
          </div>
          <div class="table-responsive">
            <table class="data-table">
              <thead>
                <tr>
                  <th>Title</th>
                  <th>Category</th>
                  <th>Message</th>
                  <th>Target Version</th>
                  <th>Created</th>
                  <th>Action</th>
                </tr>
              </thead>
              <tbody>
                ${data.announcements.length === 0 ? '<tr><td colspan="6" style="text-align: center; color: var(--text-muted);">No active broadcast announcements.</td></tr>' :
                  data.announcements.map(a => `
                    <tr>
                      <td><strong>${a.title}</strong></td>
                      <td><span class="badge ${a.category === 'maintenance' ? 'warning' : 'info'}">${a.category}</span></td>
                      <td style="max-width: 320px;">${a.message}</td>
                      <td>${a.target_version || 'All Versions'}</td>
                      <td>${new Date(a.created_at).toLocaleDateString()}</td>
                      <td>
                        <button class="btn btn-danger btn-sm" onclick="window.deleteAnnouncement('${a.id}')">Delete</button>
                      </td>
                    </tr>
                  `).join('')}
              </tbody>
            </table>
          </div>
        </div>
      `;
    } catch (err) {}
  }

  window.openNewAnnouncementModal = function() {
    const html = `
      <div>
        <div class="form-group">
          <label class="form-label">Announcement Title</label>
          <input type="text" class="form-control" id="ann-title" placeholder="e.g. Scheduled Cloud Maintenance" required>
        </div>
        <div class="form-group">
          <label class="form-label">Category</label>
          <select class="form-control" id="ann-category">
            <option value="general">General Notice</option>
            <option value="maintenance">Maintenance</option>
            <option value="new_version">New Version Available</option>
            <option value="bug_notice">Bug Fix Notice</option>
          </select>
        </div>
        <div class="form-group">
          <label class="form-label">Message Content</label>
          <textarea class="form-control" id="ann-message" rows="3" placeholder="Message text displayed to riders..." required></textarea>
        </div>
      </div>
    `;
    const footer = `
      <button class="btn btn-secondary" onclick="window.closeModal()">Cancel</button>
      <button class="btn btn-primary" onclick="window.submitAnnouncement()">Broadcast</button>
    `;
    openModal('Create Broadcast Announcement', html, footer);
  };

  window.submitAnnouncement = async function() {
    const title = document.getElementById('ann-title').value.trim();
    const category = document.getElementById('ann-category').value;
    const message = document.getElementById('ann-message').value.trim();

    if (!title || !message) return showToast('Title and message required');

    try {
      await api('/notifications', {
        method: 'POST',
        body: JSON.stringify({ title, category, message })
      });
      showToast('Announcement broadcasted');
      window.closeModal();
      renderNotifications();
    } catch (err) {}
  };

  window.deleteAnnouncement = async function(id) {
    if (!confirm('Delete this announcement?')) return;
    try {
      await api(`/notifications/${id}`, { method: 'DELETE' });
      showToast('Announcement removed');
      renderNotifications();
    } catch (err) {}
  };

  // 12. SYSTEM HEALTH MODULE
  async function renderSystem() {
    try {
      const data = await api('/system/health');
      viewContainer.innerHTML = `
        <div class="metrics-grid">
          <div class="metric-card accent">
            <div class="metric-header">Overall Status</div>
            <div class="metric-value" style="color: var(--status-healthy);">${data.status}</div>
            <div class="metric-subtitle">System operational</div>
          </div>
          <div class="metric-card">
            <div class="metric-header">Database Latency</div>
            <div class="metric-value">${data.database.latencyMs} ms</div>
            <div class="metric-subtitle">${data.database.engine}</div>
          </div>
          <div class="metric-card">
            <div class="metric-header">Server Uptime</div>
            <div class="metric-value">${Math.floor(data.uptimeSeconds / 60)} min</div>
            <div class="metric-subtitle">${data.uptimeSeconds} total seconds</div>
          </div>
          <div class="metric-card">
            <div class="metric-header">Memory Usage</div>
            <div class="metric-value">${data.memoryUsageMB} MB</div>
            <div class="metric-subtitle">Node.js RSS Memory</div>
          </div>
        </div>

        <div class="panel">
          <div class="panel-header">
            <div class="panel-title">Subsystem Health Matrix</div>
          </div>
          <div class="table-responsive">
            <table class="data-table">
              <thead>
                <tr>
                  <th>Service Name</th>
                  <th>Status</th>
                  <th>Latency</th>
                  <th>Operational Notes</th>
                </tr>
              </thead>
              <tbody>
                ${data.services.map(s => `
                  <tr>
                    <td><strong>${s.name}</strong></td>
                    <td><span class="badge ${s.status === 'HEALTHY' ? 'healthy' : 'not-connected'}">${s.status}</span></td>
                    <td>${s.latencyMs !== undefined ? `${s.latencyMs} ms` : '-'}</td>
                    <td style="color: var(--text-muted); font-size: 11.5px;">${s.note || 'Operating within normal SLA parameters'}</td>
                  </tr>
                `).join('')}
              </tbody>
            </table>
          </div>
        </div>
      `;
    } catch (err) {}
  }

  // 13. ADMIN USERS & ROLES MODULE
  async function renderAdmins() {
    try {
      const data = await api('/auth/admins');
      viewContainer.innerHTML = `
        <div class="panel">
          <div class="panel-header" style="flex-wrap: wrap; gap: 10px;">
            <div>
              <div class="panel-title">Administrator Accounts & Access Control</div>
              <div style="font-size: 11px; color: var(--text-muted);">Strict Single-Gmail Policy: Only <code>lovelysriram1712@gmail.com</code> is permitted to sign in via Google.</div>
            </div>
            <span class="badge healthy">Strict Gmail Lock Active</span>
          </div>
          <div class="table-responsive">
            <table class="data-table">
              <thead>
                <tr>
                  <th>Account</th>
                  <th>Full Name</th>
                  <th>Email</th>
                  <th>Assigned Role</th>
                  <th>Status</th>
                  <th>Last Login</th>
                  <th>Policy</th>
                </tr>
              </thead>
              <tbody>
                ${data.admins.map(a => `
                  <tr>
                    <td><code>${escapeHtml(a.username)}</code></td>
                    <td><strong>${escapeHtml(a.full_name)}</strong></td>
                    <td>${escapeHtml(a.email)}</td>
                    <td><span class="badge info">${escapeHtml(a.role)}</span></td>
                    <td><span class="badge ${a.is_active ? 'active' : 'inactive'}">${a.is_active ? 'Active' : 'Blocked by Policy'}</span></td>
                    <td>${a.last_login_at ? new Date(a.last_login_at).toLocaleString() : 'Never'}</td>
                    <td>
                      ${a.id === currentUser.id
                        ? '<span style="font-size: 11px; color: var(--status-healthy); font-weight: 700;">Authorized Primary Admin</span>'
                        : '<span style="font-size: 11px; color: var(--text-muted);">Legacy / Locked</span>'}
                    </td>
                  </tr>
                `).join('')}
              </tbody>
            </table>
          </div>
        </div>
      `;
    } catch (err) {
      viewContainer.innerHTML = `<div style="color: var(--status-failed);">Access restricted. Only the authorized Super Admin can view administrative accounts.</div>`;
    }
  }

  // 14. AUDIT LOGS MODULE
  async function renderAudit() {
    try {
      const data = await api('/system/audit-logs?limit=50');
      viewContainer.innerHTML = `
        <div class="panel">
          <div class="panel-header">
            <div class="panel-title">System & Security Audit Logs (${data.pagination.total})</div>
            <div style="font-size: 11px; color: var(--text-muted);">Immutable Cryptographic Audit Trail</div>
          </div>
          <div class="table-responsive">
            <table class="data-table">
              <thead>
                <tr>
                  <th>Timestamp</th>
                  <th>Admin User</th>
                  <th>Action</th>
                  <th>Entity</th>
                  <th>Details</th>
                  <th>IP Address</th>
                </tr>
              </thead>
              <tbody>
                ${data.logs.map(l => `
                  <tr>
                    <td>${new Date(l.timestamp).toLocaleString()}</td>
                    <td><code>${l.admin_username}</code></td>
                    <td><strong>${l.action}</strong></td>
                    <td><span class="badge info">${l.entity_type}</span></td>
                    <td style="font-size: 11.5px;">${l.details || '-'}</td>
                    <td><code>${l.ip_address}</code></td>
                  </tr>
                `).join('')}
              </tbody>
            </table>
          </div>
        </div>
      `;
    } catch (err) {}
  }

  // 15. REPORTS & EXPORTS MODULE
  async function renderExports() {
    viewContainer.innerHTML = `
      <div class="panel">
        <div class="panel-header">
          <div class="panel-title">Structured Data Reports & Compliance Exports</div>
        </div>
        <div style="padding: 24px; display: grid; grid-template-columns: repeat(auto-fit, minmax(280px, 1fr)); gap: 16px;">
          <div style="background: var(--bg-hover); padding: 18px; border-radius: var(--radius-md);">
            <h4 style="margin-bottom: 6px;">👥 Registered Riders Dataset</h4>
            <p style="font-size: 11.5px; color: var(--text-muted); margin-bottom: 14px;">Exports all voluntary rider accounts, bike models, and registration dates.</p>
            <div style="display: flex; gap: 8px;">
              <button type="button" onclick="window.downloadExport('users', 'csv')" class="btn btn-primary btn-sm">Download CSV</button>
              <button type="button" onclick="window.downloadExport('users', 'json')" class="btn btn-secondary btn-sm">Download JSON</button>
            </div>
          </div>

          <div style="background: var(--bg-hover); padding: 18px; border-radius: var(--radius-md);">
            <h4 style="margin-bottom: 6px;">🔬 Diagnostic Reports Dataset</h4>
            <p style="font-size: 11.5px; color: var(--text-muted); margin-bottom: 14px;">Exports sanitized hardware & protocol audit results submitted by riders.</p>
            <div style="display: flex; gap: 8px;">
              <button type="button" onclick="window.downloadExport('diagnostics', 'csv')" class="btn btn-primary btn-sm">Download CSV</button>
              <button type="button" onclick="window.downloadExport('diagnostics', 'json')" class="btn btn-secondary btn-sm">Download JSON</button>
            </div>
          </div>

          <div style="background: var(--bg-hover); padding: 18px; border-radius: var(--radius-md);">
            <h4 style="margin-bottom: 6px;">🐞 Bugs & Exceptions Dataset</h4>
            <p style="font-size: 11.5px; color: var(--text-muted); margin-bottom: 14px;">Exports sanitized stack traces, crash severities, and resolution notes.</p>
            <div style="display: flex; gap: 8px;">
              <button type="button" onclick="window.downloadExport('bugs', 'csv')" class="btn btn-primary btn-sm">Download CSV</button>
              <button type="button" onclick="window.downloadExport('bugs', 'json')" class="btn btn-secondary btn-sm">Download JSON</button>
            </div>
          </div>

          <div style="background: var(--bg-hover); padding: 18px; border-radius: var(--radius-md);">
            <h4 style="margin-bottom: 6px;">🎫 Support Tickets Dataset</h4>
            <p style="font-size: 11.5px; color: var(--text-muted); margin-bottom: 14px;">Exports customer support tickets, status history, and resolution metrics.</p>
            <div style="display: flex; gap: 8px;">
              <button type="button" onclick="window.downloadExport('tickets', 'csv')" class="btn btn-primary btn-sm">Download CSV</button>
              <button type="button" onclick="window.downloadExport('tickets', 'json')" class="btn btn-secondary btn-sm">Download JSON</button>
            </div>
          </div>

          <div style="background: var(--bg-hover); padding: 18px; border-radius: var(--radius-md);">
            <h4 style="margin-bottom: 6px;">🏍️ Compatibility Rates Dataset</h4>
            <p style="font-size: 11.5px; color: var(--text-muted); margin-bottom: 14px;">Exports BLE connection success/failure rates by motorcycle model.</p>
            <div style="display: flex; gap: 8px;">
              <button type="button" onclick="window.downloadExport('compatibility', 'csv')" class="btn btn-primary btn-sm">Download CSV</button>
              <button type="button" onclick="window.downloadExport('compatibility', 'json')" class="btn btn-secondary btn-sm">Download JSON</button>
            </div>
          </div>

          <div style="background: var(--bg-hover); padding: 18px; border-radius: var(--radius-md);">
            <h4 style="margin-bottom: 6px;">📜 Audit Logs Dataset</h4>
            <p style="font-size: 11.5px; color: var(--text-muted); margin-bottom: 14px;">Exports administrative activity, login attempts, and status change logs.</p>
            <div style="display: flex; gap: 8px;">
              <button type="button" onclick="window.downloadExport('audit-logs', 'csv')" class="btn btn-primary btn-sm">Download CSV</button>
              <button type="button" onclick="window.downloadExport('audit-logs', 'json')" class="btn btn-secondary btn-sm">Download JSON</button>
            </div>
          </div>
        </div>
      </div>
    `;
  }

  // 16. SETTINGS & INTEGRATIONS MODULE
  async function renderSettings() {
    viewContainer.innerHTML = `
      <div class="panel">
        <div class="panel-header">
          <div class="panel-title">External Integration Connectors & Configuration</div>
        </div>
        <div style="padding: 24px;">
          <div style="display: flex; flex-direction: column; gap: 18px;">
            <div style="background: var(--bg-hover); padding: 16px; border-radius: 8px; border-left: 4px solid #4285F4;">
              <div style="display: flex; justify-content: space-between; align-items: center; margin-bottom: 6px;">
                <h4 style="font-size: 14px; font-weight: 800;">Google Play Console API</h4>
                <span class="badge not-connected">Pending Store Release</span>
              </div>
              <p style="font-size: 12px; color: var(--text-muted); margin-bottom: 8px;">
                Enables automated retrieval of Play Store downloads, conversion rates, and automated release rollouts.
              </p>
              <div style="font-size: 11.5px; color: var(--text-secondary);">
                <strong>Setup Steps:</strong> Create a Google Cloud Service Account in Google Play Console &gt; API Access, grant "View app information" permission, and upload the service account JSON key to server environment variable <code>GOOGLE_PLAY_KEY_JSON</code>.
              </div>
            </div>

            <div style="background: var(--bg-hover); padding: 16px; border-radius: 8px; border-left: 4px solid #FFCA28;">
              <div style="display: flex; justify-content: space-between; align-items: center; margin-bottom: 6px;">
                <h4 style="font-size: 14px; font-weight: 800;">Firebase Cloud Messaging (FCM)</h4>
                <span class="badge not-connected">Not Connected</span>
              </div>
              <p style="font-size: 12px; color: var(--text-muted); margin-bottom: 8px;">
                Enables instant push delivery of maintenance announcements, version notifications, and critical safety alerts.
              </p>
              <div style="font-size: 11.5px; color: var(--text-secondary);">
                <strong>Setup Steps:</strong> Download <code>serviceAccountKey.json</code> from Firebase Console &gt; Project Settings &gt; Service Accounts, and configure the path in server environment variable <code>FIREBASE_CREDENTIALS_PATH</code>.
              </div>
            </div>

            <div style="background: var(--bg-hover); padding: 16px; border-radius: 8px; border-left: 4px solid #00E676;">
              <div style="display: flex; justify-content: space-between; align-items: center; margin-bottom: 6px;">
                <h4 style="font-size: 14px; font-weight: 800;">Indian DPDP Act & Data Protection Compliance</h4>
                <span class="badge healthy">Active & Enforced</span>
              </div>
              <p style="font-size: 12px; color: var(--text-muted); margin-bottom: 8px;">
                Strict consent validation enforced on all diagnostic and telemetry ingestion endpoints. Automated redaction of sensitive stack traces (MAC addresses, phone numbers, auth tokens).
              </p>
              <div style="font-size: 11.5px; color: var(--text-secondary);">
                Deletion request and permanent record purging workflows are active in the User Management module.
              </div>
            </div>
          </div>
        </div>
      </div>
    `;
  }

  // Global helper to switch view from inner cards
  window.navigateModule = function(viewName) {
    document.querySelectorAll('.sidebar-nav .nav-item').forEach(i => {
      if (i.getAttribute('data-view') === viewName) {
        i.classList.add('active');
      } else {
        i.classList.remove('active');
      }
    });
    loadView(viewName);
  };

  // Start app
  initAuth();

})();
