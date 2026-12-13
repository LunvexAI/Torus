(() => {
  "use strict";

  const $ = (s, c = document) => c.querySelector(s);
  const $$ = (s, c = document) => Array.from(c.querySelectorAll(s));

  let themeMode = localStorage.getItem("torusThemeMode") || "system";
  let lang = localStorage.getItem("torusLang");
  if (!lang) {
    lang = (navigator.language || "en").toLowerCase().startsWith("zh") ? "zh" : "en";
  }

  const I18N_SHARED = {
    zh: {
      "nav.home": "首页",
      "nav.privacy": "隐私政策",
      "nav.terms": "服务条款",
      "nav.license": "开源协议",
      "theme.system": "自动",
      "theme.light": "浅色",
      "theme.dark": "深色",
      "legal.backHome": "返回首页",
      "footer.note": "Torus 完全在本地 Mac 运行，不收集任何使用统计、硬件序列号或剪贴板内容。",
      "footer.guide": "安装指南",
      "footer.privacy": "隐私政策",
      "footer.terms": "服务条款",
      "footer.license": "开源协议 (Apache 2.0)"
    },
    en: {
      "nav.home": "Home",
      "nav.privacy": "Privacy Policy",
      "nav.terms": "Terms",
      "nav.license": "License",
      "theme.system": "Auto",
      "theme.light": "Light",
      "theme.dark": "Dark",
      "legal.backHome": "Back to Home",
      "footer.note": "Torus runs 100% locally on your Mac and collects zero analytics, hardware serials, or clipboard data.",
      "footer.guide": "Install Guide",
      "footer.privacy": "Privacy Policy",
      "footer.terms": "Terms",
      "footer.license": "Apache-2.0 License"
    }
  };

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

    applyTheme(themeMode);
    applyLanguage(lang);
  });
})();
