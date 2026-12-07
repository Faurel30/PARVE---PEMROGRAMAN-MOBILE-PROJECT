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
    getTicketTimeInfo,
    getTicketFeeBreakdown,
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
    extendTicketTimeRemote,
    updateMallSlotRemote,
    topUpWalletRemote,
    updateSettingsRemote,
    addOfficerRemote,
    deleteOfficerRemote,
    onStatusChange,
    onTimeEvent,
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
  let activeDetailTicketId = null;
  const lastAlertedTimeState = {};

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
  document.getElementById("filterUserTimeStatus")?.addEventListener("change", renderUserTimeMonitor);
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

  function remainingToneClass(info) {
    if (info.timeState === "expired") return "danger";
    if (info.timeState === "expiring") return "warn";
    return "";
  }

  function formatRemainingText(t, info) {
    if (!t.isActive) return `Batas ${info.totalAllowedMinutes} mnt • Selesai`;
    if (info.timeState === "waiting") {
      return `Menunggu petugas memarkirkan • Kuota ${info.totalAllowedMinutes} mnt`;
    }
    const extTag = info.extendedMinutes > 0 ? ` (+${info.extendedMinutes} mnt)` : "";
    if (info.remainingSeconds <= 0) {
      const f = getTicketFeeBreakdown(t);
      return `Lewat ${formatStopwatch(Math.abs(info.remainingSeconds))} • Akumulasi ${formatRupiah(f.overtimeHourlyRate)}/jam`;
    }
    return `Sisa ${formatStopwatch(info.remainingSeconds)} • Batas ${info.totalAllowedMinutes} mnt${extTag}`;
  }

  function formatTicketFeeLine(t) {
    const f = getTicketFeeBreakdown(t);
    if (f.overtimeHours > 0) {
      return `${f.baseHours} jam (${formatRupiah(f.baseFee)}) + Akumulasi ${f.overtimeHours} jam (${formatRupiah(f.overtimeFee)}) = ${formatRupiah(f.totalParkingFee)}`;
    }
    const extNote =
      f.extensionCount > 0 ? ` • Extend ${f.extensionCount}x (${formatRupiah(f.extensionFeeTotal)})` : "";
    return `${f.baseHours} jam • ${formatRupiah(f.baseFee)}${extNote}`;
  }

  function renderTimeAlertBadge(t, info = getTicketTimeInfo(t)) {
    const cls = info.alertText ? info.badgeClass : "hidden";
    return `<span class="badge time-alert-badge ${cls}" data-time-badge-id="${t.id}">${escapeHtml(info.alertText)}</span>`;
  }

  function renderExtensionPill(t, info = getTicketTimeInfo(t)) {
    const cls = info.extendedMinutes > 0 ? "" : "hidden";
    return `<span class="badge badge-gold time-ext-pill ${cls}" data-ext-badge-id="${t.id}">+${info.extendedMinutes} mnt</span>`;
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
          .map((t) => {
            const feeInfo = getTicketFeeBreakdown(t);
            return `
            <div class="recent-item">
              <div>
                <strong>${escapeHtml(t.ticketCode)}</strong> • ${escapeHtml(t.plateNumber)}
                <div class="muted-text">${escapeHtml(t.locationName)} — <strong>${escapeHtml(t.userName)}</strong></div>
              </div>
              <div style="text-align:right">
                <div class="stopwatch-pill" data-stopwatch-id="${t.id}">${formatStopwatch(getElapsedSeconds(t))}</div>
                <div><span class="badge ${statusBadgeClass(t.statusText)}">${escapeHtml(t.statusText)}</span></div>
                <div class="status-total-fee" data-total-fee-id="${t.id}">Total Biaya: <strong>${formatRupiah(feeInfo.grandTotalWithExtension)}</strong></div>
              </div>
            </div>
          `;
          })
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
      .map((t) => {
        const feeInfo = getTicketFeeBreakdown(t);
        return `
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
          </td>
          <td>
            <div><span class="badge ${statusBadgeClass(t.statusText)}">${escapeHtml(t.statusText)}</span></div>
            <div class="status-total-fee" data-total-fee-id="${t.id}">Total Biaya: <strong>${formatRupiah(feeInfo.grandTotalWithExtension)}</strong></div>
          </td>
          <td>
            <div class="action-group">
              <button class="btn btn-subtle btn-sm" data-detail-ticket="${t.id}" type="button">Detail</button>
            </div>
          </td>
        </tr>
      `;
      })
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
        <span class="kpi-sub">Valet ${formatRupiah(state.settings.valetFee)} • Extend ${formatRupiah(state.settings.extensionFee ?? 15000)}/jam • Akumulasi ${formatRupiah(state.settings.overtimeHourlyRate ?? 20000)}/jam</span>
      </div>
      <div class="kpi-card">
        <span class="kpi-label">Total Top-Up Dompet PARVE</span>
        <span class="kpi-value">${formatRupiah(sumByType("Isi saldo"))}</span>
        <span class="kpi-sub">Saldo masuk pelanggan</span>
      </div>
      <div class="kpi-card">
        <span class="kpi-label">Total Transaksi Tercatat</span>
        <span class="kpi-value">${state.transactions.length}</span>
        <span class="kpi-sub">Tersinkronisasi real-time dari Supabase</span>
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
          <td>
            <div style="display:flex;align-items:center;gap:10px;">
              ${
                u.vehicle.photoBase64
                  ? `<img src="data:image/jpeg;base64,${escapeHtml(u.vehicle.photoBase64)}" alt="${escapeHtml(u.vehicle.name)}" style="width:48px;height:34px;object-fit:cover;border-radius:7px;border:1px solid var(--border);flex-shrink:0;" />`
                  : ""
              }
              <div>
                <strong>${escapeHtml(u.vehicle.name)}</strong>
                <div class="muted-text">${escapeHtml(u.vehicle.specs)}</div>
              </div>
            </div>
          </td>
          <td><span class="badge badge-muted">${escapeHtml(u.vehicle.plateNumber)}</span></td>
          <td><strong>${formatRupiah(u.walletBalance)}</strong></td>
        </tr>
      `
      )
      .join("");
  }

  // 6. RENDER TARIF & PETUGAS
  function formatIsoTimeLabel(iso) {
    if (!iso) return "-";
    const d = new Date(iso);
    if (isNaN(d.getTime())) return String(iso);
    const months = ["Jan", "Feb", "Mar", "Apr", "Mei", "Jun", "Jul", "Agu", "Sep", "Okt", "Nov", "Des"];
    return `${d.getDate()} ${months[d.getMonth()]} • ${formatTimeDot(d)} WIB`;
  }

  function renderUserTimeMonitor() {
    const { tickets, settings } = getState();
    const tbody = document.getElementById("userTimeTableBody");
    const summaryEl = document.getElementById("userTimeSummaryCards");
    const pillEl = document.getElementById("userTimeSummaryPill");
    const logEl = document.getElementById("userExtensionLogList");
    if (!tbody) return;

    const activeTickets = tickets.filter((t) => t.isActive);
    const alertTickets = activeTickets.filter((t) => {
      const s = getTicketTimeInfo(t).timeState;
      return s === "expiring" || s === "expired";
    });
    const extendedTickets = tickets.filter((t) => Number(t.extendedMinutes || 0) > 0);

    if (pillEl) pillEl.textContent = `${activeTickets.length} Tiket Aktif`;
    if (summaryEl) {
      summaryEl.innerHTML = `
        <div class="kpi-card">
          <span class="kpi-label">Tiket Sedang Berjalan</span>
          <span class="kpi-value">${activeTickets.length}</span>
          <span class="kpi-sub">Batas awal ${settings.defaultDurationMinutes || 120} menit</span>
        </div>
        <div class="kpi-card">
          <span class="kpi-label">Mulai Expired / Akumulasi</span>
          <span class="kpi-value" style="color:${alertTickets.length ? "var(--danger-text)" : "inherit"}">${alertTickets.length}</span>
          <span class="kpi-sub">Peringatan ${settings.warningThresholdMinutes || 30} mnt • Akumulasi ${formatRupiah(settings.overtimeHourlyRate ?? 20000)}/jam</span>
        </div>
        <div class="kpi-card">
          <span class="kpi-label">User Extend Waktu</span>
          <span class="kpi-value">${extendedTickets.length}</span>
          <span class="kpi-sub">+${settings.extensionStepMinutes || 60} mnt / extend (${formatRupiah(settings.extensionFee ?? 15000)})</span>
        </div>
      `;
    }

    const filter = document.getElementById("filterUserTimeStatus")?.value || "active";
    const filtered = tickets.filter((t) => {
      const info = getTicketTimeInfo(t);
      if (filter === "active" && !t.isActive) return false;
      if (filter === "alert" && (!t.isActive || (info.timeState !== "expiring" && info.timeState !== "expired"))) {
        return false;
      }
      if (filter === "extended" && info.extendedMinutes <= 0) return false;
      if (globalSearchQuery) {
        const hay = `${t.ticketCode} ${t.userName} ${t.plateNumber} ${t.locationName}`.toLowerCase();
        if (!hay.includes(globalSearchQuery)) return false;
      }
      return true;
    });

    if (!filtered.length) {
      tbody.innerHTML = `<tr><td colspan="6" class="muted-text" style="text-align:center;padding:20px;">Tidak ada data waktu user yang sesuai filter.</td></tr>`;
    } else {
      tbody.innerHTML = filtered
        .map((t) => {
          const info = getTicketTimeInfo(t);
          const feeInfo = getTicketFeeBreakdown(t);
          const startLabel = formatTimeDot(new Date(t.parkingStartedAt));
          const extInfo =
            info.extendedMinutes > 0
              ? `<span class="badge badge-gold">+${info.extendedMinutes} mnt (${info.extensionCount}x • ${formatRupiah(feeInfo.extensionFeeTotal)})</span>
                 <div class="muted-text">Terakhir: ${escapeHtml(formatIsoTimeLabel(t.lastExtendedAt))}</div>`
              : `<span class="muted-text">Belum extend (Extend: ${formatRupiah(settings.extensionFee ?? 15000)})</span>`;

          return `
            <tr>
              <td>
                <strong>${escapeHtml(t.userName)}</strong>
                <div class="muted-text">${escapeHtml(t.ticketCode)} • ${escapeHtml(t.plateNumber)}</div>
              </td>
              <td>
                <div>Masuk: <strong>${startLabel} WIB</strong></div>
                <div class="muted-text">Batas ${info.totalAllowedMinutes} mnt (s.d. ${info.expiresTimeText} WIB)</div>
              </td>
              <td>
                <div class="stopwatch-pill" data-stopwatch-id="${t.id}">${formatStopwatch(getElapsedSeconds(t))}</div>
                <div class="status-total-fee" data-total-fee-id="${t.id}">Total Biaya: <strong>${formatRupiah(feeInfo.grandTotalWithExtension)}</strong></div>
              </td>
              <td>${extInfo}</td>
              <td><span class="badge ${info.badgeClass}" data-time-status-id="${t.id}">${escapeHtml(info.label)}</span></td>
              <td>
                <div class="action-group">
                  <button class="btn btn-subtle btn-sm" data-detail-ticket="${t.id}" type="button">Detail</button>
                </div>
              </td>
            </tr>
          `;
        })
        .join("");
    }

    if (logEl) {
      const logs = [];
      tickets.forEach((t) => {
        (t.extensionHistory || []).forEach((h) => {
          logs.push({
            ticketCode: t.ticketCode,
            userName: t.userName,
            plateNumber: t.plateNumber,
            addedMinutes: h.addedMinutes,
            fee: h.fee,
            at: h.at,
            source: h.source || "Aplikasi User",
          });
        });
      });
      logs.sort((a, b) => new Date(b.at).getTime() - new Date(a.at).getTime());

      logEl.innerHTML = logs.length
        ? logs
            .slice(0, 10)
            .map(
              (l) => `
              <div class="extension-log-item">
                <div>
                  <strong>${escapeHtml(l.userName)}</strong> (${escapeHtml(l.ticketCode)} • ${escapeHtml(l.plateNumber)})
                  <div class="muted-text">Sumber: ${escapeHtml(l.source)} • ${escapeHtml(formatIsoTimeLabel(l.at))}</div>
                </div>
                <div style="text-align:right">
                  <span class="badge badge-gold">+${l.addedMinutes} menit</span>
                  ${l.fee > 0 ? `<div class="muted-text">${formatRupiah(l.fee)}</div>` : ""}
                </div>
              </div>
            `
            )
            .join("")
        : `<p class="muted-text">Belum ada aktivitas tambah waktu dari user.</p>`;
    }
  }

  function renderSettings() {
    const { settings, officers } = getState();
    const valetEl = document.getElementById("inputValetFee");
    const hourlyEl = document.getElementById("inputHourlyRate");
    const defDurEl = document.getElementById("inputDefaultDurationMinutes");
    const warnEl = document.getElementById("inputWarningMinutes");
    const stepEl = document.getElementById("inputExtensionStepMinutes");
    const extFeeEl = document.getElementById("inputExtensionFee");
    const overtimeEl = document.getElementById("inputOvertimeHourlyRate");
    if (valetEl && document.activeElement !== valetEl) valetEl.value = settings.valetFee;
    if (hourlyEl && document.activeElement !== hourlyEl) hourlyEl.value = settings.hourlyRate;
    if (defDurEl && document.activeElement !== defDurEl) defDurEl.value = settings.defaultDurationMinutes || 120;
    if (warnEl && document.activeElement !== warnEl) warnEl.value = settings.warningThresholdMinutes || 30;
    if (stepEl && document.activeElement !== stepEl) stepEl.value = settings.extensionStepMinutes || 60;
    if (extFeeEl && document.activeElement !== extFeeEl) extFeeEl.value = settings.extensionFee ?? 15000;
    if (overtimeEl && document.activeElement !== overtimeEl) {
      overtimeEl.value = settings.overtimeHourlyRate ?? 20000;
    }

    document.getElementById("officersList").innerHTML = officers
      .map(
        (o) => `
        <div class="officer-item">
          <div>
            <strong>${escapeHtml(o.name)}</strong> <span class="badge badge-gold" style="margin-left:4px;">${escapeHtml(o.officerId || "PET-0810")}</span>
            <div class="muted-text">Penempatan: ${escapeHtml(o.mallName)} • ${escapeHtml(o.shift || "Shift 08.00–22.00 WIB")}</div>
            <div class="muted-text">Login: <strong>${escapeHtml(o.email || "-")}</strong> • Kode Shift: <strong>${escapeHtml(o.uniqueCode || "PV-7788")}</strong></div>
          </div>
          <button class="btn btn-danger btn-sm" data-delete-officer="${o.id}" data-officer-email="${escapeHtml(o.email || "")}" type="button">Hapus</button>
        </div>
      `
      )
      .join("");

    renderUserTimeMonitor();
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
    const state = getState();
    const ticket = state.tickets.find((t) => t.id === ticketId);
    if (!ticket) return;
    activeDetailTicketId = ticket.id;
    const info = getTicketTimeInfo(ticket);
    const stepMinutes = Number(state.settings.extensionStepMinutes || 30);

    const statusLower = String(ticket.statusText || "").toLowerCase();
    const currentStage = !ticket.isActive || statusLower.includes("selesai")
      ? 4
      : statusLower.includes("lobi") || statusLower.includes("jemput") || statusLower.includes("ambil")
      ? 3
      : info.timeState === "waiting" || statusLower.includes("menunggu") || statusLower.includes("drop")
      ? 1
      : 2;

    const stagePill = (stepNum, label) => {
      const cls =
        stepNum < currentStage
          ? "badge badge-green"
          : stepNum === currentStage
          ? "badge badge-gold"
          : "badge badge-muted";
      return `<span class="${cls}" style="padding:5px 10px;">${stepNum}. ${label}</span>`;
    };

    document.getElementById("detailTicketCode").textContent = ticket.ticketCode;
    document.getElementById("detailTicketSubtitle").textContent = `${ticket.locationName} • ${ticket.parkingArea}`;
    document.getElementById("detailModalBody").innerHTML = `
      <div class="detail-grid">
        <div class="detail-box">
          <small>Pelanggan &amp; Kendaraan</small>
          <strong>${escapeHtml(ticket.userName)}</strong>
          <div>${escapeHtml(ticket.vehicleName)} (${escapeHtml(ticket.plateNumber)})</div>
          <div class="muted-text">${escapeHtml(ticket.vehicleSpecs)}</div>
          <div class="muted-text">Petugas: <strong>${escapeHtml(ticket.valetOfficerName)}</strong></div>
        </div>
        <div class="detail-box">
          <small>Durasi, Batas Waktu &amp; Biaya Parkir</small>
          <div class="stopwatch-pill" data-stopwatch-id="${ticket.id}">${formatStopwatch(getElapsedSeconds(ticket))}</div>
          <div data-fee-id="${ticket.id}">${escapeHtml(formatTicketFeeLine(ticket))}</div>
          <div class="remaining-text ${remainingToneClass(info)}" data-remaining-id="${ticket.id}">${escapeHtml(formatRemainingText(ticket, info))}</div>
          <div class="muted-text">${info.timeState === "waiting" ? "Menunggu petugas memarkirkan kendaraan (timer belum berjalan)" : `Masuk ${formatTimeDot(new Date(ticket.parkingStartedAt))} WIB • Target selesai ${info.expiresTimeText} WIB`}</div>
          <div class="muted-text">Extend: ${formatRupiah(state.settings.extensionFee ?? 15000)} • Akumulasi lewat waktu: ${formatRupiah(state.settings.overtimeHourlyRate ?? 20000)}/jam</div>
          <div class="muted-text">Valet (${formatRupiah(ticket.valetFeeAmount)}) • ${escapeHtml(ticket.valetPaymentMethod)}</div>
        </div>
      </div>
      <div class="detail-box" style="margin-bottom:14px;">
        <small>Pemantauan Tahap Perjalanan &amp; Status Waktu (Read-Only)</small>
        <div class="action-group" style="margin-top:8px;flex-wrap:wrap;gap:6px;">
          ${stagePill(1, "Menunggu Parkir")}
          ${stagePill(2, "Terparkir Aman")}
          ${stagePill(3, "Menuju Lobi")}
          ${stagePill(4, "Selesai")}
          ${
            info.extendedMinutes > 0
              ? `<span class="badge badge-gold" style="padding:5px 10px;">Extend +${info.extendedMinutes} mnt (${info.extensionCount}x)</span>`
              : ""
          }
        </div>
        <div class="muted-text" style="margin-top:8px;">
          Mode pemantauan Admin: perubahan status kendaraan dilakukan oleh Petugas di lapangan dan perpanjangan waktu dilakukan oleh Pelanggan.
        </div>
      </div>
      ${
        ticket.extensionHistory && ticket.extensionHistory.length
          ? `
        <div style="margin-bottom:14px;">
          <strong>Riwayat Tambah Waktu (${ticket.extensionHistory.length}x • Total +${info.extendedMinutes} menit)</strong>
          <div class="journey-list">
            ${ticket.extensionHistory
              .map(
                (h) => `
              <div class="journey-step">
                <div>
                  <strong>+${h.addedMinutes} menit (${escapeHtml(h.source || "Aplikasi User")})</strong>
                  <div class="muted-text">${h.fee > 0 ? formatRupiah(h.fee) : "Perpanjangan waktu"}</div>
                </div>
                <strong>${escapeHtml(formatIsoTimeLabel(h.at))}</strong>
              </div>
            `
              )
              .join("")}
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

  async function extendTicketTime(ticketId) {
    const state = getState();
    const ticket = state.tickets.find((t) => t.id === ticketId);
    if (!ticket || !ticket.isActive) return;

    const addedMinutes = Math.max(5, Number(state.settings.extensionStepMinutes || 30));
    const fee = Math.max(0, Number(state.settings.extensionFee ?? 15000));
    const nowIso = new Date().toISOString();

    if (ticket.bookedDurationMinutes == null) {
      ticket.bookedDurationMinutes = Number(state.settings.defaultDurationMinutes || 120);
    }
    ticket.extendedMinutes = Number(ticket.extendedMinutes || 0) + addedMinutes;
    ticket.extensionCount = Number(ticket.extensionCount || 0) + 1;
    ticket.lastExtendedAt = nowIso;
    ticket.extensionHistory = Array.isArray(ticket.extensionHistory) ? ticket.extensionHistory : [];
    ticket.extensionHistory.push({
      addedMinutes,
      fee,
      at: nowIso,
      source: "Admin / Simulasi User",
    });

    const totalMinutes = ticket.bookedDurationMinutes + ticket.extendedMinutes;
    const expiresAtMs = ticket.parkingStartedAt + totalMinutes * 60 * 1000;
    ticket.expiresAtMs = expiresAtMs;
    const expiresAtIso = new Date(expiresAtMs).toISOString();

    lastAlertedTimeState[ticket.id] = getTicketTimeInfo(ticket).timeState;
    saveState(state);
    renderAll();
    if (activeDetailTicketId === ticket.id && !document.getElementById("detailModal")?.classList.contains("hidden")) {
      openTicketDetail(ticket.id);
    }

    const res = await extendTicketTimeRemote(ticket, expiresAtIso);
    showToast(
      res && res.ok === false
        ? `Extend ${ticket.userName} (+${addedMinutes} mnt • ${formatRupiah(fee)}) tersimpan lokal.`
        : `Extend waktu ${ticket.userName} (${ticket.ticketCode}) +${addedMinutes} menit (${formatRupiah(fee)}) berhasil.`
    );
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
    const feeInfo = getTicketFeeBreakdown(ticket);
    const hours = Math.max(1, Math.ceil(elapsed / 3600));
    const parkingFee = feeInfo.totalParkingFee;
    const timeNow = formatTimeDot();
    const overtimeNote =
      feeInfo.overtimeHours > 0
        ? ` + Akumulasi ${feeInfo.overtimeHours} jam (${formatRupiah(feeInfo.overtimeFee)})`
        : "";

    ticket.frozenElapsedSeconds = elapsed;
    ticket.isActive = false;
    ticket.statusText = "Selesai";
    ticket.journeySteps.push({
      title: "Selesai",
      subtitle: `Kendaraan diserahkan • Parkir ${feeInfo.baseHours} jam${overtimeNote} (${formatRupiah(parkingFee)}) lunas`,
      time: timeNow,
    });

    const newTrx = {
      id: `TRX-${Date.now().toString().slice(-8)}`,
      date: `Hari ini • ${timeNow}`,
      type: "Parkir gedung",
      subtitle: `${ticket.locationName} • ${ticket.plateNumber} (${hours} jam${overtimeNote})`,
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

    const extendBtn = e.target.closest("[data-extend-ticket]");
    if (extendBtn) return extendTicketTime(extendBtn.dataset.extendTicket);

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
      const email = delOfficerBtn.dataset.officerEmail || "";
      const state = getState();
      state.officers = state.officers.filter((o) => o.id !== id);
      saveState(state);
      deleteOfficerRemote(id, email);
      renderAll();
      showToast("Akun petugas berhasil dihapus.");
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

  document.getElementById("tariffForm")?.addEventListener("submit", async (e) => {
    e.preventDefault();
    const state = getState();
    state.settings.valetFee = Number(document.getElementById("inputValetFee").value);
    state.settings.hourlyRate = Number(document.getElementById("inputHourlyRate").value);
    state.settings.defaultDurationMinutes = Math.max(
      10,
      Number(document.getElementById("inputDefaultDurationMinutes")?.value || 120)
    );
    state.settings.warningThresholdMinutes = Math.max(
      1,
      Number(document.getElementById("inputWarningMinutes")?.value || 15)
    );
    state.settings.extensionStepMinutes = Math.max(
      5,
      Number(document.getElementById("inputExtensionStepMinutes")?.value || 30)
    );
    state.settings.extensionFee = Math.max(
      0,
      Number(document.getElementById("inputExtensionFee")?.value ?? 15000)
    );
    state.settings.overtimeHourlyRate = Math.max(
      0,
      Number(document.getElementById("inputOvertimeHourlyRate")?.value ?? 20000)
    );
    state.settings.pricingRuleV2 = true;
    saveState(state);
    renderAll();
    const res = await updateSettingsRemote(state.settings);
    showToast(
      res && res.partial
        ? "Tarif & batas waktu tersimpan lokal (jalankan supabase_schema.sql untuk kolom waktu di Supabase)."
        : "Tarif, batas waktu, & pengaturan tambah waktu berhasil disimpan."
    );
  });

  document.getElementById("officerForm")?.addEventListener("submit", async (e) => {
    e.preventDefault();
    const name = document.getElementById("newOfficerName").value.trim();
    const officerId = document.getElementById("newOfficerCodeId").value.trim().toUpperCase();
    const email = document.getElementById("newOfficerEmail").value.trim().toLowerCase();
    const mallName = document.getElementById("newOfficerMall").value;
    const password = document.getElementById("newOfficerPassword").value.trim();
    const uniqueCode = document.getElementById("newOfficerUniqueCode").value.trim().toUpperCase();

    if (!name || !officerId || !email || password.length < 6 || !uniqueCode) {
      showToast("Mohon lengkapi seluruh data akun petugas (kata sandi minimal 6 karakter).");
      return;
    }

    const state = getState();
    const officer = {
      id: `off-${Date.now()}`,
      name,
      officerId,
      email,
      mallName,
      password,
      uniqueCode,
      shift: "Shift 08.00–22.00 WIB",
    };
    state.officers.push(officer);
    saveState(state);
    await addOfficerRemote(officer);
    e.target.reset();
    renderAll();
    showToast(`Akun petugas ${name} (${email} • ${uniqueCode}) siap digunakan login di Aplikasi Petugas.`);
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
      const info = getTicketTimeInfo(t);
      const feeInfo = getTicketFeeBreakdown(t);

      document.querySelectorAll(`[data-stopwatch-id="${t.id}"]`).forEach((el) => {
        el.textContent = formatStopwatch(secs);
      });
      document.querySelectorAll(`[data-fee-id="${t.id}"]`).forEach((el) => {
        el.textContent = formatTicketFeeLine(t);
      });
      document.querySelectorAll(`[data-total-fee-id="${t.id}"]`).forEach((el) => {
        el.innerHTML = `Total Biaya: <strong>${formatRupiah(feeInfo.grandTotalWithExtension)}</strong>`;
      });
      document.querySelectorAll(`[data-time-badge-id="${t.id}"]`).forEach((el) => {
        if (info.alertText) {
          el.className = `badge time-alert-badge ${info.badgeClass}`;
          el.textContent = info.alertText;
        } else {
          el.className = "badge time-alert-badge hidden";
          el.textContent = "";
        }
      });
      document.querySelectorAll(`[data-ext-badge-id="${t.id}"]`).forEach((el) => {
        if (info.extendedMinutes > 0) {
          el.className = "badge badge-gold time-ext-pill";
          el.textContent = `+${info.extendedMinutes} mnt`;
        } else {
          el.className = "badge badge-gold time-ext-pill hidden";
        }
      });
      document.querySelectorAll(`[data-remaining-id="${t.id}"]`).forEach((el) => {
        const tone = remainingToneClass(info);
        el.className = tone ? `remaining-text ${tone}` : "remaining-text";
        el.textContent = formatRemainingText(t, info);
      });
      document.querySelectorAll(`[data-time-status-id="${t.id}"]`).forEach((el) => {
        el.className = `badge ${info.badgeClass}`;
        el.textContent = info.label;
      });

      const prevState = lastAlertedTimeState[t.id];
      if (prevState && prevState !== info.timeState) {
        if (info.timeState === "expiring") {
          showToast(`Peringatan: Waktu parkir ${t.userName} (${t.ticketCode}) mulai expired!`);
        } else if (info.timeState === "expired") {
          showToast(`Habis Waktu: Parkir ${t.userName} (${t.ticketCode}) telah melewati batas waktu!`);
        }
      }
      lastAlertedTimeState[t.id] = info.timeState;
    });
  }

  onTimeEvent((evt) => {
    if (evt?.type === "extended" && evt.ticket) {
      showToast(
        `User ${evt.ticket.userName} (${evt.ticket.ticketCode}) menambah waktu +${evt.addedMinutes} menit!`
      );
    }
  });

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
