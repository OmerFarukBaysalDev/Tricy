(() => {
  'use strict';

  const state = {
    accessToken: null,
    admin: null,
    currentPage: 'dashboard',
    usersFilter: { q: '', status: '', totem: '', page: 1 },
    tasksFilter: { q: '', source: '', category: '' },
    proposalsFilter: { status: '' },
    auditsFilter: { q: '', action: '', page: 1 },
    usersCache: [],
    adminsCache: []
  };

  // Safe HTML escaping
  function esc(val) {
    return String(val ?? '')
      .replace(/&/g, '&amp;')
      .replace(/</g, '&lt;')
      .replace(/>/g, '&gt;')
      .replace(/"/g, '&quot;')
      .replace(/'/g, '&#39;');
  }

  function fmtDate(iso) {
    if (!iso) return '—';
    const d = new Date(iso);
    return Number.isNaN(d.getTime()) ? '—' : d.toLocaleString('tr-TR', { dateStyle: 'short', timeStyle: 'short' });
  }

  function fmtRel(iso) {
    if (!iso) return 'Henüz yok';
    const diffMin = Math.floor((Date.now() - new Date(iso).getTime()) / 60000);
    if (diffMin < 1) return 'Az önce';
    if (diffMin < 60) return `${diffMin} dk önce`;
    const diffH = Math.floor(diffMin / 60);
    if (diffH < 24) return `${diffH} sa önce`;
    return `${Math.floor(diffH / 24)} gün önce`;
  }

  function canWrite() {
    return state.admin && (state.admin.role === 'SuperAdmin' || state.admin.role === 'Moderator');
  }

  function isSuperAdmin() {
    return state.admin && state.admin.role === 'SuperAdmin';
  }

  // Toast
  let toastTimer = null;
  function showToast(msg, isError = false) {
    const el = document.getElementById('toast');
    el.textContent = msg;
    el.className = `toast show${isError ? ' error' : ''}`;
    clearTimeout(toastTimer);
    toastTimer = setTimeout(() => el.classList.remove('show'), 3600);
  }

  // Modal & Drawer helpers
  function openModal(title, htmlContent) {
    document.getElementById('modalTitle').textContent = title;
    document.getElementById('modalBody').innerHTML = htmlContent;
    document.getElementById('modalBackdrop').classList.remove('hidden');
  }

  function closeModal() {
    document.getElementById('modalBackdrop').classList.add('hidden');
    document.getElementById('modalBody').innerHTML = '';
  }

  function openDrawer(title, subtitle, htmlContent) {
    document.getElementById('drawerTitle').textContent = title;
    document.getElementById('drawerSub').textContent = subtitle || '';
    document.getElementById('drawerBody').innerHTML = htmlContent;
    document.getElementById('drawerBackdrop').classList.remove('hidden');
  }

  function closeDrawer() {
    document.getElementById('drawerBackdrop').classList.add('hidden');
    document.getElementById('drawerBody').innerHTML = '';
  }

  function openConfirm(title, message, confirmLabel, danger, onConfirm) {
    openModal(title, `
      <p style="color:var(--muted);line-height:1.6">${esc(message)}</p>
      <div class="modal-actions">
        <button type="button" class="btn btn-ghost" data-close-modal>Vazgeç</button>
        <button type="button" id="confirmExecBtn" class="btn ${danger ? 'btn-danger' : 'btn-primary'}">${esc(confirmLabel)}</button>
      </div>
    `);
    document.getElementById('confirmExecBtn').addEventListener('click', async () => {
      const btn = document.getElementById('confirmExecBtn');
      btn.disabled = true;
      try {
        await onConfirm();
        closeModal();
      } catch (e) {
        showToast(e.message || 'İşlem başarısız.', true);
        btn.disabled = false;
      }
    });
  }

  // API client with automatic HttpOnly refresh cookie retry
  async function tryRefreshSession() {
    const res = await fetch('/api/admin/refresh', {
      method: 'POST',
      credentials: 'same-origin'
    });
    if (!res.ok) return false;
    const data = await res.json();
    state.accessToken = data.token;
    state.admin = data.admin;
    updateAdminBadge();
    return true;
  }

  async function api(path, opts = {}, retry = true) {
    const headers = {
      ...(opts.body ? { 'Content-Type': 'application/json' } : {}),
      ...(state.accessToken ? { Authorization: `Bearer ${state.accessToken}` } : {}),
      ...(opts.headers || {})
    };
    const res = await fetch(path, { ...opts, headers, credentials: 'same-origin' });

    if (res.status === 401 && retry) {
      const refreshed = await tryRefreshSession();
      if (refreshed) return api(path, opts, false);
      clearSession();
      throw new Error('Oturum süresi doldu. Lütfen tekrar giriş yapın.');
    }

    if (!res.ok) {
      let msg = `Sunucu hatası (${res.status})`;
      try {
        const j = await res.json();
        if (j && j.message) msg = j.message;
      } catch {}
      throw new Error(msg);
    }

    if (res.status === 204) return null;
    return res.json();
  }

  function updateAdminBadge() {
    if (!state.admin) return;
    document.getElementById('adminName').textContent = state.admin.displayName || state.admin.username;
    document.getElementById('adminRole').textContent = state.admin.role;
    document.getElementById('adminAvatar').textContent = (state.admin.displayName || state.admin.username || 'A')[0].toUpperCase();
    document.getElementById('navAdmins').classList.toggle('hidden', !isSuperAdmin());
  }

  function showPanel() {
    document.getElementById('loginView').classList.add('hidden');
    document.getElementById('panelView').classList.remove('hidden');
    updateAdminBadge();
    navigate(state.currentPage);
  }

  function clearSession() {
    state.accessToken = null;
    state.admin = null;
    closeModal();
    closeDrawer();
    document.getElementById('panelView').classList.add('hidden');
    document.getElementById('loginView').classList.remove('hidden');
  }

  async function logout() {
    try {
      await fetch('/api/admin/logout', { method: 'POST', credentials: 'same-origin' });
    } catch {}
    clearSession();
    showToast('Oturum kapatıldı.');
  }

  function navigate(page) {
    state.currentPage = page;
    document.querySelectorAll('#sidebarNav .nav-item').forEach(btn => {
      btn.classList.toggle('active', btn.dataset.page === page);
    });
    document.getElementById('sidebar').classList.remove('open');
    renderCurrentPage();
  }

  async function renderCurrentPage() {
    const content = document.getElementById('content');
    content.innerHTML = '<div class="muted-sm" style="padding:24px 0">Veriler yükleniyor...</div>';
    try {
      switch (state.currentPage) {
        case 'dashboard': await renderDashboard(); break;
        case 'users': await renderUsers(); break;
        case 'tasks': await renderTasks(); break;
        case 'proposals': await renderProposals(); break;
        case 'notifications': await renderNotifications(); break;
        case 'ai': await renderAiSettings(); break;
        case 'admins': await renderAdmins(); break;
        case 'audits': await renderAudits(); break;
        case 'system': await renderSystem(); break;
        default: await renderDashboard();
      }
    } catch (e) {
      content.innerHTML = `<div class="card text-danger">Hata: ${esc(e.message)}</div>`;
    }
  }

  // ==================== 1. DASHBOARD ====================
  async function renderDashboard() {
    const d = await api('/api/admin/dashboard');
    const maxXp = Math.max(25, ...d.activity14Days.map(x => x.xp));
    const maxCat = Math.max(1, ...d.categoryBreakdown.map(x => x.count));

    document.getElementById('content').innerHTML = `
      <div class="page-head">
        <div>
          <h2>Genel Bakış</h2>
          <p class="page-sub">Anlık SQL Server metrikleri · AI Motoru: ${esc(d.aiProvider)} / ${esc(d.aiModel)}</p>
        </div>
        <div class="actions-row">
          <button type="button" class="btn btn-ghost" data-action="refresh-page">Yenile</button>
        </div>
      </div>

      <div class="kpi-grid">
        <div class="kpi-card">
          <div class="card-title">Toplam Kullanıcı</div>
          <div class="kpi-val accent">${d.totalUsers}</div>
          <div class="kpi-foot">${d.activeUsers7d} son 7 gün aktif · ${d.suspendedUsers} askıda</div>
        </div>
        <div class="kpi-card">
          <div class="card-title">Aktif Görevler</div>
          <div class="kpi-val">${d.totalActiveTasks}</div>
          <div class="kpi-foot">${d.aiGeneratedTasks} AI üretimi · ${d.onboardedUsers} profil tamam</div>
        </div>
        <div class="kpi-card">
          <div class="card-title">Görev Tamamlama</div>
          <div class="kpi-val">${d.totalCompletions}</div>
          <div class="kpi-foot">Bugün ${d.todayCompletions} · Toplam ${d.totalXpDistributed.toLocaleString('tr-TR')} XP</div>
        </div>
        <div class="kpi-card">
          <div class="card-title">AI Program Dönüşümü</div>
          <div class="kpi-val accent">%${d.proposalApprovalRate}</div>
          <div class="kpi-foot">${d.approvedProposals} onay · ${d.pendingProposals} bekleyen · ${d.rejectedProposals} red</div>
        </div>
      </div>

      <div class="grid-asymmetric">
        <div class="card">
          <div class="card-head">
            <span class="card-title">Son 14 Gün Kazanılan XP & Aktivite</span>
            <span class="muted-sm tabular">Bugün: ${d.todayCompletions} görev</span>
          </div>
          <div class="chart-bars">
            ${d.activity14Days.map((x, idx) => `
              <div class="bar-item${idx === d.activity14Days.length - 1 ? ' today' : ''}" title="${esc(x.date)}: ${x.xp} XP, ${x.completions} görev, ${x.uniqueUsers} kullanıcı">
                <span class="bar-val">${x.xp > 0 ? x.xp : ''}</span>
                <div class="bar-fill" style="height:${Math.max(6, Math.round((x.xp / maxXp) * 130))}px"></div>
                <span class="bar-lbl">${esc(x.label)}</span>
              </div>
            `).join('')}
          </div>
        </div>

        <div class="card">
          <div class="card-head">
            <span class="card-title">Kategori Dağılımı</span>
            <span class="muted-sm">Aktif görevler</span>
          </div>
          ${d.categoryBreakdown.length ? d.categoryBreakdown.map(c => `
            <div class="progress-row">
              <div class="progress-top">
                <span>${esc(c.category)}</span>
                <strong class="tabular text-emerald">${c.count}</strong>
              </div>
              <div class="progress-track">
                <div class="progress-bar" style="width:${Math.round((c.count / maxCat) * 100)}%"></div>
              </div>
            </div>
          `).join('') : '<p class="muted-sm">Henüz görev verisi bulunmuyor.</p>'}
        </div>
      </div>

      <div class="grid-2">
        <div class="card">
          <div class="card-head">
            <span class="card-title">En Yüksek Performanslı Kullanıcılar</span>
          </div>
          <div class="table-wrap">
            <table>
              <thead><tr><th>Kullanıcı</th><th>Totem / Seviye</th><th>XP</th><th>Seri</th></tr></thead>
              <tbody>
                ${d.topUsers.length ? d.topUsers.map(u => `
                  <tr>
                    <td>
                      <strong>${esc(u.name)}</strong>
                      <div class="muted-sm">${esc(u.email)}</div>
                    </td>
                    <td><span class="badge b-emerald">${esc(u.stageName)} ${esc(u.animalType)} · Sv ${u.level}</span></td>
                    <td class="tabular text-emerald"><strong>${u.totalXp.toLocaleString('tr-TR')}</strong></td>
                    <td class="tabular">${u.streak} gün</td>
                  </tr>
                `).join('') : '<tr><td colspan="4" class="empty-cell">Henüz kullanıcı kaydı yok.</td></tr>'}
              </tbody>
            </table>
          </div>
        </div>

        <div class="card">
          <div class="card-head">
            <span class="card-title">Son Yönetim İşlemleri</span>
            <button type="button" class="btn btn-ghost btn-sm" data-nav="audits">Tümü</button>
          </div>
          <div class="table-wrap">
            <table>
              <thead><tr><th>Aktör</th><th>İşlem</th><th>Zaman</th></tr></thead>
              <tbody>
                ${d.recentAudits.length ? d.recentAudits.map(a => `
                  <tr>
                    <td><strong>${esc(a.actorUsername)}</strong><div class="muted-sm">${esc(a.actorRole)}</div></td>
                    <td><span class="badge b-neutral">${esc(a.action)}</span><div class="muted-sm" style="margin-top:3px">${esc(a.summary)}</div></td>
                    <td class="muted-sm tabular">${esc(fmtRel(a.createdAtUtc))}</td>
                  </tr>
                `).join('') : '<tr><td colspan="3" class="empty-cell">Henüz denetim kaydı yok.</td></tr>'}
              </tbody>
            </table>
          </div>
        </div>
      </div>
    `;
  }

  // ==================== 2. USERS ====================
  async function renderUsers() {
    const f = state.usersFilter;
    const qs = new URLSearchParams();
    if (f.q) qs.set('q', f.q);
    if (f.status) qs.set('status', f.status);
    if (f.totem) qs.set('totem', f.totem);
    qs.set('page', String(f.page));
    qs.set('pageSize', '20');

    const data = await api(`/api/admin/users?${qs.toString()}`);
    state.usersCache = data.items;

    document.getElementById('content').innerHTML = `
      <div class="page-head">
        <div>
          <h2>Kullanıcı Yönetimi</h2>
          <p class="page-sub">Toplam ${data.totalCount} kayıt · profil, güvenlik, XP ve oturum kontrolü</p>
        </div>
        <div class="actions-row">
          <button type="button" class="btn btn-ghost" data-action="export-users">CSV Dışa Aktar</button>
        </div>
      </div>

      <div class="card">
        <div class="toolbar">
          <input id="uSearch" class="grow" value="${esc(f.q)}" placeholder="Ad veya e-posta ara..." />
          <select id="uStatus">
            <option value="" ${f.status === '' ? 'selected' : ''}>Tüm Durumlar</option>
            <option value="active" ${f.status === 'active' ? 'selected' : ''}>Aktif</option>
            <option value="suspended" ${f.status === 'suspended' ? 'selected' : ''}>Askıda</option>
            <option value="pending_onboarding" ${f.status === 'pending_onboarding' ? 'selected' : ''}>Kurulum Bekleyen</option>
          </select>
          <select id="uTotem">
            <option value="" ${f.totem === '' ? 'selected' : ''}>Tüm Totemler</option>
            <option value="gorilla" ${f.totem === 'gorilla' ? 'selected' : ''}>Goril</option>
            <option value="flamingo" ${f.totem === 'flamingo' ? 'selected' : ''}>Flamingo</option>
            <option value="summit" ${f.totem === 'summit' ? 'selected' : ''}>Zirve</option>
          </select>
          <button type="button" class="btn btn-primary" data-action="filter-users">Filtrele</button>
        </div>

        <div class="table-wrap">
          <table>
            <thead>
              <tr>
                <th>Kullanıcı</th>
                <th>Durum</th>
                <th>Totem & Seviye</th>
                <th>XP / Seri</th>
                <th>Son Aktivite</th>
                <th>İşlem</th>
              </tr>
            </thead>
            <tbody>
              ${data.items.length ? data.items.map(u => `
                <tr>
                  <td>
                    <strong>${esc(u.name)}</strong>
                    <div class="muted-sm">${esc(u.email)}</div>
                  </td>
                  <td>
                    ${u.isSuspended
                      ? '<span class="badge b-danger">Askıda</span>'
                      : u.onboardingCompleted
                        ? '<span class="badge b-emerald">Aktif</span>'
                        : '<span class="badge b-amber">Kurulum Bekliyor</span>'}
                  </td>
                  <td>
                    <span class="badge b-neutral">${esc(u.stageName)} ${esc(u.animalType)}</span>
                    <div class="muted-sm tabular">Sv ${u.level}/15 · ${u.activeTaskCount} görev</div>
                  </td>
                  <td class="tabular">
                    <strong class="text-emerald">${u.totalXp.toLocaleString('tr-TR')} XP</strong>
                    <div class="muted-sm">${u.currentStreak} gün seri (Maks ${u.longestStreak})</div>
                  </td>
                  <td class="muted-sm">${esc(fmtRel(u.lastActiveAt))}</td>
                  <td>
                    <div class="actions-row">
                      <button type="button" class="btn btn-ghost btn-sm" data-action="inspect-user" data-id="${esc(u.id)}">İncele</button>
                      ${canWrite() ? `<button type="button" class="btn btn-ghost btn-sm" data-action="edit-user" data-id="${esc(u.id)}">Düzenle</button>` : ''}
                    </div>
                  </td>
                </tr>
              `).join('') : '<tr><td colspan="6" class="empty-cell">Kriterlere uygun kullanıcı bulunamadı.</td></tr>'}
            </tbody>
          </table>
        </div>

        <div class="pager">
          <span>Sayfa ${data.page} / ${Math.max(1, data.totalPages)} (${data.totalCount} kayıt)</span>
          <div class="actions-row">
            <button type="button" class="btn btn-ghost btn-sm" data-action="users-page" data-page="${data.page - 1}" ${data.page <= 1 ? 'disabled' : ''}>Önceki</button>
            <button type="button" class="btn btn-ghost btn-sm" data-action="users-page" data-page="${data.page + 1}" ${data.page >= data.totalPages ? 'disabled' : ''}>Sonraki</button>
          </div>
        </div>
      </div>
    `;

    document.getElementById('uSearch').addEventListener('keydown', e => {
      if (e.key === 'Enter') applyUserFilters();
    });
  }

  function applyUserFilters() {
    state.usersFilter.q = document.getElementById('uSearch').value.trim();
    state.usersFilter.status = document.getElementById('uStatus').value;
    state.usersFilter.totem = document.getElementById('uTotem').value;
    state.usersFilter.page = 1;
    renderUsers();
  }

  async function inspectUser(id) {
    openDrawer('Kullanıcı Yükleniyor...', '', '<p class="muted-sm">Detaylar getiriliyor...</p>');
    try {
      const d = await api(`/api/admin/users/${id}`);
      const u = d.user;
      const e = d.evolution;

      const html = `
        <div class="detail-grid">
          <div class="mini-box"><div class="lbl">Seviye</div><div class="val text-emerald">Sv ${e.level}/${e.maxLevel}</div></div>
          <div class="mini-box"><div class="lbl">Toplam XP</div><div class="val">${u.totalXp.toLocaleString('tr-TR')}</div></div>
          <div class="mini-box"><div class="lbl">Güncel / En Uzun Seri</div><div class="val">${e.streakCycle} / ${e.longestStreak}</div></div>
          <div class="mini-box"><div class="lbl">Biyometri</div><div class="val">${u.heightCm}cm · ${u.weightKg}kg</div></div>
          <div class="mini-box"><div class="lbl">VKİ</div><div class="val">${e.bmi} (${esc(e.bmiCategory)})</div></div>
          <div class="mini-box"><div class="lbl">Aktif Oturum</div><div class="val">${d.activeSessions} cihaz</div></div>
        </div>

        <div class="detail-section card" style="padding:14px">
          <div class="card-title" style="margin-bottom:8px">Profil & Rutin</div>
          <p><strong>Ana Hedef:</strong> ${esc(u.primaryGoal)}</p>
          <p class="muted-sm" style="margin-top:4px">Uyanma ${esc(u.wakeUpTime)} · Uyku ${esc(u.sleepTime)} · Günlük ${u.dailyAvailableMinutes} dk · Aktivite: ${esc(u.activityLevel)}</p>
          ${u.healthNotes ? `<p class="muted-sm" style="margin-top:4px">Not: ${esc(u.healthNotes)}</p>` : ''}
          ${u.isSuspended ? `<p class="text-danger" style="margin-top:8px"><strong>Askıda:</strong> ${esc(u.suspendedReason || 'Yönetici kararı')}</p>` : ''}
        </div>

        ${canWrite() ? `
        <div class="detail-section">
          <div class="card-title" style="margin-bottom:10px">Güvenlik & Moderasyon İşlemleri</div>
          <div class="actions-row">
            <button type="button" class="btn btn-ghost btn-sm" data-action="edit-user" data-id="${esc(u.id)}">Profili Düzenle</button>
            <button type="button" class="btn btn-warn btn-sm" data-action="toggle-suspend" data-id="${esc(u.id)}" data-suspended="${u.isSuspended ? '1' : '0'}">${u.isSuspended ? 'Askıyı Kaldır' : 'Hesabı Askıya Al'}</button>
            <button type="button" class="btn btn-ghost btn-sm" data-action="revoke-user-sessions" data-id="${esc(u.id)}">Oturumları Kapat</button>
            ${isSuperAdmin() ? `<button type="button" class="btn btn-ghost btn-sm" data-action="reset-user-pass" data-id="${esc(u.id)}">Şifre Sıfırla</button>` : ''}
            ${isSuperAdmin() ? `<button type="button" class="btn btn-danger btn-sm" data-action="delete-user" data-id="${esc(u.id)}" data-name="${esc(u.name)}">Hesabı Sil</button>` : ''}
          </div>
        </div>` : ''}

        <div class="detail-section">
          <div class="card-title" style="margin-bottom:8px">Aktif Görevler (${d.tasks.length})</div>
          ${d.tasks.length ? d.tasks.map(t => `
            <div style="display:flex;justify-content:space-between;padding:8px 0;border-bottom:1px solid var(--border)">
              <div>
                <strong>${esc(t.title)}</strong>
                <div class="muted-sm">${esc(t.scheduledTime)} · ${esc(t.category)} · ${esc(t.source)}</div>
              </div>
              <span class="badge b-emerald">+${t.xpReward} XP</span>
            </div>
          `).join('') : '<p class="muted-sm">Aktif görev yok.</p>'}
        </div>

        <div class="detail-section">
          <div class="card-title" style="margin-bottom:8px">Son Tamamlamalar (${d.recentCompletions.length})</div>
          ${d.recentCompletions.length ? d.recentCompletions.slice(0, 10).map(c => `
            <div style="display:flex;justify-content:space-between;padding:6px 0;border-bottom:1px solid var(--border);font-size:12.5px">
              <span>${esc(c.taskTitle)}</span>
              <span class="muted-sm tabular">${esc(c.completedDate)} · +${c.xpEarned} XP</span>
            </div>
          `).join('') : '<p class="muted-sm">Henüz tamamlanan görev yok.</p>'}
        </div>
      `;

      openDrawer(u.name, `${u.email} · Kayıt: ${fmtDate(u.createdAt)}`, html);
    } catch (e) {
      closeDrawer();
      showToast(e.message, true);
    }
  }

  function openEditUserModal(id) {
    const u = state.usersCache.find(x => x.id === id);
    if (!u) return;
    openModal('Kullanıcıyı Düzenle', `
      <form id="editUserForm">
        <div class="field"><label>Ad Soyad</label><input id="euName" value="${esc(u.name)}" required /></div>
        <div class="form-row">
          <div class="field">
            <label>Cinsiyet</label>
            <select id="euGender">
              <option value="e" ${u.gender === 'e' ? 'selected' : ''}>Erkek</option>
              <option value="k" ${u.gender === 'k' ? 'selected' : ''}>Kadın</option>
            </select>
          </div>
          <div class="field">
            <label>Evrim Totemi</label>
            <select id="euTotem">
              <option value="gorilla" ${u.totem === 'gorilla' ? 'selected' : ''}>Goril</option>
              <option value="flamingo" ${u.totem === 'flamingo' ? 'selected' : ''}>Flamingo</option>
              <option value="summit" ${u.totem === 'summit' ? 'selected' : ''}>Zirve</option>
            </select>
          </div>
        </div>
        <div class="form-row">
          <div class="field"><label>Toplam XP</label><input id="euXp" type="number" min="0" value="${u.totalXp}" /></div>
          <div class="field"><label>Güncel Seri (Gün)</label><input id="euStreak" type="number" min="0" value="${u.currentStreak}" /></div>
        </div>
        <div class="field"><label>Ana Hedef</label><input id="euGoal" value="${esc(u.primaryGoal)}" /></div>
        <div class="modal-actions">
          <button type="button" class="btn btn-ghost" data-close-modal>İptal</button>
          <button type="submit" class="btn btn-primary">Değişiklikleri Kaydet</button>
        </div>
      </form>
    `);

    document.getElementById('editUserForm').addEventListener('submit', async ev => {
      ev.preventDefault();
      try {
        await api(`/api/admin/users/${id}`, {
          method: 'PUT',
          body: JSON.stringify({
            name: document.getElementById('euName').value.trim(),
            gender: document.getElementById('euGender').value,
            totem: document.getElementById('euTotem').value,
            totalXp: parseInt(document.getElementById('euXp').value, 10) || 0,
            currentStreak: parseInt(document.getElementById('euStreak').value, 10) || 0,
            primaryGoal: document.getElementById('euGoal').value.trim()
          })
        });
        closeModal();
        closeDrawer();
        showToast('Kullanıcı güncellendi.');
        renderUsers();
      } catch (err) {
        showToast(err.message, true);
      }
    });
  }

  function openSuspendModal(id, currentlySuspended) {
    if (currentlySuspended) {
      openConfirm('Askıyı Kaldır', 'Kullanıcı hesabı tekrar aktifleştirilecek. Devam edilsin mi?', 'Aktifleştir', false, async () => {
        const res = await api(`/api/admin/users/${id}/suspend`, {
          method: 'POST',
          body: JSON.stringify({ isSuspended: false, reason: null })
        });
        showToast(res.message);
        closeDrawer();
        renderUsers();
      });
      return;
    }

    openModal('Kullanıcıyı Askıya Al', `
      <form id="suspendForm">
        <p class="muted-sm" style="margin-bottom:14px">Hesap askıya alındığında kullanıcının tüm aktif oturumları anında kapatılır.</p>
        <div class="field">
          <label>Askıya Alma Nedeni</label>
          <input id="susReason" placeholder="Ör. Politika ihlali / güvenlik incelemesi" required />
        </div>
        <div class="modal-actions">
          <button type="button" class="btn btn-ghost" data-close-modal>Vazgeç</button>
          <button type="submit" class="btn btn-danger">Askıya Al</button>
        </div>
      </form>
    `);

    document.getElementById('suspendForm').addEventListener('submit', async ev => {
      ev.preventDefault();
      try {
        const res = await api(`/api/admin/users/${id}/suspend`, {
          method: 'POST',
          body: JSON.stringify({ isSuspended: true, reason: document.getElementById('susReason').value.trim() })
        });
        closeModal();
        closeDrawer();
        showToast(res.message);
        renderUsers();
      } catch (err) {
        showToast(err.message, true);
      }
    });
  }

  function openResetUserPasswordModal(id) {
    openModal('Kullanıcı Şifresini Sıfırla', `
      <form id="resetPassForm">
        <p class="muted-sm" style="margin-bottom:14px">En az 8 karakter, harf ve rakam içeren yeni şifre belirleyin. Eski oturumlar anında sonlandırılır.</p>
        <div class="field">
          <label>Yeni Şifre</label>
          <input id="ruNewPass" type="password" minlength="8" required />
        </div>
        <div class="modal-actions">
          <button type="button" class="btn btn-ghost" data-close-modal>Vazgeç</button>
          <button type="submit" class="btn btn-primary">Şifreyi Sıfırla</button>
        </div>
      </form>
    `);

    document.getElementById('resetPassForm').addEventListener('submit', async ev => {
      ev.preventDefault();
      try {
        const res = await api(`/api/admin/users/${id}/reset-password`, {
          method: 'POST',
          body: JSON.stringify({ newPassword: document.getElementById('ruNewPass').value })
        });
        closeModal();
        showToast(res.message);
      } catch (err) {
        showToast(err.message, true);
      }
    });
  }

  async function exportUsersCsv() {
    try {
      const res = await fetch('/api/admin/users/export', {
        headers: state.accessToken ? { Authorization: `Bearer ${state.accessToken}` } : {},
        credentials: 'same-origin'
      });
      if (!res.ok) throw new Error('CSV dışa aktarılamadı.');
      const blob = await res.blob();
      const url = URL.createObjectURL(blob);
      const a = document.createElement('a');
      a.href = url;
      a.download = `tricy-kullanicilar-${new Date().toISOString().slice(0, 10)}.csv`;
      a.click();
      URL.revokeObjectURL(url);
      showToast('CSV indirildi.');
    } catch (e) {
      showToast(e.message, true);
    }
  }

  // ==================== 3. TASKS ====================
  async function renderTasks() {
    const f = state.tasksFilter;
    const qs = new URLSearchParams();
    if (f.q) qs.set('q', f.q);
    if (f.source) qs.set('source', f.source);
    if (f.category) qs.set('category', f.category);

    const [tasks, usersRes] = await Promise.all([
      api(`/api/admin/tasks?${qs.toString()}`),
      api('/api/admin/users?page=1&pageSize=100')
    ]);
    state.usersCache = usersRes.items;

    document.getElementById('content').innerHTML = `
      <div class="page-head">
        <div>
          <h2>Aktif Görevler (${tasks.length})</h2>
          <p class="page-sub">Kullanıcıların günlük ve haftalık alışkanlık programları</p>
        </div>
        ${canWrite() ? `<button type="button" class="btn btn-primary" data-action="open-assign-task" ${state.usersCache.length ? '' : 'disabled'}>Yeni Görev Ata</button>` : ''}
      </div>

      <div class="card">
        <div class="toolbar">
          <input id="tSearch" class="grow" value="${esc(f.q)}" placeholder="Görev veya kullanıcı ara..." />
          <select id="tSource">
            <option value="" ${f.source === '' ? 'selected' : ''}>Tüm Kaynaklar</option>
            <option value="AI" ${f.source === 'AI' ? 'selected' : ''}>AI</option>
            <option value="Manual" ${f.source === 'Manual' ? 'selected' : ''}>Manual</option>
            <option value="Admin" ${f.source === 'Admin' ? 'selected' : ''}>Admin</option>
          </select>
          <select id="tCat">
            <option value="" ${f.category === '' ? 'selected' : ''}>Tüm Kategoriler</option>
            ${['Genel','Spor','Su','Beslenme','Uyku','Odak','Sağlık'].map(c =>
              `<option value="${c}" ${f.category === c ? 'selected' : ''}>${c}</option>`
            ).join('')}
          </select>
          <button type="button" class="btn btn-primary" data-action="filter-tasks">Filtrele</button>
        </div>

        <div class="table-wrap">
          <table>
            <thead><tr><th>Kullanıcı</th><th>Görev</th><th>Zamanlama</th><th>Kaynak</th><th>XP</th><th>İşlem</th></tr></thead>
            <tbody>
              ${tasks.length ? tasks.map(t => `
                <tr>
                  <td><strong>${esc(t.userName)}</strong><div class="muted-sm">${esc(t.userEmail)}</div></td>
                  <td>
                    <strong>${esc(t.title)}</strong>
                    <div class="muted-sm">${esc(t.category)}${t.description ? ' · ' + esc(t.description) : ''}</div>
                  </td>
                  <td class="tabular">
                    <strong class="text-emerald">${esc(t.scheduledTime)}</strong>
                    <div class="muted-sm">Günler: ${esc(t.daysOfWeek)}</div>
                  </td>
                  <td><span class="badge ${t.source === 'AI' ? 'b-emerald' : t.source === 'Admin' ? 'b-cyan' : 'b-neutral'}">${esc(t.source)}</span></td>
                  <td class="tabular">+${t.xpReward} XP</td>
                  <td>
                    ${canWrite() ? `<button type="button" class="btn btn-danger btn-sm" data-action="delete-task" data-id="${esc(t.id)}" data-title="${esc(t.title)}">Kaldır</button>` : '<span class="muted-sm">—</span>'}
                  </td>
                </tr>
              `).join('') : '<tr><td colspan="6" class="empty-cell">Aktif görev bulunamadı.</td></tr>'}
            </tbody>
          </table>
        </div>
      </div>
    `;
  }

  function openAssignTaskModal() {
    openModal('Kullanıcıya Görev Ata', `
      <form id="assignTaskForm">
        <div class="field">
          <label>Kullanıcı</label>
          <select id="ntUser" required>
            ${state.usersCache.map(u => `<option value="${esc(u.id)}">${esc(u.name)} (${esc(u.email)})</option>`).join('')}
          </select>
        </div>
        <div class="field"><label>Görev Başlığı</label><input id="ntTitle" placeholder="Ör. 30 dk tempolu yürüyüş" required /></div>
        <div class="field"><label>Açıklama (opsiyonel)</label><input id="ntDesc" placeholder="Uygulama notu" /></div>
        <div class="form-row">
          <div class="field"><label>Saat</label><input id="ntTime" type="time" value="09:00" required /></div>
          <div class="field"><label>XP Ödülü</label><input id="ntXp" type="number" min="5" max="500" value="25" required /></div>
          <div class="field">
            <label>Kategori</label>
            <select id="ntCat">
              <option>Genel</option><option>Spor</option><option>Su</option>
              <option>Beslenme</option><option>Uyku</option><option>Odak</option><option>Sağlık</option>
            </select>
          </div>
        </div>
        <div class="field"><label>Günler (1=Pzt .. 7=Paz)</label><input id="ntDays" value="1,2,3,4,5,6,7" required /></div>
        <div class="modal-actions">
          <button type="button" class="btn btn-ghost" data-close-modal>İptal</button>
          <button type="submit" class="btn btn-primary">Görev Ata</button>
        </div>
      </form>
    `);

    document.getElementById('assignTaskForm').addEventListener('submit', async ev => {
      ev.preventDefault();
      try {
        await api('/api/admin/tasks', {
          method: 'POST',
          body: JSON.stringify({
            userId: document.getElementById('ntUser').value,
            title: document.getElementById('ntTitle').value.trim(),
            description: document.getElementById('ntDesc').value.trim(),
            category: document.getElementById('ntCat').value,
            xpReward: parseInt(document.getElementById('ntXp').value, 10) || 25,
            scheduledTime: document.getElementById('ntTime').value || '09:00',
            daysOfWeek: document.getElementById('ntDays').value.trim() || '1,2,3,4,5,6,7'
          })
        });
        closeModal();
        showToast('Görev atandı ve kullanıcıya bildirim gönderildi.');
        renderTasks();
      } catch (err) {
        showToast(err.message, true);
      }
    });
  }

  // ==================== 4. AI PROPOSALS ====================
  async function renderProposals() {
    const qs = state.proposalsFilter.status ? `?status=${encodeURIComponent(state.proposalsFilter.status)}` : '';
    const list = await api(`/api/admin/proposals${qs}`);

    document.getElementById('content').innerHTML = `
      <div class="page-head">
        <div>
          <h2>AI Program Önerileri (${list.length})</h2>
          <p class="page-sub">Yapay zeka koçunun kullanıcılara ürettiği günlük ve haftalık program önerileri</p>
        </div>
        <div class="actions-row">
          <select id="pStatus" style="width:170px">
            <option value="" ${state.proposalsFilter.status === '' ? 'selected' : ''}>Tüm Durumlar</option>
            <option value="Pending" ${state.proposalsFilter.status === 'Pending' ? 'selected' : ''}>Bekleyen</option>
            <option value="Approved" ${state.proposalsFilter.status === 'Approved' ? 'selected' : ''}>Onaylanan</option>
            <option value="Rejected" ${state.proposalsFilter.status === 'Rejected' ? 'selected' : ''}>Reddedilen</option>
          </select>
          <button type="button" class="btn btn-ghost" data-action="refresh-page">Yenile</button>
        </div>
      </div>

      <div class="card table-wrap">
        <table>
          <thead><tr><th>Kullanıcı</th><th>Program</th><th>Tür & Kaynak</th><th>Durum</th><th>Görevler</th><th>Tarih</th><th>İşlem</th></tr></thead>
          <tbody>
            ${list.length ? list.map(p => `
              <tr>
                <td><strong>${esc(p.userName)}</strong><div class="muted-sm">${esc(p.userEmail)}</div></td>
                <td><strong>${esc(p.title)}</strong><div class="muted-sm">${esc(p.coachMessage).slice(0, 100)}${p.coachMessage.length > 100 ? '...' : ''}</div></td>
                <td>
                  <span class="badge b-cyan">${p.programType === 'weekly' ? 'Haftalık' : 'Günlük'}</span>
                  <div class="muted-sm" style="margin-top:4px">${p.isOfflineFallback ? 'Çevrimdışı motor' : 'Canlı AI'}</div>
                </td>
                <td>
                  <span class="badge ${p.status === 'Approved' ? 'b-emerald' : p.status === 'Pending' ? 'b-amber' : 'b-danger'}">${esc(p.status)}</span>
                </td>
                <td>
                  ${p.items.map(i => `<div class="muted-sm tabular"><strong style="color:var(--text)">${esc(i.scheduledTime)}</strong> ${esc(i.title)}</div>`).join('')}
                </td>
                <td class="muted-sm tabular">${esc(fmtDate(p.createdAt))}</td>
                <td>
                  ${p.status === 'Pending' && canWrite() ? `
                    <div class="actions-row">
                      <button type="button" class="btn btn-primary btn-sm" data-action="moderate-proposal" data-id="${esc(p.id)}" data-status="Approved">Onayla</button>
                      <button type="button" class="btn btn-danger btn-sm" data-action="moderate-proposal" data-id="${esc(p.id)}" data-status="Rejected">Reddet</button>
                    </div>
                  ` : '<span class="muted-sm">—</span>'}
                </td>
              </tr>
            `).join('') : '<tr><td colspan="7" class="empty-cell">Kayıtlı AI program önerisi yok.</td></tr>'}
          </tbody>
        </table>
      </div>
    `;

    document.getElementById('pStatus').addEventListener('change', e => {
      state.proposalsFilter.status = e.target.value;
      renderProposals();
    });
  }

  // ==================== 5. NOTIFICATIONS ====================
  async function renderNotifications() {
    const [notifs, usersRes] = await Promise.all([
      api('/api/admin/notifications'),
      api('/api/admin/users?page=1&pageSize=100')
    ]);
    const users = usersRes.items;

    document.getElementById('content').innerHTML = `
      <div class="page-head">
        <div>
          <h2>Bildirim Merkezi</h2>
          <p class="page-sub">Hedef kitle segmentlerine veya belirli kullanıcılara bildirim gönder</p>
        </div>
      </div>

      <div class="grid-2">
        <div class="card">
          <div class="card-title" style="margin-bottom:14px">Yeni Bildirim Oluştur</div>
          <div class="notif-preview">
            <div class="notif-preview-head"><img src="/admin/logo.svg" alt="" /><span>TRICY · ÖNİZLEME</span></div>
            <div class="notif-preview-title" id="npTitle">Akşam Rutin Hatırlatması</div>
            <div class="notif-preview-body" id="npBody">Bugünkü hedeflerini tamamlayarak 60 günlük serini güçlendirmeyi unutma.</div>
          </div>

          <form id="broadcastForm">
            <div class="field">
              <label>Hedef Kitle</label>
              <select id="bnTarget">
                <option value="segment:all">Tüm Aktif Kullanıcılar</option>
                <option value="segment:active7d">Son 7 Günde Aktif Olanlar</option>
                <option value="segment:inactive7d">Son 7 Günde Pasif Olanlar</option>
                <option value="segment:onboarding_incomplete">Kurulumu Tamamlamayanlar</option>
                <optgroup label="Tekil Kullanıcı">
                  ${users.map(u => `<option value="user:${esc(u.id)}">${esc(u.name)} (${esc(u.email)})</option>`).join('')}
                </optgroup>
              </select>
            </div>
            <div class="field"><label>Başlık</label><input id="bnTitle" placeholder="Ör. Akşam Rutin Hatırlatması" required ${canWrite() ? '' : 'disabled'} /></div>
            <div class="field"><label>Mesaj İçeriği</label><textarea id="bnBody" rows="3" placeholder="Bildirim mesajını yazın..." required ${canWrite() ? '' : 'disabled'}></textarea></div>
            <button type="submit" class="btn btn-primary" ${canWrite() ? '' : 'disabled'}>Bildirimi Gönder</button>
          </form>
        </div>

        <div class="card">
          <div class="card-head">
            <span class="card-title">Son Gönderilen Bildirimler (${notifs.length})</span>
          </div>
          <div class="table-wrap" style="max-height:440px;overflow-y:auto">
            <table>
              <thead><tr><th>Kullanıcı</th><th>Başlık & İçerik</th><th>Durum</th></tr></thead>
              <tbody>
                ${notifs.length ? notifs.map(n => `
                  <tr>
                    <td><strong>${esc(n.userName)}</strong><div class="muted-sm tabular">${esc(fmtRel(n.createdAt))}</div></td>
                    <td><strong>${esc(n.title)}</strong><div class="muted-sm">${esc(n.body)}</div></td>
                    <td><span class="badge ${n.isRead ? 'b-emerald' : 'b-amber'}">${n.isRead ? 'Okundu' : 'Okunmadı'}</span></td>
                  </tr>
                `).join('') : '<tr><td colspan="3" class="empty-cell">Henüz bildirim gönderilmedi.</td></tr>'}
              </tbody>
            </table>
          </div>
        </div>
      </div>
    `;

    const titleEl = document.getElementById('bnTitle');
    const bodyEl = document.getElementById('bnBody');
    titleEl.addEventListener('input', () => {
      document.getElementById('npTitle').textContent = titleEl.value.trim() || 'Bildirim Başlığı';
    });
    bodyEl.addEventListener('input', () => {
      document.getElementById('npBody').textContent = bodyEl.value.trim() || 'Bildirim önizleme metni...';
    });

    document.getElementById('broadcastForm').addEventListener('submit', async ev => {
      ev.preventDefault();
      const targetVal = document.getElementById('bnTarget').value;
      const payload = {
        userId: targetVal.startsWith('user:') ? targetVal.slice(5) : null,
        segment: targetVal.startsWith('segment:') ? targetVal.slice(8) : null,
        title: titleEl.value.trim(),
        body: bodyEl.value.trim(),
        type: 'Motivation'
      };
      try {
        const res = await api('/api/admin/notifications/broadcast', {
          method: 'POST',
          body: JSON.stringify(payload)
        });
        showToast(res.message);
        renderNotifications();
      } catch (err) {
        showToast(err.message, true);
      }
    });
  }

  // ==================== 6. AI SETTINGS ====================
  async function renderAiSettings() {
    const s = await api('/api/admin/ai-settings');
    const editable = isSuperAdmin();

    document.getElementById('content').innerHTML = `
      <div class="page-head">
        <div>
          <h2>AI Yapılandırması</h2>
          <p class="page-sub">Model, sağlayıcı, sistem talimatı ve şifreli API anahtarı yönetimi</p>
        </div>
        ${canWrite() ? '<button type="button" class="btn btn-ghost" id="testAiBtn">Canlı Bağlantıyı Test Et</button>' : ''}
      </div>

      <div class="card" style="max-width:740px">
        <form id="aiSettingsForm">
          <div class="form-row">
            <div class="field">
              <label>Aktif API Anahtarı (${esc(s.apiKeySource)})</label>
              <input value="${esc(s.maskedApiKey)}" disabled />
            </div>
            <div class="field">
              <label>Yeni API Anahtarı (boş bırakılırsa değişmez)</label>
              <input id="aiNewKey" type="password" placeholder="Yeni anahtar girin (DataProtection ile şifrelenir)" ${editable ? '' : 'disabled'} />
            </div>
          </div>

          <div class="form-row">
            <div class="field">
              <label>Sağlayıcı (Provider)</label>
              <select id="aiProv" ${editable ? '' : 'disabled'}>
                <option value="GeminiInteractions" ${s.provider === 'GeminiInteractions' ? 'selected' : ''}>GeminiInteractions</option>
                <option value="Gemini" ${s.provider === 'Gemini' ? 'selected' : ''}>Gemini (generateContent)</option>
                <option value="OpenAI" ${s.provider === 'OpenAI' ? 'selected' : ''}>OpenAI / Uyumlu API</option>
              </select>
            </div>
            <div class="field">
              <label>Model Adı</label>
              <input id="aiModel" value="${esc(s.model)}" required ${editable ? '' : 'disabled'} />
            </div>
          </div>

          <div class="field">
            <label>API Base URL</label>
            <input id="aiUrl" type="url" value="${esc(s.baseUrl)}" required ${editable ? '' : 'disabled'} />
          </div>

          <div class="field">
            <label>AI Koç Sistem Talimatı (System Prompt Addon)</label>
            <textarea id="aiPrompt" rows="4" ${editable ? '' : 'disabled'}>${esc(s.systemPromptAddon)}</textarea>
          </div>

          <div class="actions-row">
            ${editable ? '<button type="submit" class="btn btn-primary">Ayarları Güvenle Kaydet</button>' : '<span class="muted-sm">Değişiklik için SuperAdmin yetkisi gerekir.</span>'}
          </div>
        </form>
        <div id="aiTestResult"></div>
      </div>
    `;

    const testBtn = document.getElementById('testAiBtn');
    if (testBtn) {
      testBtn.addEventListener('click', async () => {
        testBtn.disabled = true;
        testBtn.textContent = 'Test ediliyor...';
        const box = document.getElementById('aiTestResult');
        box.innerHTML = '';
        try {
          const r = await api('/api/admin/ai-settings/test', { method: 'POST' });
          box.innerHTML = `
            <div class="test-result ${r.success ? 'ok' : 'fail'}">
              <strong>${r.success ? 'Bağlantı Başarılı' : 'Bağlantı Başarısız'}</strong> · ${esc(r.provider)} / ${esc(r.model)} · <span class="tabular">${r.latencyMs} ms</span>
              <div class="muted-sm" style="margin-top:6px">${esc(r.message)}</div>
            </div>
          `;
        } catch (err) {
          showToast(err.message, true);
        } finally {
          testBtn.disabled = false;
          testBtn.textContent = 'Canlı Bağlantıyı Test Et';
        }
      });
    }

    if (editable) {
      document.getElementById('aiSettingsForm').addEventListener('submit', async ev => {
        ev.preventDefault();
        try {
          const res = await api('/api/admin/ai-settings', {
            method: 'PUT',
            body: JSON.stringify({
              provider: document.getElementById('aiProv').value,
              model: document.getElementById('aiModel').value.trim(),
              baseUrl: document.getElementById('aiUrl').value.trim(),
              systemPromptAddon: document.getElementById('aiPrompt').value,
              apiKey: document.getElementById('aiNewKey').value.trim() || null
            })
          });
          showToast(res.message);
          renderAiSettings();
        } catch (err) {
          showToast(err.message, true);
        }
      });
    }
  }

  // ==================== 7. ADMIN ACCOUNTS ====================
  async function renderAdmins() {
    if (!isSuperAdmin()) {
      document.getElementById('content').innerHTML = '<div class="card">Bu bölüm yalnızca SuperAdmin yetkisine açıktır.</div>';
      return;
    }
    const list = await api('/api/admin/admins');
    state.adminsCache = list;

    document.getElementById('content').innerHTML = `
      <div class="page-head">
        <div>
          <h2>Yöneticiler & Roller (${list.length})</h2>
          <p class="page-sub">SuperAdmin (tam yetki), Moderator (operasyon), Viewer (salt okunur)</p>
        </div>
        <button type="button" class="btn btn-primary" data-action="open-create-admin">Yeni Yönetici Ekle</button>
      </div>

      <div class="card table-wrap">
        <table>
          <thead><tr><th>Yönetici</th><th>Rol</th><th>Durum</th><th>Son Giriş</th><th>Kayıt</th><th>İşlem</th></tr></thead>
          <tbody>
            ${list.map(a => `
              <tr>
                <td><strong>${esc(a.displayName)}</strong><div class="muted-sm">@${esc(a.username)}</div></td>
                <td><span class="badge ${a.role === 'SuperAdmin' ? 'b-emerald' : a.role === 'Moderator' ? 'b-cyan' : 'b-neutral'}">${esc(a.role)}</span></td>
                <td>
                  ${a.isActive ? '<span class="badge b-emerald">Aktif</span>' : '<span class="badge b-danger">Pasif</span>'}
                  ${a.lockoutUntilUtc && new Date(a.lockoutUntilUtc) > new Date() ? '<span class="badge b-amber">Kilitli</span>' : ''}
                </td>
                <td class="muted-sm">${esc(fmtRel(a.lastLoginAtUtc))}</td>
                <td class="muted-sm tabular">${esc(fmtDate(a.createdAtUtc))}</td>
                <td>
                  <div class="actions-row">
                    <button type="button" class="btn btn-ghost btn-sm" data-action="edit-admin" data-id="${esc(a.id)}">Düzenle</button>
                    ${a.id !== state.admin.id ? `<button type="button" class="btn btn-danger btn-sm" data-action="delete-admin" data-id="${esc(a.id)}" data-name="${esc(a.username)}">Sil</button>` : ''}
                  </div>
                </td>
              </tr>
            `).join('')}
          </tbody>
        </table>
      </div>
    `;
  }

  function openCreateAdminModal() {
    openModal('Yeni Yönetici Hesabı', `
      <form id="createAdminForm">
        <div class="form-row">
          <div class="field"><label>Kullanıcı Adı</label><input id="naUser" minlength="3" placeholder="moderator1" required /></div>
          <div class="field"><label>Görünen Ad</label><input id="naName" minlength="2" placeholder="Ad Soyad" required /></div>
        </div>
        <div class="form-row">
          <div class="field">
            <label>Rol</label>
            <select id="naRole">
              <option value="Moderator">Moderator</option>
              <option value="Viewer">Viewer (Salt Okunur)</option>
              <option value="SuperAdmin">SuperAdmin</option>
            </select>
          </div>
          <div class="field"><label>Şifre (en az 10 karakter)</label><input id="naPass" type="password" minlength="10" required /></div>
        </div>
        <div class="modal-actions">
          <button type="button" class="btn btn-ghost" data-close-modal>İptal</button>
          <button type="submit" class="btn btn-primary">Yöneticiyi Oluştur</button>
        </div>
      </form>
    `);

    document.getElementById('createAdminForm').addEventListener('submit', async ev => {
      ev.preventDefault();
      try {
        await api('/api/admin/admins', {
          method: 'POST',
          body: JSON.stringify({
            username: document.getElementById('naUser').value.trim(),
            displayName: document.getElementById('naName').value.trim(),
            role: document.getElementById('naRole').value,
            password: document.getElementById('naPass').value
          })
        });
        closeModal();
        showToast('Yönetici hesabı oluşturuldu.');
        renderAdmins();
      } catch (err) {
        showToast(err.message, true);
      }
    });
  }

  function openEditAdminModal(id) {
    const a = state.adminsCache.find(x => x.id === id);
    if (!a) return;
    openModal(`Yöneticiyi Düzenle (@${a.username})`, `
      <form id="editAdminForm">
        <div class="field"><label>Görünen Ad</label><input id="eaName" value="${esc(a.displayName)}" required /></div>
        <div class="form-row">
          <div class="field">
            <label>Rol</label>
            <select id="eaRole">
              <option value="SuperAdmin" ${a.role === 'SuperAdmin' ? 'selected' : ''}>SuperAdmin</option>
              <option value="Moderator" ${a.role === 'Moderator' ? 'selected' : ''}>Moderator</option>
              <option value="Viewer" ${a.role === 'Viewer' ? 'selected' : ''}>Viewer</option>
            </select>
          </div>
          <div class="field">
            <label>Durum</label>
            <select id="eaActive">
              <option value="true" ${a.isActive ? 'selected' : ''}>Aktif</option>
              <option value="false" ${!a.isActive ? 'selected' : ''}>Pasif</option>
            </select>
          </div>
        </div>
        <div class="field"><label>Yeni Şifre (opsiyonel, en az 10 karakter)</label><input id="eaPass" type="password" placeholder="Değiştirmek istemiyorsanız boş bırakın" /></div>
        <div class="modal-actions">
          <button type="button" class="btn btn-ghost" data-close-modal>İptal</button>
          <button type="submit" class="btn btn-primary">Kaydet</button>
        </div>
      </form>
    `);

    document.getElementById('editAdminForm').addEventListener('submit', async ev => {
      ev.preventDefault();
      try {
        await api(`/api/admin/admins/${id}`, {
          method: 'PUT',
          body: JSON.stringify({
            displayName: document.getElementById('eaName').value.trim(),
            role: document.getElementById('eaRole').value,
            isActive: document.getElementById('eaActive').value === 'true',
            newPassword: document.getElementById('eaPass').value || null
          })
        });
        closeModal();
        showToast('Yönetici güncellendi.');
        renderAdmins();
      } catch (err) {
        showToast(err.message, true);
      }
    });
  }

  // ==================== 8. AUDIT LOGS ====================
  async function renderAudits() {
    const f = state.auditsFilter;
    const qs = new URLSearchParams();
    if (f.q) qs.set('q', f.q);
    qs.set('page', String(f.page));
    qs.set('pageSize', '25');

    const data = await api(`/api/admin/audit-logs?${qs.toString()}`);

    document.getElementById('content').innerHTML = `
      <div class="page-head">
        <div>
          <h2>Güvenlik & Denetim Kayıtları</h2>
          <p class="page-sub">Tüm yönetim eylemleri, giriş denemeleri ve yapılandırma değişiklikleri (${data.totalCount} kayıt)</p>
        </div>
      </div>

      <div class="card">
        <div class="toolbar">
          <input id="aSearch" class="grow" value="${esc(f.q)}" placeholder="Aktör, işlem veya açıklama ara..." />
          <button type="button" class="btn btn-primary" data-action="filter-audits">Ara</button>
        </div>
        <div class="table-wrap">
          <table>
            <thead><tr><th>Zaman</th><th>Aktör</th><th>İşlem</th><th>Özet</th><th>IP</th></tr></thead>
            <tbody>
              ${data.items.length ? data.items.map(a => `
                <tr>
                  <td class="muted-sm tabular">${esc(fmtDate(a.createdAtUtc))}</td>
                  <td><strong>${esc(a.actorUsername)}</strong><div class="muted-sm">${esc(a.actorRole)}</div></td>
                  <td><span class="badge ${a.action.includes('Failed') || a.action.includes('Deleted') || a.action.includes('Suspended') ? 'b-danger' : 'b-emerald'}">${esc(a.action)}</span></td>
                  <td>${esc(a.summary)}</td>
                  <td class="muted-sm tabular">${esc(a.ipAddress || '—')}</td>
                </tr>
              `).join('') : '<tr><td colspan="5" class="empty-cell">Kayıt bulunamadı.</td></tr>'}
            </tbody>
          </table>
        </div>

        <div class="pager">
          <span>Sayfa ${data.page} / ${Math.max(1, data.totalPages)}</span>
          <div class="actions-row">
            <button type="button" class="btn btn-ghost btn-sm" data-action="audits-page" data-page="${data.page - 1}" ${data.page <= 1 ? 'disabled' : ''}>Önceki</button>
            <button type="button" class="btn btn-ghost btn-sm" data-action="audits-page" data-page="${data.page + 1}" ${data.page >= data.totalPages ? 'disabled' : ''}>Sonraki</button>
          </div>
        </div>
      </div>
    `;
  }

  // ==================== 9. SYSTEM & ACCOUNT ====================
  async function renderSystem() {
    const h = await api('/api/admin/system/health');
    const upMin = Math.floor(h.runtime.uptimeSeconds / 60);

    document.getElementById('content').innerHTML = `
      <div class="page-head">
        <div>
          <h2>Sistem Sağlığı & Hesap Güvenliği</h2>
          <p class="page-sub">Veritabanı durumu, çalışma süresi ve yönetici şifre yönetimi</p>
        </div>
        <button type="button" class="btn btn-ghost" data-action="refresh-page">Yenile</button>
      </div>

      <div class="grid-2">
        <div class="card">
          <div class="card-head">
            <span class="card-title">Sistem & Veritabanı Teşhisi</span>
            <span class="badge ${h.status === 'Healthy' ? 'b-emerald' : 'b-danger'}">${esc(h.status)}</span>
          </div>
          <div class="detail-grid">
            <div class="mini-box"><div class="lbl">DB Gecikmesi</div><div class="val text-emerald">${h.database.latencyMs} ms</div></div>
            <div class="mini-box"><div class="lbl">Bellek Kullanımı</div><div class="val">${h.runtime.workingSetMb} MB</div></div>
            <div class="mini-box"><div class="lbl">Çalışma Süresi</div><div class="val">${upMin} dk</div></div>
            <div class="mini-box"><div class="lbl">Kullanıcılar</div><div class="val">${h.counts.users}</div></div>
            <div class="mini-box"><div class="lbl">Aktif Oturumlar</div><div class="val">${h.counts.activeRefreshTokens}</div></div>
            <div class="mini-box"><div class="lbl">Denetim Kaydı</div><div class="val">${h.counts.auditLogs}</div></div>
          </div>
          <p class="muted-sm">.NET ${esc(h.runtime.dotnetVersion)} · Sunucu UTC: ${esc(fmtDate(h.runtime.serverTimeUtc))}</p>
        </div>

        <div class="card">
          <div class="card-head">
            <span class="card-title">Yönetici Şifremi Değiştir</span>
          </div>
          <form id="changeAdminPassForm">
            <div class="field"><label>Mevcut Şifre</label><input id="cpOld" type="password" required /></div>
            <div class="field"><label>Yeni Şifre (en az 10 karakter, harf + rakam)</label><input id="cpNew" type="password" minlength="10" required /></div>
            <div class="field"><label>Yeni Şifre (Tekrar)</label><input id="cpConfirm" type="password" minlength="10" required /></div>
            <button type="submit" class="btn btn-primary">Şifreyi Güncelle</button>
          </form>
        </div>
      </div>
    `;

    document.getElementById('changeAdminPassForm').addEventListener('submit', async ev => {
      ev.preventDefault();
      const oldPass = document.getElementById('cpOld').value;
      const newPass = document.getElementById('cpNew').value;
      const confirmPass = document.getElementById('cpConfirm').value;
      if (newPass !== confirmPass) {
        showToast('Yeni şifreler eşleşmiyor.', true);
        return;
      }
      try {
        const res = await api('/api/admin/change-password', {
          method: 'POST',
          body: JSON.stringify({ currentPassword: oldPass, newPassword: newPass })
        });
        state.accessToken = res.token;
        showToast(res.message);
        document.getElementById('changeAdminPassForm').reset();
      } catch (err) {
        showToast(err.message, true);
      }
    });
  }

  // ==================== GLOBAL EVENT DELEGATION (ZERO INLINE HANDLERS) ====================
  document.addEventListener('click', async e => {
    const closeM = e.target.closest('[data-close-modal]');
    if (closeM || e.target.id === 'modalBackdrop') { closeModal(); return; }

    const closeD = e.target.closest('[data-close-drawer]');
    if (closeD || e.target.id === 'drawerBackdrop') { closeDrawer(); return; }

    const navBtn = e.target.closest('[data-page], [data-nav]');
    if (navBtn) {
      navigate(navBtn.dataset.page || navBtn.dataset.nav);
      return;
    }

    const actBtn = e.target.closest('[data-action]');
    if (!actBtn) return;

    const action = actBtn.dataset.action;
    const id = actBtn.dataset.id;

    try {
      switch (action) {
        case 'refresh-page': renderCurrentPage(); break;
        case 'filter-users': applyUserFilters(); break;
        case 'users-page':
          state.usersFilter.page = Math.max(1, parseInt(actBtn.dataset.page, 10) || 1);
          renderUsers();
          break;
        case 'export-users': exportUsersCsv(); break;
        case 'inspect-user': inspectUser(id); break;
        case 'edit-user': openEditUserModal(id); break;
        case 'toggle-suspend': openSuspendModal(id, actBtn.dataset.suspended === '1'); break;
        case 'revoke-user-sessions':
          openConfirm('Oturumları Kapat', 'Kullanıcının tüm mobil oturumları sonlandırılacak.', 'Oturumları Kapat', false, async () => {
            const res = await api(`/api/admin/users/${id}/revoke-sessions`, { method: 'POST' });
            showToast(res.message);
            inspectUser(id);
          });
          break;
        case 'reset-user-pass': openResetUserPasswordModal(id); break;
        case 'delete-user':
          openConfirm('Kullanıcıyı Kalıcı Sil', `"${actBtn.dataset.name}" kullanıcısı ve tüm görev/evrim verileri kalıcı olarak silinecek. Bu işlem geri alınamaz.`, 'Kalıcı Olarak Sil', true, async () => {
            await api(`/api/admin/users/${id}`, { method: 'DELETE' });
            closeDrawer();
            showToast('Kullanıcı kalıcı olarak silindi.');
            renderUsers();
          });
          break;
        case 'filter-tasks':
          state.tasksFilter.q = document.getElementById('tSearch').value.trim();
          state.tasksFilter.source = document.getElementById('tSource').value;
          state.tasksFilter.category = document.getElementById('tCat').value;
          renderTasks();
          break;
        case 'open-assign-task': openAssignTaskModal(); break;
        case 'delete-task':
          openConfirm('Görevi Kaldır', `"${actBtn.dataset.title}" görevi pasifleştirilecek.`, 'Kaldır', true, async () => {
            await api(`/api/admin/tasks/${id}`, { method: 'DELETE' });
            showToast('Görev kaldırıldı.');
            renderTasks();
          });
          break;
        case 'moderate-proposal': {
          const st = actBtn.dataset.status;
          openConfirm(
            st === 'Approved' ? 'AI Programını Onayla' : 'AI Programını Reddet',
            st === 'Approved' ? 'Öneri onaylanacak ve görevler kullanıcıya eklenecek.' : 'Öneri reddedilecek.',
            st === 'Approved' ? 'Onayla & Ekle' : 'Reddet',
            st !== 'Approved',
            async () => {
              const res = await api(`/api/admin/proposals/${id}/status`, {
                method: 'POST',
                body: JSON.stringify({ status: st, applyTasks: st === 'Approved' })
              });
              showToast(res.message);
              renderProposals();
            }
          );
          break;
        }
        case 'open-create-admin': openCreateAdminModal(); break;
        case 'edit-admin': openEditAdminModal(id); break;
        case 'delete-admin':
          openConfirm('Yöneticiyi Sil', `@${actBtn.dataset.name} yönetici hesabı silinecek.`, 'Sil', true, async () => {
            await api(`/api/admin/admins/${id}`, { method: 'DELETE' });
            showToast('Yönetici hesabı silindi.');
            renderAdmins();
          });
          break;
        case 'filter-audits':
          state.auditsFilter.q = document.getElementById('aSearch').value.trim();
          state.auditsFilter.page = 1;
          renderAudits();
          break;
        case 'audits-page':
          state.auditsFilter.page = Math.max(1, parseInt(actBtn.dataset.page, 10) || 1);
          renderAudits();
          break;
      }
    } catch (err) {
      showToast(err.message || 'İşlem başarısız.', true);
    }
  });

  // Login submit
  document.getElementById('loginForm').addEventListener('submit', async e => {
    e.preventDefault();
    const errEl = document.getElementById('loginError');
    const btn = document.getElementById('loginSubmitBtn');
    errEl.textContent = '';
    btn.disabled = true;
    btn.textContent = 'Doğrulanıyor...';

    try {
      const res = await fetch('/api/admin/login', {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        credentials: 'same-origin',
        body: JSON.stringify({
          username: document.getElementById('loginUsername').value.trim(),
          password: document.getElementById('loginPassword').value
        })
      });
      const data = await res.json();
      if (!res.ok) throw new Error(data.message || 'Giriş başarısız.');
      state.accessToken = data.token;
      state.admin = data.admin;
      document.getElementById('loginPassword').value = '';
      showPanel();
    } catch (err) {
      errEl.textContent = err.message;
    } finally {
      btn.disabled = false;
      btn.textContent = 'Güvenli Giriş Yap';
    }
  });

  document.getElementById('logoutBtn').addEventListener('click', logout);
  document.getElementById('mobileMenuBtn').addEventListener('click', () => {
    document.getElementById('sidebar').classList.toggle('open');
  });

  document.addEventListener('keydown', e => {
    if (e.key === 'Escape') {
      closeModal();
      closeDrawer();
    }
  });

  // Boot: restore session cleanly via HttpOnly refresh cookie
  (async function boot() {
    try {
      const ok = await tryRefreshSession();
      if (ok) showPanel();
    } catch {}
  })();
})();
