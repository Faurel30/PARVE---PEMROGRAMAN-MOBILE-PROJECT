function initParveDashboard() {
  if (!document.getElementById("sidebar")) return;

  const params = new URLSearchParams(window.location.search);
  const session = {
    name: params.get("regName") || "Admin PARVE",
    role: params.get("regRole") || "Super Administrator",
  };

  const {
    getState,
    saveState,
    formatRupiah,
    formatTimeDot,
    formatIndonesianDateTime,
    getElapsedSeconds,
    formatStopwatch,
    getAccumulatedHours,
    getParkingFee,
    getOccupiedSlots,
    getAvailableSlots,
    applySavedTheme,
    toggleTheme,
    escapeHtml,
    initSupabase,
    pullFromSupabase,
    pushAllToSupabase,
    getSupabaseConfig,
    saveSupabaseConfig,
    disconnectSupabase,
    getConnectionStatus,
    updateTicketStatusRemote,
    completeTicketRemote,
    updateMallSlotRemote,
    topUpWalletRemote,
    updateSettingsRemote,
    addOfficerRemote,
    deleteOfficerRemote,
    onStatusChange,
  } = ParveStore;

  const SECTION_TITLES = {
    overview: "Ringkasan Operasional",
    tickets: "Tiket & Valet Aktif",
    malls: "Lokasi & Slot Mall",
    transactions: "Transaksi & Pembayaran",
    users: "Pengguna & Kendaraan",
    settings: "Tarif & Petugas Valet",
    database: "Pengaturan Database",
  };

  let globalSearchQuery = "";

  // Profil & Tema (Capslock Tanpa Emoji)
  const nameEl = document.getElementById("adminNameDisplay");
  const roleEl = document.querySelector(".admin-role");
  const avatarEl = document.querySelector(".admin-profile .avatar");
  if (nameEl) nameEl.textContent = session.name;
  if (roleEl) roleEl.textContent = session.role;
  if (avatarEl) {
    avatarEl.textContent =
      session.name
        .split(" ")
        .filter(Boolean)
        .slice(0, 2)
        .map((w) => w[0].toUpperCase())
        .join("") || "AD";
  }

  const themeBtn = document.getElementById("themeToggleBtn");
  const updateThemeBtn = (theme) => {
    const label = theme === "dark" ? "MODE TERANG" : "MODE GELAP";
    if (themeBtn) themeBtn.textContent = label;
    const loginBtn = document.getElementById("loginThemeToggleBtn");
    if (loginBtn) loginBtn.textContent = label;
  };
  updateThemeBtn(applySavedTheme());
  themeBtn?.addEventListener("click", () => updateThemeBtn(toggleTheme()));

  // Sidebar & Navigasi Halaman
  const sidebar = document.getElementById("sidebar");
  document.getElementById("sidebarToggle")?.addEventListener("click", () => sidebar.classList.add("open"));
  document.getElementById("closeSidebarBtn")?.addEventListener("click", () => sidebar.classList.remove("open"));

  function switchSection(sectionKey) {
    if (!sectionKey) return;
    const radioEl = document.getElementById(`nav-${sectionKey}`);
    if (radioEl) radioEl.checked = true;
    document.querySelectorAll(".nav-item").forEach((btn) => {
      btn.classList.toggle("active", btn.dataset.section === sectionKey);
    });
    document.querySelectorAll(".page-section").forEach((sec) => {
      sec.classList.toggle("active", sec.id === `section-${sectionKey}`);
    });
    document.getElementById("pageTitle").textContent = SECTION_TITLES[sectionKey] || "Dashboard PARVE";
    sidebar?.classList.remove("open");
    renderAll();
  }

  document.querySelectorAll(".nav-radio").forEach((r) => {
    r.addEventListener("change", () => r.checked && switchSection(r.dataset.section));
  });
  document.querySelectorAll(".nav-item").forEach((btn) => {
    btn.addEventListener("click", () => switchSection(btn.dataset.section));
  });
  document.querySelectorAll("[data-goto]").forEach((btn) => {
    btn.addEventListener("click", () => switchSection(btn.dataset.goto));
  });

  // Pencarian & Filter
  document.getElementById("globalSearch")?.addEventListener("input", (e) => {
    globalSearchQuery = e.target.value.trim().toLowerCase();
    renderAll();
  });
  ["filterTicketStatus", "filterTicketMall"].forEach((id) =>
    document.getElementById(id)?.addEventListener("change", renderTickets)
  );
  ["filterTrxType", "filterTrxMethod"].forEach((id) =>
    document.getElementById(id)?.addEventListener("change", renderTransactions)
  );

  // Toast & Modal Helpers
  function showToast(msg) {
    const container = document.getElementById("toastContainer");
    const toast = document.createElement("div");
    toast.className = "toast";
    toast.textContent = msg;
    container.appendChild(toast);
    setTimeout(() => toast.remove(), 3000);
  }

  const openModal = (id) => document.getElementById(id)?.classList.remove("hidden");
  const closeModal = (id) => document.getElementById(id)?.classList.add("hidden");

  document.querySelectorAll("[data-close-modal]").forEach((b) =>
    b.addEventListener("click", () => closeModal(b.dataset.closeModal))
  );
  document.querySelectorAll(".modal-backdrop").forEach((bd) =>
    bd.addEventListener("click", (e) => e.target === bd && bd.classList.add("hidden"))
  );

  function statusBadgeClass(status) {
    if (status === "Terparkir aman") return "badge-green";
    if (status === "Menuju lobi penjemputan") return "badge-warn";
    if (status === "Diserahkan ke petugas") return "badge-gold";
    return "badge-muted";
  }

  function populateSelectOptions() {
    const { malls } = getState();
    const filterMall = document.getElementById("filterTicketMall");
    if (filterMall) {
      const prev = filterMall.value;
      filterMall.innerHTML =
        `<option value="all">Semua Mall</option>` +
        malls.map((m) => `<option value="${escapeHtml(m.name)}">${escapeHtml(m.name)}</option>`).join("");
      filterMall.value = prev || "all";
    }

    const officerMall = document.getElementById("newOfficerMall");
    if (officerMall) {
      officerMall.innerHTML = malls
        .map((m) => `<option value="${escapeHtml(m.name)}">${escapeHtml(m.name)}</option>`)
        .join("");
    }
  }

  // 1. RENDER OVERVIEW
  function renderOverview() {
    const state = getState();
    const activeTickets = state.tickets.filter((t) => t.isActive);
    const pickupCount = activeTickets.filter((t) => t.statusText === "Menuju lobi penjemputan").length;
    const totalSlots = state.malls.reduce((s, m) => s + m.totalSlots, 0);
    const totalOcc = state.malls.reduce((s, m) => s + getOccupiedSlots(m), 0);
    const revenue = state.transactions
      .filter((t) => t.type !== "Isi saldo")
      .reduce((s, t) => s + t.amount, 0);

    document.getElementById("navActiveBadge").textContent = activeTickets.length;
    document.getElementById("overviewKpis").innerHTML = `
      <div class="kpi-card hero">
        <span class="kpi-label">Total Pendapatan Layanan</span>
        <span class="kpi-value">${formatRupiah(revenue)}</span>
        <span class="kpi-sub">Valet &amp; Parkir Gedung (di luar Top-Up)</span>
      </div>
      <div class="kpi-card">
        <span class="kpi-label">Tiket Valet Aktif</span>
        <span class="kpi-value">${activeTickets.length}</span>
        <span class="kpi-sub">${state.tickets.length - activeTickets.length} riwayat selesai</span>
      </div>
      <div class="kpi-card">
        <span class="kpi-label">Sisa Slot Tersedia</span>
        <span class="kpi-value">${totalSlots - totalOcc} / ${totalSlots}</span>
        <span class="kpi-sub">${totalOcc} slot sedang terisi di ${state.malls.length} mall</span>
      </div>
      <div class="kpi-card">
        <span class="kpi-label">Permintaan Ambil Mobil</span>
        <span class="kpi-value">${pickupCount}</span>
        <span class="kpi-sub">Menunggu penyerahan di lobi</span>
      </div>
    `;

    document.getElementById("overviewMallList").innerHTML = state.malls.length
      ? state.malls
          .map((m) => {
            const occ = getOccupiedSlots(m);
            const avail = getAvailableSlots(m);
            const pct = Math.round((occ / m.totalSlots) * 100);
            const badge =
              avail === 0
                ? `<span class="badge badge-danger">Penuh (0/${m.totalSlots})</span>`
                : `<span class="badge badge-green">${avail} / ${m.totalSlots} Tersedia</span>`;
            return `
              <div class="mall-mini-item">
                <div class="mall-mini-top">
                  <div>
                    <strong>${escapeHtml(m.name)}</strong>
                    <div class="muted-text">${escapeHtml(m.dropoffLobby)} • ${escapeHtml(m.area)}</div>
                  </div>
                  ${badge}
                </div>
                <div class="progress-track">
                  <div class="progress-fill ${avail === 0 ? "full" : ""}" style="width:${pct}%"></div>
                </div>
              </div>
            `;
          })
          .join("")
      : `<p class="muted-text">Memuat data mall dari Supabase...</p>`;

    document.getElementById("overviewRecentTickets").innerHTML = activeTickets.length
      ? activeTickets
          .slice(0, 5)
          .map(
            (t) => `
            <div class="recent-item">
              <div>
                <strong>${escapeHtml(t.ticketCode)}</strong> • ${escapeHtml(t.plateNumber)}
                <div class="muted-text">${escapeHtml(t.locationName)} — ${escapeHtml(t.userName)}</div>
              </div>
              <div style="text-align:right">
                <div class="stopwatch-pill" data-stopwatch-id="${t.id}">${formatStopwatch(getElapsedSeconds(t))}</div>
                <div><span class="badge ${statusBadgeClass(t.statusText)}">${escapeHtml(t.statusText)}</span></div>
              </div>
            </div>
          `
          )
          .join("")
      : `<p class="muted-text">Belum ada tiket aktif saat ini.</p>`;
  }

  // 2. RENDER TIKET
  function renderTickets() {
    const { tickets } = getState();
    const statusFilter = document.getElementById("filterTicketStatus").value;
    const mallFilter = document.getElementById("filterTicketMall").value;

    const filtered = tickets.filter((t) => {
      if (statusFilter === "active" && !t.isActive) return false;
      if (statusFilter !== "all" && statusFilter !== "active" && t.statusText !== statusFilter) return false;
      if (mallFilter !== "all" && t.locationName !== mallFilter) return false;
      if (globalSearchQuery) {
        const hay = `${t.ticketCode} ${t.userName} ${t.vehicleName} ${t.plateNumber} ${t.locationName} ${t.valetOfficerName}`.toLowerCase();
        if (!hay.includes(globalSearchQuery)) return false;
      }
      return true;
    });

    const tbody = document.getElementById("ticketsTableBody");
    if (!filtered.length) {
      tbody.innerHTML = `<tr><td colspan="7" class="muted-text" style="text-align:center;padding:24px;">Tidak ada tiket yang sesuai filter.</td></tr>`;
      return;
    }

    tbody.innerHTML = filtered
      .map(
        (t) => `
        <tr>
          <td>
            <strong>${escapeHtml(t.ticketCode)}</strong>
            <div class="muted-text">Valet: ${escapeHtml(t.valetPaymentMethod)}</div>
          </td>
          <td>
            <strong>${escapeHtml(t.userName)}</strong>
            <div class="muted-text">${escapeHtml(t.vehicleName)} • <strong>${escapeHtml(t.plateNumber)}</strong></div>
          </td>
          <td>
            <strong>${escapeHtml(t.locationName)}</strong>
            <div class="muted-text">${escapeHtml(t.parkingArea)}</div>
          </td>
          <td>${escapeHtml(t.valetOfficerName)}</td>
          <td>
            <div class="stopwatch-pill" data-stopwatch-id="${t.id}">${formatStopwatch(getElapsedSeconds(t))}</div>
            <div class="muted-text" data-fee-id="${t.id}">${getAccumulatedHours(t)} jam • ${formatRupiah(getParkingFee(t))}</div>
          </td>
          <td><span class="badge ${statusBadgeClass(t.statusText)}">${escapeHtml(t.statusText)}</span></td>
          <td>
            <div class="action-group">
              <button class="btn btn-subtle btn-sm" data-detail-ticket="${t.id}" type="button">Detail</button>
              ${t.isActive ? `<button class="btn btn-gold btn-sm" data-complete-ticket="${t.id}" type="button">Selesaikan</button>` : ""}
            </div>
          </td>
        </tr>
      `
      )
      .join("");
  }

  // 3. RENDER MALLS
  function renderMalls() {
    const state = getState();
    const totalSlots = state.malls.reduce((s, m) => s + m.totalSlots, 0);
    const totalOcc = state.malls.reduce((s, m) => s + getOccupiedSlots(m), 0);
    document.getElementById("mallSummaryPill").textContent = `Total ${totalOcc}/${totalSlots} Slot Terisi`;

    const filtered = state.malls.filter(
      (m) => !globalSearchQuery || `${m.name} ${m.area} ${m.dropoffLobby}`.toLowerCase().includes(globalSearchQuery)
    );

    document.getElementById("mallsGrid").innerHTML = filtered
      .map((m) => {
        const occ = getOccupiedSlots(m);
        const avail = getAvailableSlots(m);
        const pct = Math.round((occ / m.totalSlots) * 100);
        return `
          <div class="mall-card">
            <div class="mall-card-top">
              <div>
                <h3>${escapeHtml(m.name)}</h3>
                <div class="muted-text">${escapeHtml(m.dropoffLobby)}</div>
              </div>
              ${avail === 0 ? `<span class="badge badge-danger">Parkir Penuh</span>` : `<span class="badge badge-green">${avail} Slot Tersedia</span>`}
            </div>
            <div class="mall-meta">
              <span>Area: <strong>${escapeHtml(m.area)}</strong></span>
              <span>Tarif Valet: <strong>${escapeHtml(m.valetRate)}</strong></span>
            </div>
            <div>
              <div style="display:flex;justify-content:space-between;font-size:0.84rem;margin-bottom:6px;">
                <strong>${avail} dari ${m.totalSlots} slot tersedia</strong>
                <span class="muted-text">${occ} terisi (${pct}%)</span>
              </div>
              <div class="progress-track">
                <div class="progress-fill ${avail === 0 ? "full" : ""}" style="width:${pct}%"></div>
              </div>
            </div>
            <div class="mall-controls">
              <span class="muted-text">Ubah Slot Terisi:</span>
              <div class="action-group">
                <button class="btn btn-subtle btn-sm" data-slot-delta="-1" data-mall-id="${m.id}" type="button">-1</button>
                <button class="btn btn-subtle btn-sm" data-slot-delta="1" data-mall-id="${m.id}" type="button">+1</button>
                <button class="btn btn-subtle btn-sm" data-slot-reset="${m.id}" type="button">Reset</button>
              </div>
            </div>
          </div>
        `;
      })
      .join("");
  }

  // 4. RENDER TRANSAKSI
  function renderTransactions() {
    const state = getState();
    const typeFilter = document.getElementById("filterTrxType").value;
    const methodFilter = document.getElementById("filterTrxMethod").value;

    const sumByType = (type) =>
      state.transactions.filter((t) => t.type === type).reduce((s, t) => s + t.amount, 0);

    document.getElementById("transactionKpis").innerHTML = `
      <div class="kpi-card hero">
        <span class="kpi-label">Pendapatan Layanan Valet</span>
        <span class="kpi-value">${formatRupiah(sumByType("Layanan valet"))}</span>
        <span class="kpi-sub">Tarif aktif ${formatRupiah(state.settings.valetFee)}/sesi</span>
      </div>
      <div class="kpi-card">
        <span class="kpi-label">Pendapatan Parkir Gedung</span>
        <span class="kpi-value">${formatRupiah(sumByType("Parkir gedung"))}</span>
        <span class="kpi-sub">Tarif aktif ${formatRupiah(state.settings.hourlyRate)}/jam</span>
      </div>
      <div class="kpi-card">
        <span class="kpi-label">Total Top-Up Dompet PARVE</span>
        <span class="kpi-value">${formatRupiah(sumByType("Isi saldo"))}</span>
        <span class="kpi-sub">Saldo masuk pelanggan</span>
      </div>
    `;

    const filtered = state.transactions.filter((t) => {
      if (typeFilter !== "all" && t.type !== typeFilter) return false;
      if (methodFilter !== "all" && t.method !== methodFilter) return false;
      if (globalSearchQuery && !`${t.id} ${t.type} ${t.subtitle} ${t.method}`.toLowerCase().includes(globalSearchQuery)) {
        return false;
      }
      return true;
    });

    const tbody = document.getElementById("transactionsTableBody");
    tbody.innerHTML = filtered.length
      ? filtered
          .map(
            (t) => `
            <tr>
              <td><strong>${escapeHtml(t.id)}</strong></td>
              <td>${escapeHtml(t.date)}</td>
              <td><span class="badge ${t.type === "Isi saldo" ? "badge-green" : "badge-gold"}">${escapeHtml(t.type)}</span></td>
              <td>${escapeHtml(t.subtitle)}</td>
              <td>${escapeHtml(t.method)}</td>
              <td><strong>${formatRupiah(t.amount)}</strong></td>
            </tr>
          `
          )
          .join("")
      : `<tr><td colspan="6" class="muted-text" style="text-align:center;padding:24px;">Tidak ada transaksi ditemukan.</td></tr>`;
  }

  // 5. RENDER PENGGUNA
  function renderUsers() {
    const filtered = getState().users.filter(
      (u) =>
        !globalSearchQuery ||
        `${u.fullName} ${u.email} ${u.phone} ${u.vehicle.name} ${u.vehicle.plateNumber}`
          .toLowerCase()
          .includes(globalSearchQuery)
    );

    document.getElementById("usersTableBody").innerHTML = filtered
      .map(
        (u) => `
        <tr>
          <td><strong>${escapeHtml(u.fullName)}</strong></td>
          <td><div>${escapeHtml(u.phone)}</div><div class="muted-text">${escapeHtml(u.email)}</div></td>
          <td><strong>${escapeHtml(u.vehicle.name)}</strong><div class="muted-text">${escapeHtml(u.vehicle.specs)}</div></td>
          <td><span class="badge badge-muted">${escapeHtml(u.vehicle.plateNumber)}</span></td>
          <td><strong>${formatRupiah(u.walletBalance)}</strong></td>
          <td><button class="btn btn-gold btn-sm" data-topup-user="${u.id}" type="button">+ Isi Saldo</button></td>
        </tr>
      `
      )
      .join("");
  }

  // 6. RENDER TARIF & PETUGAS
  function renderSettings() {
    const { settings, officers } = getState();
    document.getElementById("inputValetFee").value = settings.valetFee;
    document.getElementById("inputHourlyRate").value = settings.hourlyRate;

    document.getElementById("officersList").innerHTML = officers
      .map(
        (o) => `
        <div class="officer-item">
          <div>
            <strong>${escapeHtml(o.name)}</strong>
            <div class="muted-text">Penempatan: ${escapeHtml(o.mallName)}</div>
          </div>
          <button class="btn btn-danger btn-sm" data-delete-officer="${o.id}" type="button">Hapus</button>
        </div>
      `
      )
      .join("");
  }

  // 7. RENDER PENGATURAN DATABASE SUPABASE
  function renderDatabase() {
    const state = getState();
    const cfg = getSupabaseConfig();
    const status = getConnectionStatus();

    const urlInput = document.getElementById("inputSupabaseUrl");
    const keyInput = document.getElementById("inputSupabaseKey");
    if (urlInput && document.activeElement !== urlInput) urlInput.value = cfg.url || "";
    if (keyInput && document.activeElement !== keyInput) keyInput.value = cfg.anonKey || "";

    const badge = document.getElementById("supabaseDetailBadge");
    const statusText = document.getElementById("supabaseStatusText");
    if (badge) {
      if (status.mode === "connected") {
        badge.className = "badge badge-green";
        badge.textContent = "Terhubung";
      } else if (status.mode === "connecting") {
        badge.className = "badge badge-gold";
        badge.textContent = "Menghubungkan...";
      } else if (status.mode === "error") {
        badge.className = "badge badge-danger";
        badge.textContent = "Error Koneksi";
      } else {
        badge.className = "badge badge-muted";
        badge.textContent = "Mode Lokal";
      }
    }
    if (statusText) statusText.textContent = `Status: ${status.message}`;

    const statsEl = document.getElementById("dbTableStats");
    if (statsEl) {
      statsEl.innerHTML = `
        <div class="kpi-card hero">
          <span class="kpi-label">Tabel public.malls</span>
          <span class="kpi-value">${state.malls.length}</span>
          <span class="kpi-sub">Lokasi mall terdaftar</span>
        </div>
        <div class="kpi-card">
          <span class="kpi-label">Tabel public.tickets</span>
          <span class="kpi-value">${state.tickets.length}</span>
          <span class="kpi-sub">${state.tickets.filter((t) => t.isActive).length} aktif • ${state.tickets.filter((t) => !t.isActive).length} selesai</span>
        </div>
        <div class="kpi-card">
          <span class="kpi-label">Tabel public.profiles</span>
          <span class="kpi-value">${state.users.length}</span>
          <span class="kpi-sub">Pengguna &amp; kendaraan</span>
        </div>
        <div class="kpi-card">
          <span class="kpi-label">Tabel public.wallet_transactions</span>
          <span class="kpi-value">${state.transactions.length}</span>
          <span class="kpi-sub">Total riwayat transaksi</span>
        </div>
      `;
    }
  }

  function renderAll() {
    populateSelectOptions();
    renderOverview();
    renderTickets();
    renderMalls();
    renderTransactions();
    renderUsers();
    renderSettings();
    renderDatabase();
  }

  // DETAIL & UPDATE STATUS TIKET
  function openTicketDetail(ticketId) {
    const ticket = getState().tickets.find((t) => t.id === ticketId);
    if (!ticket) return;

    document.getElementById("detailTicketCode").textContent = ticket.ticketCode;
    document.getElementById("detailTicketSubtitle").textContent = `${ticket.locationName} • ${ticket.parkingArea}`;
    document.getElementById("detailModalBody").innerHTML = `
      <div class="detail-grid">
        <div class="detail-box">
          <small>Pelanggan &amp; Kendaraan</small>
          <strong>${escapeHtml(ticket.userName)}</strong>
          <div>${escapeHtml(ticket.vehicleName)} (${escapeHtml(ticket.plateNumber)})</div>
          <div class="muted-text">${escapeHtml(ticket.vehicleSpecs)}</div>
        </div>
        <div class="detail-box">
          <small>Durasi &amp; Estimasi Biaya Parkir</small>
          <div class="stopwatch-pill" data-stopwatch-id="${ticket.id}">${formatStopwatch(getElapsedSeconds(ticket))}</div>
          <div data-fee-id="${ticket.id}">${getAccumulatedHours(ticket)} jam • ${formatRupiah(getParkingFee(ticket))}</div>
          <div class="muted-text">Valet (${formatRupiah(ticket.valetFeeAmount)}) • ${escapeHtml(ticket.valetPaymentMethod)}</div>
        </div>
      </div>
      ${
        ticket.isActive
          ? `
        <div class="detail-box" style="margin-bottom:14px;">
          <small>Perbarui Tahap Perjalanan Kendaraan</small>
          <div class="action-group" style="margin-top:8px;">
            <button class="btn btn-subtle btn-sm" data-set-status="Diserahkan ke petugas" data-tid="${ticket.id}" type="button">1. Diserahkan</button>
            <button class="btn btn-subtle btn-sm" data-set-status="Terparkir aman" data-tid="${ticket.id}" type="button">2. Terparkir Aman</button>
            <button class="btn btn-subtle btn-sm" data-set-status="Menuju lobi penjemputan" data-tid="${ticket.id}" type="button">3. Menuju Lobi</button>
            <button class="btn btn-gold btn-sm" data-complete-ticket="${ticket.id}" type="button">4. Selesaikan &amp; Bayar</button>
          </div>
        </div>
      `
          : ""
      }
      <strong>Riwayat Perjalanan Kendaraan</strong>
      <div class="journey-list">
        ${ticket.journeySteps
          .map(
            (s) => `
          <div class="journey-step">
            <div><strong>${escapeHtml(s.title)}</strong><div class="muted-text">${escapeHtml(s.subtitle)}</div></div>
            <strong>${escapeHtml(s.time)} WIB</strong>
          </div>
        `
          )
          .join("")}
      </div>
    `;
    openModal("detailModal");
  }

  function updateTicketStatus(ticketId, nextStatus) {
    const state = getState();
    const ticket = state.tickets.find((t) => t.id === ticketId);
    if (!ticket || !ticket.isActive) return;

    ticket.statusText = nextStatus;
    ticket.journeySteps.push({
      title: nextStatus,
      subtitle:
        nextStatus === "Menuju lobi penjemputan"
          ? `Petugas ${ticket.valetOfficerName} membawa kendaraan ke lobi`
          : ticket.parkingArea,
      time: formatTimeDot(),
    });

    saveState(state);
    updateTicketStatusRemote(ticket);
    renderAll();
    openTicketDetail(ticketId);
    showToast(`Status ${ticket.ticketCode} diperbarui: ${nextStatus}`);
  }

  function completeTicket(ticketId) {
    const state = getState();
    const ticket = state.tickets.find((t) => t.id === ticketId);
    if (!ticket || !ticket.isActive) return;

    const elapsed = getElapsedSeconds(ticket);
    const hours = Math.max(1, Math.ceil(elapsed / 3600));
    const parkingFee = hours * ticket.hourlyRate;
    const timeNow = formatTimeDot();

    ticket.frozenElapsedSeconds = elapsed;
    ticket.isActive = false;
    ticket.statusText = "Selesai";
    ticket.journeySteps.push({
      title: "Selesai",
      subtitle: `Kendaraan diserahkan • Parkir ${hours} jam (${formatRupiah(parkingFee)}) lunas`,
      time: timeNow,
    });

    const newTrx = {
      id: `TRX-${Date.now().toString().slice(-8)}`,
      date: `Hari ini • ${timeNow}`,
      type: "Parkir gedung",
      subtitle: `${ticket.locationName} • ${ticket.plateNumber} (${hours} jam)`,
      method: ticket.valetPaymentMethod,
      amount: parkingFee,
    };
    state.transactions.unshift(newTrx);

    saveState(state);
    completeTicketRemote(ticket, parkingFee, newTrx);
    closeModal("detailModal");
    renderAll();
    showToast(`Tiket ${ticket.ticketCode} selesai.`);
  }

  // EVENT DELEGATION
  document.addEventListener("click", (e) => {
    const detailBtn = e.target.closest("[data-detail-ticket]");
    if (detailBtn) return openTicketDetail(detailBtn.dataset.detailTicket);

    const completeBtn = e.target.closest("[data-complete-ticket]");
    if (completeBtn) return completeTicket(completeBtn.dataset.completeTicket);

    const statusBtn = e.target.closest("[data-set-status]");
    if (statusBtn) return updateTicketStatus(statusBtn.dataset.tid, statusBtn.dataset.setStatus);

    const slotDeltaBtn = e.target.closest("[data-slot-delta]");
    if (slotDeltaBtn) {
      const state = getState();
      const mall = state.malls.find((m) => m.id === slotDeltaBtn.dataset.mallId);
      if (mall) {
        mall.occupiedSlots = Math.max(
          0,
          Math.min(mall.totalSlots, getOccupiedSlots(mall) + Number(slotDeltaBtn.dataset.slotDelta))
        );
        saveState(state);
        updateMallSlotRemote(mall);
        renderAll();
      }
      return;
    }

    const slotResetBtn = e.target.closest("[data-slot-reset]");
    if (slotResetBtn) {
      const state = getState();
      const mall = state.malls.find((m) => m.id === slotResetBtn.dataset.slotReset);
      if (mall) {
        mall.occupiedSlots = 0;
        saveState(state);
        updateMallSlotRemote(mall);
        renderAll();
        showToast(`Slot terisi ${mall.name} direset ke 0.`);
      }
      return;
    }

    const topupBtn = e.target.closest("[data-topup-user]");
    if (topupBtn) {
      const user = getState().users.find((u) => u.id === topupBtn.dataset.topupUser);
      if (user) {
        document.getElementById("topupUserId").value = user.id;
        document.getElementById("topupUserLabel").textContent =
          `Pelanggan: ${user.fullName} (Saldo saat ini: ${formatRupiah(user.walletBalance)})`;
        openModal("topupModal");
      }
      return;
    }

    const delOfficerBtn = e.target.closest("[data-delete-officer]");
    if (delOfficerBtn) {
      const id = delOfficerBtn.dataset.deleteOfficer;
      const state = getState();
      state.officers = state.officers.filter((o) => o.id !== id);
      saveState(state);
      deleteOfficerRemote(id);
      renderAll();
      showToast("Petugas berhasil dihapus.");
    }
  });

  // FORM HANDLERS
  document.getElementById("topupForm")?.addEventListener("submit", (e) => {
    e.preventDefault();
    const state = getState();
    const user = state.users.find((u) => u.id === document.getElementById("topupUserId").value);
    const amount = Number(document.getElementById("topupAmount").value);
    const method = document.getElementById("topupMethod").value;
    if (!user || amount <= 0) return;

    user.walletBalance += amount;
    state.transactions.unshift({
      id: `TRX-${Date.now().toString().slice(-8)}`,
      date: `Hari ini • ${formatTimeDot()}`,
      type: "Isi saldo",
      subtitle: `Top-Up Dompet PARVE • ${user.fullName}`,
      method,
      amount,
    });

    saveState(state);
    topUpWalletRemote(user, amount, method);
    closeModal("topupModal");
    renderAll();
    showToast(`Berhasil top-up ${formatRupiah(amount)} untuk ${user.fullName}.`);
  });

  document.getElementById("tariffForm")?.addEventListener("submit", (e) => {
    e.preventDefault();
    const state = getState();
    state.settings.valetFee = Number(document.getElementById("inputValetFee").value);
    state.settings.hourlyRate = Number(document.getElementById("inputHourlyRate").value);
    saveState(state);
    updateSettingsRemote(state.settings);
    renderAll();
    showToast("Tarif valet & parkir gedung berhasil disimpan.");
  });

  document.getElementById("officerForm")?.addEventListener("submit", (e) => {
    e.preventDefault();
    const name = document.getElementById("newOfficerName").value.trim();
    const mallName = document.getElementById("newOfficerMall").value;
    if (!name) return;

    const state = getState();
    const officer = { id: `off-${Date.now()}`, name, mallName };
    state.officers.push(officer);
    saveState(state);
    addOfficerRemote(officer);
    e.target.reset();
    renderAll();
    showToast(`Petugas ${name} ditambahkan.`);
  });

  // HANDLER PAGE PENGATURAN DATABASE
  document.getElementById("supabaseConfigForm")?.addEventListener("submit", async (e) => {
    e.preventDefault();
    const url = document.getElementById("inputSupabaseUrl").value.trim();
    const key = document.getElementById("inputSupabaseKey").value.trim();
    showToast("Menghubungkan ke database Supabase...");
    const res = await saveSupabaseConfig(url, key);
    renderAll();
    showToast(res.ok ? "Berhasil terhubung ke database Supabase!" : res.message);
  });

  document.getElementById("btnPullSupabase")?.addEventListener("click", async () => {
    showToast("Menarik data terbaru dari Supabase...");
    const res = await pullFromSupabase();
    renderAll();
    showToast(res.ok ? "Data terbaru berhasil di-pull dari Supabase!" : res.message);
  });

  document.getElementById("btnPushSupabase")?.addEventListener("click", async () => {
    showToast("Menyinkronkan data mall ke Supabase...");
    const res = await pushAllToSupabase();
    renderAll();
    showToast(res.message);
  });

  document.getElementById("btnDisconnectSupabase")?.addEventListener("click", () => {
    disconnectSupabase();
    renderAll();
    showToast("Koneksi database Supabase diputuskan.");
  });

  document.getElementById("exportCsvBtn")?.addEventListener("click", () => {
    const rows = [
      ["ID Transaksi", "Tanggal & Waktu", "Jenis Layanan", "Keterangan", "Metode Pembayaran", "Nominal (Rp)"],
      ...getState().transactions.map((t) => [t.id, t.date, t.type, t.subtitle, t.method, t.amount]),
    ];
    const csv = rows.map((r) => r.map((c) => `"${String(c).replace(/"/g, '""')}"`).join(",")).join("\n");
    const url = URL.createObjectURL(new Blob([csv], { type: "text/csv;charset=utf-8;" }));
    const a = document.createElement("a");
    a.href = url;
    a.download = "laporan-transaksi-parve.csv";
    a.click();
    URL.revokeObjectURL(url);
  });

  // REAL-TIME CLOCK & STOPWATCH (SETIAP 1 DETIK)
  function tickRealTime() {
    document.getElementById("liveDateTime").textContent = formatIndonesianDateTime();
    getState().tickets.forEach((t) => {
      if (!t.isActive) return;
      const secs = getElapsedSeconds(t);
      document.querySelectorAll(`[data-stopwatch-id="${t.id}"]`).forEach((el) => {
        el.textContent = formatStopwatch(secs);
      });
      document.querySelectorAll(`[data-fee-id="${t.id}"]`).forEach((el) => {
        el.textContent = `${getAccumulatedHours(t)} jam • ${formatRupiah(getParkingFee(t))}`;
      });
    });
  }

  onStatusChange(renderAll);
  renderAll();
  tickRealTime();
  setInterval(tickRealTime, 1000);
  initSupabase();
}

if (document.readyState === "loading") {
  document.addEventListener("DOMContentLoaded", initParveDashboard);
} else {
  initParveDashboard();
}
