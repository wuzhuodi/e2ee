(() => {
  const REPO = "wuzhuodi/qivern";
  const RELEASE_FALLBACK = `https://github.com/${REPO}/releases/latest`;

  // 1. Theme toggle (gracefully degrade when localStorage is blocked in sandboxed WebViews)
  const root = document.documentElement;
  const themeBtn = document.getElementById("theme-toggle");
  const brandLogo = document.getElementById("brand-logo");
  const readSavedTheme = () => {
    try {
      return window.localStorage.getItem("e2ee-site-theme");
    } catch (_) {
      return null;
    }
  };
  const writeSavedTheme = (mode) => {
    try {
      window.localStorage.setItem("e2ee-site-theme", mode);
    } catch (_) {
      // Storage unavailable; keep theme state in memory/DOM only.
    }
  };
  const savedTheme = readSavedTheme();
  const preferred =
    typeof window.matchMedia === "function" &&
    window.matchMedia("(prefers-color-scheme: light)").matches
      ? "light"
      : "dark";
  const setTheme = (mode) => {
    root.setAttribute("data-theme", mode);
    writeSavedTheme(mode);
    if (brandLogo) {
      brandLogo.src = mode === "light" ? "./logo-light.png" : "./logo-dark.png";
    }
    if (themeBtn) {
      themeBtn.setAttribute("aria-label", mode === "light" ? "切换到深色模式" : "切换到浅色模式");
      themeBtn.innerHTML = mode === "light"
        ? '<svg width="18" height="18" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2"><path d="M21 12.79A9 9 0 1 1 11.21 3 7 7 0 0 0 21 12.79z"/></svg>'
        : '<svg width="18" height="18" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2"><circle cx="12" cy="12" r="5"/><line x1="12" y1="1" x2="12" y2="3"/><line x1="12" y1="21" x2="12" y2="23"/><line x1="4.22" y1="4.22" x2="5.64" y2="5.64"/><line x1="18.36" y1="18.36" x2="19.78" y2="19.78"/><line x1="1" y1="12" x2="3" y2="12"/><line x1="21" y1="12" x2="23" y2="12"/><line x1="4.22" y1="19.78" x2="5.64" y2="18.36"/><line x1="18.36" y1="5.64" x2="19.78" y2="4.22"/></svg>';
    }
  };
  setTheme(savedTheme || preferred);
  if (themeBtn) {
    themeBtn.addEventListener("click", () => {
      setTheme(root.getAttribute("data-theme") === "light" ? "dark" : "light");
    });
  }

  // 2. Interactive plaintext vs server ciphertext preview
  const modeButtons = document.querySelectorAll("[data-preview-mode]");
  const plainNodes = document.querySelectorAll("[data-plain]");
  const cipherNodes = document.querySelectorAll("[data-cipher]");
  const footerNote = document.getElementById("preview-footer-note");

  modeButtons.forEach((btn) => {
    btn.addEventListener("click", () => {
      const mode = btn.getAttribute("data-preview-mode");
      modeButtons.forEach((b) => b.classList.toggle("active", b === btn));
      const isCipher = mode === "cipher";
      plainNodes.forEach((n) => (n.hidden = isCipher));
      cipherNodes.forEach((n) => (n.hidden = !isCipher));
      if (footerNote) {
        footerNote.innerHTML = isCipher
          ? '服务端视角：仅见 <code>Signal Ciphertext</code>，送达 ACK 后立即删除'
          : '客户端视角：本地 <code>Argon2id + AES-256-GCM-SIV</code> 加密存储';
      }
    });
  });

  // 3. Deploy & guide tabs
  const tabBtns = document.querySelectorAll("[data-tab-target]");
  const tabPanels = document.querySelectorAll("[data-tab-panel]");
  tabBtns.forEach((btn) => {
    btn.addEventListener("click", () => {
      const target = btn.getAttribute("data-tab-target");
      tabBtns.forEach((b) => b.classList.toggle("active", b === btn));
      tabPanels.forEach((p) => {
        p.classList.toggle("active", p.getAttribute("data-tab-panel") === target);
      });
    });
  });

  // 4. Copy code buttons
  document.querySelectorAll(".copy-btn").forEach((btn) => {
    btn.addEventListener("click", async () => {
      const code = btn.parentElement?.querySelector("code")?.textContent || "";
      try {
        await navigator.clipboard.writeText(code.trim());
        const old = btn.textContent;
        btn.textContent = "已复制";
        setTimeout(() => (btn.textContent = old), 1600);
      } catch {
        btn.textContent = "复制失败";
        setTimeout(() => (btn.textContent = "复制"), 1600);
      }
    });
  });

  // 5. Fetch latest GitHub Release dynamically (graceful fallback)
  const formatSize = (bytes) => {
    if (!bytes || Number.isNaN(bytes)) return "";
    const mb = bytes / (1024 * 1024);
    return `${mb.toFixed(1)} MB`;
  };

  async function hydrateLatestRelease() {
    const dateEl = document.getElementById("release-date");
    try {
      const res = await fetch(`https://api.github.com/repos/${REPO}/releases/latest`, {
        headers: { Accept: "application/vnd.github+json" },
      });
      if (!res.ok) return;
      const data = await res.json();
      if (!data) return;
      const versionEl = document.getElementById("release-version");
      if (versionEl && data.tag_name) versionEl.textContent = `最新正式版 ${data.tag_name}`;

      if (dateEl && data.published_at) {
        const d = new Date(data.published_at);
        if (!Number.isNaN(d.getTime())) {
          dateEl.textContent = `发布于 ${d.getFullYear()}-${String(d.getMonth() + 1).padStart(2, "0")}-${String(d.getDate()).padStart(2, "0")}`;
        }
      }

      const assets = Array.isArray(data.assets) ? data.assets : [];
      const shaAsset = assets.find((a) => a.name === "SHA256SUMS.txt");
      const shaLink = document.getElementById("sha256-link");
      if (shaLink) {
        shaLink.href = shaAsset ? shaAsset.browser_download_url : (data.html_url || RELEASE_FALLBACK);
      }
      document.querySelectorAll("[data-asset-name]").forEach((el) => {
        const expected = el.getAttribute("data-asset-name");
        const fallback = el.getAttribute("data-asset-fallback");
        const match = assets.find((a) => a.name === expected) || (fallback ? assets.find((a) => a.name === fallback) : null);
        const link = el.matches("a.dl-link") ? el : el.querySelector("a.dl-link");
        const sizeEl = el.matches("a.dl-link")
          ? document.querySelector(`[data-asset-meta="${expected}"]`)
          : el.querySelector(".dl-size");
        if (match && link) {
          link.href = match.browser_download_url;
          if (sizeEl) {
            const labelPrefix =
              sizeEl.textContent && sizeEl.textContent.includes("：")
                ? `${sizeEl.textContent.split("：")[0]}：`
                : "";
            sizeEl.textContent = `${labelPrefix}${match.name} · ${formatSize(match.size)}`;
          }
        } else if (link) {
          link.href = data.html_url || RELEASE_FALLBACK;
        }
      });
    } catch {
      // Offline or rate-limited: static fallback links remain functional.
    }
  }

  hydrateLatestRelease();
})();
