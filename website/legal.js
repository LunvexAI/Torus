(() => {
  "use strict";

  const $ = (s, c = document) => c.querySelector(s);
  const $$ = (s, c = document) => Array.from(c.querySelectorAll(s));

  let themeMode = localStorage.getItem("torusThemeMode") || "system";
  let lang = localStorage.getItem("torusLang");
  if (!lang) {
    lang = (navigator.language || "en").toLowerCase().startsWith("zh") ? "zh" : "en";
  }
  let currentClFilter = "all";

  const I18N_SHARED = {
    zh: {
      "nav.home": "首页",
      "nav.docs": "文档",
      "nav.changelog": "更新日志",
      "nav.privacy": "隐私政策",
      "nav.terms": "服务条款",
      "nav.license": "开源协议",
      "theme.system": "自动",
      "theme.light": "浅色",
      "theme.dark": "深色",
      "legal.backHome": "返回首页",
      "common.copy": "复制",
      "common.copied": "已复制",
      "docs.searchPlaceholder": "搜索文档（如 DDC、SMC、JSON、Gatekeeper）...",
      "docs.tocTitle": "文档目录",
      "docs.empty": "未找到匹配的文档章节，请尝试其他关键词。",
      "cl.filterAll": "全部更新",
      "cl.filterUi": "视觉与交互",
      "cl.filterHw": "硬件与性能",
      "cl.filterWorkflow": "效率与生态",
      "cl.filterFix": "修复与优化",
      "cl.syncing": "正在同步 GitHub Releases...",
      "cl.synced": "已同步 GitHub Releases · 最新正式版：{ver}",
      "cl.syncFallback": "参考版本：v1.1.0（GitHub Releases）",
      "footer.note": "Torus 完全在本地 Mac 运行，不收集任何使用统计、硬件序列号或剪贴板内容。Torus 为独立开源项目，与 Apple Inc. 不存在隶属、赞助或官方合作关系。",
      "footer.docs": "文档",
      "footer.changelog": "更新日志",
      "footer.guide": "安装指南",
      "footer.privacy": "隐私政策",
      "footer.terms": "服务条款",
      "footer.license": "开源协议 (Apache 2.0)",
    },
    en: {
      "nav.home": "Home",
      "nav.docs": "Docs",
      "nav.changelog": "Changelog",
      "nav.privacy": "Privacy Policy",
      "nav.terms": "Terms",
      "nav.license": "License",
      "theme.system": "Auto",
      "theme.light": "Light",
      "theme.dark": "Dark",
      "legal.backHome": "Back to Home",
      "common.copy": "Copy",
      "common.copied": "Copied",
      "docs.searchPlaceholder": "Search docs (DDC, SMC, JSON, Gatekeeper)...",
      "docs.tocTitle": "Contents",
      "docs.empty": "No matching documentation sections found.",
      "cl.filterAll": "All Changes",
      "cl.filterUi": "UI & Design",
      "cl.filterHw": "Hardware & Vitals",
      "cl.filterWorkflow": "Workflow & Ecosystem",
      "cl.filterFix": "Fixes & Polish",
      "cl.syncing": "Syncing with GitHub Releases...",
      "cl.synced": "Synced with GitHub Releases · Latest: {ver}",
      "cl.syncFallback": "Reference release: v1.1.0 on GitHub",
      "footer.note": "Torus runs 100% locally on your Mac and collects zero analytics, hardware serials, or clipboard data. Torus is an independent open-source project and is not affiliated with, endorsed by, or sponsored by Apple Inc.",
      "footer.docs": "Docs",
      "footer.changelog": "Changelog",
      "footer.guide": "Install Guide",
      "footer.privacy": "Privacy Policy",
      "footer.terms": "Terms",
      "footer.license": "Apache-2.0 License",
    },
  };

  function tr(key, vars = {}) {
    const dict = I18N_SHARED[lang] || I18N_SHARED.zh;
    let str = dict[key] ?? I18N_SHARED.zh[key] ?? key;
    for (const [k, v] of Object.entries(vars)) {
      str = str.replaceAll(`{${k}}`, String(v));
    }
    return str;
  }

  function applyTheme(mode) {
    themeMode = mode === "light" || mode === "dark" ? mode : "system";
    localStorage.setItem("torusThemeMode", themeMode);
    const sysDark = window.matchMedia && window.matchMedia("(prefers-color-scheme: dark)").matches;
    const resolved = themeMode === "system" ? (sysDark ? "dark" : "light") : themeMode;
    document.documentElement.dataset.themeMode = themeMode;
    document.documentElement.dataset.theme = resolved;
    $$("[data-theme-mode]").forEach((b) => {
      b.classList.toggle("active", b.dataset.themeMode === themeMode);
    });
  }

  function filterDocsSections() {
    const input = $("#docs-search-input");
    if (!input) return;
    const q = (input.value || "").trim().toLowerCase();
    const activeContainer = lang === "zh" ? $(".lang-zh") : $(".lang-en");
    if (!activeContainer) return;

    let visibleCount = 0;
    $$(".doc-section", activeContainer).forEach((sec) => {
      const hit = !q || sec.textContent.toLowerCase().includes(q);
      sec.hidden = !hit;
      if (hit) visibleCount++;
    });

    const emptyTip = $("#docs-empty-tip");
    if (emptyTip) emptyTip.hidden = visibleCount > 0;
  }

  function filterChangelogEntries() {
    const activeContainer = lang === "zh" ? $(".lang-zh") : $(".lang-en");
    if (!activeContainer) return;
    $$(".cl-group", activeContainer).forEach((group) => {
      let groupVisible = 0;
      $$("[data-cl-tags]", group).forEach((item) => {
        const tags = (item.dataset.clTags || "").split(",").map((s) => s.trim());
        const show = currentClFilter === "all" || tags.includes(currentClFilter);
        item.hidden = !show;
        if (show) groupVisible++;
      });
      group.hidden = groupVisible === 0;
    });
  }

  let latestReleaseTag = null;
  function updateReleaseStatusText() {
    const badge = $("#cl-live-release-status");
    if (!badge) return;
    if (latestReleaseTag) {
      badge.textContent = tr("cl.synced", { ver: latestReleaseTag });
    } else {
      badge.textContent = tr("cl.syncFallback");
    }
  }

  async function checkGitHubReleases() {
    const badge = $("#cl-live-release-status");
    if (!badge) return;
    badge.textContent = tr("cl.syncing");
    try {
      const resp = await fetch("https://api.github.com/repos/LunvexAI/Torus/releases?per_page=5", {
        headers: { Accept: "application/vnd.github+json" },
      });
      if (!resp.ok) {
        updateReleaseStatusText();
        return;
      }
      const list = await resp.json();
      if (Array.isArray(list) && list.length > 0 && list[0].tag_name) {
        latestReleaseTag = list[0].tag_name;
        const dmgAsset = (list[0].assets || []).find((a) => a.name && a.name.endsWith(".dmg"));
        const dlBtn = $("#cl-latest-dmg-link");
        if (dlBtn && dmgAsset && dmgAsset.browser_download_url) {
          dlBtn.href = dmgAsset.browser_download_url;
        }
      }
    } catch (_) {}
    updateReleaseStatusText();
  }

  function applyLanguage(nextLang) {
    lang = nextLang === "en" ? "en" : "zh";
    localStorage.setItem("torusLang", lang);
    document.documentElement.dataset.lang = lang;
    document.documentElement.lang = lang === "zh" ? "zh-CN" : "en";

    $$("[data-set-lang]").forEach((b) => {
      b.classList.toggle("active", b.dataset.setLang === lang);
    });

    const dict = I18N_SHARED[lang] || I18N_SHARED.zh;
    $$("[data-i18n]").forEach((el) => {
      const k = el.dataset.i18n;
      if (k in dict) el.textContent = dict[k];
    });
    $$("[data-i18n-placeholder]").forEach((el) => {
      const k = el.dataset.i18nPlaceholder;
      if (k in dict) el.placeholder = dict[k];
    });

    $$(".lang-zh").forEach((el) => {
      el.hidden = lang !== "zh";
    });
    $$(".lang-en").forEach((el) => {
      el.hidden = lang !== "en";
    });

    const body = document.body;
    if (body) {
      const title = lang === "zh" ? body.dataset.titleZh : body.dataset.titleEn;
      if (title) document.title = title;
    }

    const guideLink = $("#footer-guide-link");
    if (guideLink) {
      guideLink.href =
        lang === "zh"
          ? "https://github.com/LunvexAI/Torus/blob/main/docs/zh-Hans/INSTALL_GUIDE.md"
          : "https://github.com/LunvexAI/Torus/blob/main/docs/INSTALL_GUIDE.md";
    }

    filterDocsSections();
    filterChangelogEntries();
    updateReleaseStatusText();
  }

  document.addEventListener("DOMContentLoaded", () => {
    $$("[data-theme-mode]").forEach((b) => {
      b.addEventListener("click", () => applyTheme(b.dataset.themeMode));
    });
    $$("[data-set-lang]").forEach((b) => {
      b.addEventListener("click", () => applyLanguage(b.dataset.setLang));
    });
    if (window.matchMedia) {
      const mq = window.matchMedia("(prefers-color-scheme: dark)");
      const onChange = () => {
        if (themeMode === "system") applyTheme("system");
      };
      if (mq.addEventListener) mq.addEventListener("change", onChange);
      else if (mq.addListener) mq.addListener(onChange);
    }

    const docsInput = $("#docs-search-input");
    if (docsInput) {
      docsInput.addEventListener("input", filterDocsSections);
    }

    const clFilterBar = $("#cl-filter-bar");
    if (clFilterBar) {
      clFilterBar.addEventListener("click", (e) => {
        const btn = e.target.closest("[data-cl-cat]");
        if (!btn) return;
        currentClFilter = btn.dataset.clCat;
        $$("[data-cl-cat]", clFilterBar).forEach((b) => b.classList.toggle("active", b === btn));
        filterChangelogEntries();
      });
    }

    document.addEventListener("click", async (e) => {
      const btn = e.target.closest("[data-copy-target]");
      if (!btn) return;
      const target = document.getElementById(btn.dataset.copyTarget);
      if (!target) return;
      try {
        await navigator.clipboard.writeText(target.textContent);
        btn.textContent = tr("common.copied");
        setTimeout(() => {
          btn.textContent = tr("common.copy");
        }, 1600);
      } catch (_) {}
    });

    applyTheme(themeMode);
    applyLanguage(lang);
    checkGitHubReleases();
  });
})();
