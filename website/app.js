/* Torus 官网 1:1 交互引擎：精确移植 Swift 源码对称几何、13 胶囊、Dock 蓝底、11 模块、5 钻取页、剪贴板与贴图 */
(() => {
  "use strict";

  /* ==================== 1. 精确对称 SVG 几何引擎（与 Swift 120×120 源码 1:1 同构） ==================== */
  function deg2rad(deg) {
    return (deg * Math.PI) / 180;
  }

  function svgArcPath(cx, cy, r, startDeg, endDeg) {
    const a0 = deg2rad(startDeg);
    const a1 = deg2rad(endDeg);
    const x0 = cx + r * Math.cos(a0);
    const y0 = cy + r * Math.sin(a0);
    const x1 = cx + r * Math.cos(a1);
    const y1 = cy + r * Math.sin(a1);
    const sweep = endDeg - startDeg;
    const largeArc = Math.abs(sweep) > 180 ? 1 : 0;
    const sweepFlag = sweep >= 0 ? 1 : 0;
    return `M ${x0.toFixed(3)} ${y0.toFixed(3)} A ${r} ${r} 0 ${largeArc} ${sweepFlag} ${x1.toFixed(3)} ${y1.toFixed(3)}`;
  }

  // 构建 OmniWidgetRenderer+PrimaryStyles.swift 第 140-214 行的左括弧分段路径，并对 x=60 做严格镜像生成右括弧
  function buildSquircleBracketPaths(fromFrac, toFrac, left = 9, right = 111, top = 12, bottom = 108, r = 14.5, halfGap = 28) {
    const f0 = Math.max(0, Math.min(1, fromFrac));
    const f1 = Math.max(f0, Math.min(1, toFrac));
    if (f1 - f0 <= 0.0005) return { leftD: "", rightD: "", endpoints: null };

    const leftSegs = [
      { kind: "line", x0: 60 - halfGap, y0: bottom, x1: left + r, y1: bottom, len: (60 - halfGap) - (left + r) },
      { kind: "arc", cx: left + r, cy: bottom - r, r, a0: 90, a1: 180, len: (Math.PI / 2) * r },
      { kind: "line", x0: left, y0: bottom - r, x1: left, y1: top + r, len: (bottom - r) - (top + r) },
      { kind: "arc", cx: left + r, cy: top + r, r, a0: 180, a1: 270, len: (Math.PI / 2) * r },
      { kind: "line", x0: left + r, y0: top, x1: 60 - halfGap, y1: top, len: (60 - halfGap) - (left + r) },
    ];
    const totalLen = leftSegs.reduce((s, seg) => s + seg.len, 0);
    const tStart = f0 * totalLen;
    const tEnd = f1 * totalLen;

    const leftParts = [];
    const rightParts = [];
    let acc = 0;
    let firstPt = null;
    let lastPt = null;

    for (const seg of leftSegs) {
      const segEnd = acc + seg.len;
      if (seg.len > 0 && segEnd > tStart && acc < tEnd) {
        const u0 = Math.max(0, (tStart - acc) / seg.len);
        const u1 = Math.min(1, (tEnd - acc) / seg.len);
        if (seg.kind === "line") {
          const lx0 = seg.x0 + (seg.x1 - seg.x0) * u0;
          const ly0 = seg.y0 + (seg.y1 - seg.y0) * u0;
          const lx1 = seg.x0 + (seg.x1 - seg.x0) * u1;
          const ly1 = seg.y0 + (seg.y1 - seg.y0) * u1;
          if (!firstPt) firstPt = { x: lx0, y: ly0 };
          lastPt = { x: lx1, y: ly1 };
          leftParts.push(`M ${lx0.toFixed(3)} ${ly0.toFixed(3)} L ${lx1.toFixed(3)} ${ly1.toFixed(3)}`);
          rightParts.push(`M ${(120 - lx0).toFixed(3)} ${ly0.toFixed(3)} L ${(120 - lx1).toFixed(3)} ${ly1.toFixed(3)}`);
        } else {
          const d0 = seg.a0 + (seg.a1 - seg.a0) * u0;
          const d1 = seg.a0 + (seg.a1 - seg.a0) * u1;
          const lx0 = seg.cx + seg.r * Math.cos(deg2rad(d0));
          const ly0 = seg.cy + seg.r * Math.sin(deg2rad(d0));
          const lx1 = seg.cx + seg.r * Math.cos(deg2rad(d1));
          const ly1 = seg.cy + seg.r * Math.sin(deg2rad(d1));
          if (!firstPt) firstPt = { x: lx0, y: ly0 };
          lastPt = { x: lx1, y: ly1 };
          leftParts.push(`M ${lx0.toFixed(3)} ${ly0.toFixed(3)} A ${seg.r} ${seg.r} 0 0 1 ${lx1.toFixed(3)} ${ly1.toFixed(3)}`);
          rightParts.push(`M ${(120 - lx0).toFixed(3)} ${ly0.toFixed(3)} A ${seg.r} ${seg.r} 0 0 0 ${(120 - lx1).toFixed(3)} ${ly1.toFixed(3)}`);
        }
      }
      acc = segEnd;
    }

    return {
      leftD: leftParts.join(" "),
      rightD: rightParts.join(" "),
      endpoints: { leftStart: firstPt, leftEnd: lastPt },
    };
  }

  function buildClassicRingArcs(progress, hasTopGap) {
    const startDeg = 145;
    const sweepDeg = 250;
    const r = 50.5;
    const trackLeft = hasTopGap ? svgArcPath(60, 60, r, startDeg, startDeg + sweepDeg * 0.3775) : svgArcPath(60, 60, r, startDeg, startDeg + sweepDeg);
    const trackRight = hasTopGap ? svgArcPath(60, 60, r, startDeg + sweepDeg * 0.6225, startDeg + sweepDeg) : "";

    const p = Math.max(0.02, Math.min(1, progress));
    if (!hasTopGap) {
      const f0 = 0.5 * (1 - p);
      const f1 = 0.5 * (1 + p);
      return {
        trackD: trackLeft,
        progLeftD: svgArcPath(60, 60, r, startDeg + sweepDeg * f0, startDeg + sweepDeg * f1),
        progRightD: "",
      };
    }

    // 顶部豁口左右各自从中心向两端镜像扩展 (OmniStatusIconGeometry.splitTopGapProgressPath)
    const gapStart = 0.3775;
    const gapEnd = 0.6225;
    const lMid = gapStart * 0.5;
    const lHalf = lMid * p;
    const rMid = (gapEnd + 1) * 0.5;
    const rHalf = (1 - gapEnd) * 0.5 * p;

    return {
      trackD: `${trackLeft} ${trackRight}`,
      progLeftD: svgArcPath(60, 60, r, startDeg + sweepDeg * (lMid - lHalf), startDeg + sweepDeg * (lMid + lHalf)),
      progRightD: svgArcPath(60, 60, r, startDeg + sweepDeg * (rMid - rHalf), startDeg + sweepDeg * (rMid + rHalf)),
    };
  }

  function renderPrimaryIconFromParams({
    sizePx = 18,
    style = "prismCapsule",
    battery = 85,
    powerSource = "charging", // "charging" | "pluggedIn" | "battery"
    charging = null,
    awake = false,
    lowPower = false,
    volume = 45,
    muted = false,
    bottomStyle = "dots",
    centerMode = "wifi",
    capsLock = false,
    ink = "#1D1D1F",
    accentInk = "#0A84FF",
  }) {
    const resolvedSource = charging === true ? "charging" : charging === false && powerSource === "charging" ? "battery" : powerSource;
    const isCharging = resolvedSource === "charging";
    const isPluggedIn = resolvedSource === "pluggedIn";
    const outerColor = awake
      ? "#FF9F0A"
      : isCharging
      ? "#30D158"
      : battery <= 20
      ? "#FF453A"
      : lowPower
      ? "#FFD60A"
      : isPluggedIn
      ? "#32ADE6"
      : ink;
    const isBt = centerMode === "bluetooth";
    const volColor = muted ? "#EF4444" : isBt ? accentInk : ink;
    const volFrac = muted ? 0 : Math.max(0, Math.min(1, volume / 100));
    const battFrac = Math.max(0.05, Math.min(1, battery / 100));
    const filledDots = muted ? 0 : Math.min(4, Math.max(0, Math.round(volFrac * 4)));

    // 中心符号：严格对齐 OmniWidgetRenderer.swift 第 337-357 行 (outer center = (60, 79.5), r=37.5 / 24.0, dot=(60, 74.5))
    let centerSvg = "";
    if (isBt) {
      centerSvg = `<g transform="translate(60,60) scale(2.1)"><path d="M-3.5 -6 L4 1.5 L0 5.5 L0 -8.5 L4 -4.5 L-3.5 3" fill="none" stroke="${accentInk}" stroke-width="2.4" stroke-linecap="round" stroke-linejoin="round"/></g>`;
    } else if (centerMode === "input" || capsLock) {
      const ch = capsLock ? "A" : "简";
      centerSvg = `<text x="60" y="72" text-anchor="middle" font-size="34" font-weight="800" fill="${ink}">${ch}</text>`;
    } else {
      centerSvg = `
        <path d="${svgArcPath(60, 79.5, 37.5, 225, 315)}" fill="none" stroke="${ink}" stroke-width="7.4" stroke-linecap="round"/>
        <path d="${svgArcPath(60, 79.5, 24.0, 225, 315)}" fill="none" stroke="${ink}" stroke-width="7.4" stroke-linecap="round"/>
        <circle cx="60" cy="74.5" r="5.4" fill="${ink}"/>`;
    }

    // 顶部豁口充电闪电与插头：严格移植 OmniWidgetRenderer.swift 第 252-335 行原始矢量与变换居中
    const boltScale = style === "classicRing" ? 1.48 : 1.48 * 0.9;
    const boltTargetY = style === "classicRing" ? 16.5 : 14.5;
    const boltTx = 60 - 59.45 * boltScale;
    const boltTy = boltTargetY - 11.98 * boltScale;
    const rawBoltD =
      "M 62.1 2.2 Q 62.8 2.5 62.6 3.3 L 61.2 7.8 H 65.9 Q 66.9 7.8 67.3 8.6 Q 67.6 9.3 67.0 10.0 L 57.0 21.3 Q 56.4 22.0 55.6 21.6 Q 55.0 21.3 55.3 20.5 L 57.4 14.1 H 52.9 Q 52.0 14.1 51.6 13.3 Q 51.3 12.6 51.9 12.0 L 61.1 2.7 Q 61.6 2.1 62.1 2.2 Z";

    const plugScale = 0.78;
    const plugTx = 60 * (1 - plugScale);
    const plugTy = 14.5 - 16.0 * plugScale;
    const rawPlugMarkup = `
      <rect x="42.5" y="13.2" width="9" height="5.6" rx="2.8" fill="${ink}"/>
      <path d="M 59.5 5.0 H 65.5 Q 67.5 5.0 67.5 7.0 V 25.0 Q 67.5 27.0 65.5 27.0 H 59.5 A 11.0 11.0 0 0 1 59.5 5.0 Z" fill="${ink}"/>
      <rect x="66.0" y="8.5" width="11.5" height="4.4" rx="2.2" fill="${ink}"/>
      <rect x="66.0" y="19.1" width="11.5" height="4.4" rx="2.2" fill="${ink}"/>`;

    const topGapSvg = isCharging
      ? `<g transform="translate(${boltTx.toFixed(2)},${boltTy.toFixed(2)}) scale(${boltScale.toFixed(3)})"><path d="${rawBoltD}" fill="${ink}"/></g>`
      : isPluggedIn
      ? `<g transform="translate(${plugTx.toFixed(2)},${plugTy.toFixed(2)}) scale(${plugScale})">${rawPlugMarkup}</g>`
      : "";

    if (style === "splitTorus") {
      // OmniWidgetRenderer+PrimaryStyles.swift 第 467-566 行精确对称双半弧
      const r = 48.0;
      const lw = 8.6;
      const trackL = svgArcPath(60, 60, r, 128, 232);
      const trackR = svgArcPath(60, 60, r, -52, 52);
      const dL = 52 * battFrac;
      const progL = svgArcPath(60, 60, r, 180 - dL, 180 + dL);
      const dR = 52 * Math.max(0, volFrac);
      const progR = volFrac > 0.005 ? svgArcPath(60, 60, r, -dR, dR) : "";
      const pivotColor = muted ? "#EF4444" : awake ? "#FF9F0A" : isCharging ? "#30D158" : isBt ? accentInk : ink;
      return `<svg viewBox="0 0 120 120" width="${sizePx}" height="${sizePx}" aria-hidden="true">
        <path d="${trackL}" fill="none" stroke="${ink}" stroke-opacity="0.32" stroke-width="${lw}" stroke-linecap="round"/>
        <path d="${trackR}" fill="none" stroke="${ink}" stroke-opacity="0.32" stroke-width="${lw}" stroke-linecap="round"/>
        <path d="${progL}" fill="none" stroke="${outerColor}" stroke-width="${lw}" stroke-linecap="round"/>
        ${progR ? `<path d="${progR}" fill="none" stroke="${volColor}" stroke-width="${lw}" stroke-linecap="round"/>` : ""}
        <circle cx="60" cy="60" r="14.5" fill="${pivotColor}"/>
      </svg>`;
    }

    if (style === "classicRing") {
      const arcs = buildClassicRingArcs(battFrac, isCharging || isPluggedIn);
      const dotAngles = [118.5, 99.5, 80.5, 61.5];
      let bottomSvg = "";
      if (bottomStyle === "dots") {
        bottomSvg = dotAngles
          .map((deg, idx) => {
            const rad = deg2rad(deg);
            const cx = 60 + 50.5 * Math.cos(rad);
            const cy = 60 + 50.5 * Math.sin(rad);
            const filled = idx < filledDots;
            return `<circle cx="${cx.toFixed(2)}" cy="${cy.toFixed(2)}" r="4.3" fill="${filled ? volColor : ink}" fill-opacity="${filled ? 1 : 0.32}"/>`;
          })
          .join("");
        if (muted) bottomSvg += `<circle cx="60" cy="110.5" r="4.6" fill="#EF4444"/>`;
      } else {
        const trackArc = svgArcPath(60, 60, 50.5, 123, 57);
        const fillArc = volFrac > 0.005 ? svgArcPath(60, 60, 50.5, 123, 123 - 66 * volFrac) : "";
        bottomSvg = `<path d="${trackArc}" fill="none" stroke="${ink}" stroke-opacity="0.28" stroke-width="6.4" stroke-linecap="round"/>
          ${fillArc ? `<path d="${fillArc}" fill="none" stroke="${volColor}" stroke-width="6.4" stroke-linecap="round"/>` : ""}`;
      }
      return `<svg viewBox="0 0 120 120" width="${sizePx}" height="${sizePx}" aria-hidden="true">
        <path d="${arcs.trackD}" fill="none" stroke="${ink}" stroke-opacity="0.34" stroke-width="7.6" stroke-linecap="round"/>
        <path d="${arcs.progLeftD}" fill="none" stroke="${outerColor}" stroke-width="7.6" stroke-linecap="round"/>
        ${arcs.progRightD ? `<path d="${arcs.progRightD}" fill="none" stroke="${outerColor}" stroke-width="7.6" stroke-linecap="round"/>` : ""}
        ${topGapSvg}${centerSvg}${bottomSvg}
      </svg>`;
    }

    // 默认：双豁口方环 (1:1) —— 严格中点对称双括弧
    const track = buildSquircleBracketPaths(0, 1);
    const prog = buildSquircleBracketPaths(0.5 - 0.5 * battFrac, 0.5 + 0.5 * battFrac);
    const dotXs = [43.2, 54.4, 65.6, 76.8];
    let bottomSvg = "";
    if (bottomStyle === "dots") {
      bottomSvg = dotXs
        .map((cx, idx) => {
          const filled = idx < filledDots;
          return `<circle cx="${cx}" cy="108" r="3.7" fill="${filled ? volColor : ink}" fill-opacity="${filled ? 1 : 0.36}"/>`;
        })
        .join("");
      if (muted) bottomSvg += `<circle cx="60" cy="108" r="4.1" fill="#EF4444"/>`;
    } else {
      const clamped = Math.max(0.08, volFrac);
      const fillEnd = 42.5 + 35 * clamped;
      bottomSvg = `<line x1="42.5" y1="108" x2="77.5" y2="108" stroke="${ink}" stroke-opacity="0.28" stroke-width="6.4" stroke-linecap="round"/>
        ${volFrac > 0.005 ? `<line x1="42.5" y1="108" x2="${fillEnd.toFixed(2)}" y2="108" stroke="${volColor}" stroke-width="6.4" stroke-linecap="round"/>` : ""}`;
    }

    return `<svg viewBox="0 0 120 120" width="${sizePx}" height="${sizePx}" aria-hidden="true">
      <path d="${track.leftD}" fill="none" stroke="${ink}" stroke-opacity="0.38" stroke-width="8.2" stroke-linecap="round" stroke-linejoin="round"/>
      <path d="${track.rightD}" fill="none" stroke="${ink}" stroke-opacity="0.38" stroke-width="8.2" stroke-linecap="round" stroke-linejoin="round"/>
      <path d="${prog.leftD}" fill="none" stroke="${outerColor}" stroke-width="8.2" stroke-linecap="round" stroke-linejoin="round"/>
      <path d="${prog.rightD}" fill="none" stroke="${outerColor}" stroke-width="8.2" stroke-linecap="round" stroke-linejoin="round"/>
      ${topGapSvg}${centerSvg}${bottomSvg}
    </svg>`;
  }

  // 导出几何工具供 Node 自动化对称测试校验
  if (typeof globalThis !== "undefined") {
    globalThis.__TORUS_GEOMETRY__ = { buildSquircleBracketPaths, buildClassicRingArcs, svgArcPath, renderPrimaryIconFromParams };
  }
  if (typeof module !== "undefined" && module.exports) {
    module.exports = { buildSquircleBracketPaths, buildClassicRingArcs, svgArcPath, renderPrimaryIconFromParams };
  }
  if (typeof document === "undefined") return;

  /* ==================== 2. 国际化文案与软件状态模型 ==================== */
  const I18N = {
    zh: {
      metaTitle: "Torus（环枢）— 专为 Mac 打造的原生菜单栏状态与控制中枢",
      "brand.name": "Torus",
      "nav.experience": "实时体验",
      "nav.features": "核心特性",
      "nav.download": "下载",
      "theme.system": "自动",
      "theme.light": "浅色",
      "theme.dark": "深色",
      "theme.systemTitle": "跟随系统外观",
      "theme.lightTitle": "浅色外观",
      "theme.darkTitle": "深色外观",
      "hero.eyebrow": "Torus 环枢",
      "hero.headline": "一眼尽览。一触即控。",
      "hero.copy":
        "将防休眠保活、AppleSMC 功耗与充电上限、实时网速、音频与正在播放、外接屏 DDC/CI、SQLite 剪贴板及离线智能，优雅收敛为一枚原生菜单栏图标。",
      "hero.ctaBuy": "下载 {ver}",
      "hero.ctaLearn": "浏览 GitHub 源码",
      "hero.footnote": "适用 macOS 14.0 Sonoma 及更高版本 · 支持 Apple Silicon 与 Intel · Apache 2.0 开源免费",
      "stage.title": "就像在你的 Mac 上直接运行一样。",
      "stage.subtitle":
        "菜单栏 13 类胶囊、11 大驾驶舱模块、5 个钻取详情页、独立剪贴板贴图浮窗、8 套视觉皮肤与 Dock 底色全部可真实点按操作。",
      "stage.menuCockpit": "驾驶舱",
      "stage.menuSettings": "设置",
      "stage.toggleTip": "点击展开或收起驾驶舱",
      "app.title": "Torus 环枢",
      "app.cockpitBadge": "驾驶舱",
      "app.tabDashboard": "实时控制台",
      "app.tabCustomize": "槽位与设置",
      "app.cmdTip": "⌘K 快捷命令",
      "app.clipTip": "打开独立剪贴板工作台",
      "app.micTip": "切换麦克风静音",
      "app.gearTip": "打开槽位与设置",
      "app.cmdPlaceholder": "键入动作 (如：防休眠、静音、AirPods、宽屏、极光)...",
      "app.sceneDesk": "办公",
      "app.sceneEco": "续航",
      "app.scenePresent": "演示",
      "app.ruleAuto": "自动规则",
      "app.tilePower": "电源",
      "app.tileVitals": "性能",
      "app.tileNet": "网络",
      "app.tileAudio": "音频",
      "app.filterAll": "全部",
      "app.filterControls": "常用控制",
      "app.filterMonitoring": "状态监控",
      "app.filterTools": "效率工具",
      "app.cardVitals": "设备性能与健康监测",
      "app.pressureNormal": "压力正常",
      "app.ramLabel": "内存",
      "app.memMini": "应用 · 联动 · 压缩",
      "app.tempLabel": "核心温度",
      "app.diskLabel": "可用空间",
      "app.uptimeLabel": "运行时间",
      "app.cardBattery": "电池与 AppleSMC 功耗",
      "app.acToggle": "电源状态",
      "app.pwrCharging": "充电 · 闪电",
      "app.pwrPlugged": "插电 · 插头",
      "app.pwrBattery": "电池供电",
      "app.simBatt": "模拟电量",
      "app.lowPower": "低电量模式",
      "app.cardAwake": "防休眠保活",
      "app.standby": "待机",
      "app.awakeLock": "锁屏保活",
      "app.awakeDisplay": "屏幕常亮",
      "app.off": "关闭",
      "app.awakeFailsafe": "<20% 自动熔断",
      "app.cardAudio": "声音输出",
      "app.muteTip": "静音切换",
      "app.inUse": "当前使用",
      "app.btTakeover": "蓝牙接管",
      "app.builtinSpeaker": "MacBook 扬声器",
      "app.micGain": "麦克风增益",
      "app.micBtn": "静音",
      "app.cardBt": "蓝牙外设 · AirPods Pro",
      "app.ancActive": "降噪开启",
      "app.anc": "降噪",
      "app.transp": "通透",
      "app.copy": "复制",
      "app.connected": "已连接",
      "app.cardInputSys": "输入法与显示器亮度",
      "app.inPinyin": "简体拼音",
      "app.builtinScreen": "内建屏",
      "app.gammaMode": "软件 Gamma",
      "app.cardClipboard": "SQLite 剪贴板与屏幕贴图",
      "app.openClip": "打开工作台 ›",
      "app.clipSample": "Torus 航电冷蓝主色 Hex · 刚复制",
      "drill.back": "返回控制台",
      "drill.energyApps": "近 1 分钟高耗能应用",
      "drill.smcLimit": "TorusPowerHelper XPC v4 · 充电上限",
      "drill.smcDesc": "SMAppService 双向 SecCode 验签，空闲 120s 自动退出。",
      "drill.vHw": "硬件与风扇遥测",
      "drill.vStartup": "启动项签名审计",
      "drill.memBreakdown": "物理内存细分 (32 GB Unified)",
      "drill.memLegend": "应用 12.1 GB · 联动 7.0 GB · 压缩 4.8 GB · 风扇 1,420 RPM · 120 FPS",
      "drill.wifiZones": "Wi-Fi 三区网络切换",
      "drill.runDiag": "运行网络诊断",
      "guide.head": "三套主图标状态图鉴 (1:1 对称几何)",
      "set.bannerTitle": "三合一图标与槽位快速定制",
      "set.syncBadge": "实时同步菜单栏",
      "set.primaryStyle": "菜单栏与程序坞主图标样式",
      "set.styleSquircle": "双豁口方环 (1:1)",
      "set.styleSplit": "双弧环枢",
      "set.styleClassic": "经典三合一",
      "set.centerSlot": "中心槽位焦点 (Center Slot)",
      "set.centerAuto": "自动 (蓝牙接管)",
      "set.centerInput": "输入法",
      "set.layoutAndDock": "驾驶舱布局尺寸 & 程序坞底色",
      "set.layCompact": "紧凑",
      "set.layPanoramic": "全景",
      "set.layWide": "宽屏双栏",
      "set.dockBrand": "品牌蓝底",
      "set.dockSystem": "跟随系统",
      "set.dockDark": "深色背景",
      "set.dockLight": "浅色背景",
      "set.visualThemes": "全应用视觉主题 (8 套流光折射)",
      "set.accentThemes": "驾驶舱强调色方案",
      "set.glass": "Liquid Glass 液态玻璃通透度",
      "set.capsulesAll": "13 类按需菜单栏胶囊 (实时渲染)",
      "set.preMin": "极简",
      "set.preDev": "开发者",
      "set.preAll": "全开",
      "set.dots": "四段圆点",
      "set.arc": "连续弧线",
      "set.jsonPlugins": "5 套内置只读 JSON 图标插件 (同步菜单栏)",
      "footerBar.settings": "设置... (⌘,)",
      "footerBar.guide": "图标指南",
      "footerBar.quit": "退出",
      "clip.title": "剪贴板与贴图工作台",
      "clip.search": "搜索历史文本、HEX 色值或片段...",
      "clip.all": "全部",
      "clip.text": "文本",
      "clip.color": "色值",
      "clip.snippet": "片段",
      "clip.ocrHead": "Apple Vision 本地 OCR 提取结果",
      "clip.pinTitle": "屏幕悬浮贴图 · 置顶",
      "quick.wide": "体验宽屏双栏",
      "quick.clip": "打开剪贴板与贴图",
      "quick.playing": "正在播放详情页",
      "quick.airpods": "AirPods 蓝牙接管",
      "quick.allCaps": "开启全部 13 胶囊",
      "feat.title": "原生为核，每一处都经得起核验。",
      "feat.c1Kicker": "硬件回读",
      "feat.c1Title": "先写后验，绝不假成功。",
      "feat.c1Desc":
        "直读 AppleSMC 适配器与系统总线功率流向，可选 SMAppService 特权助手支持 50%–95% 限充；外接显示器 DDC/CI 严格回读确认生效，受阻时自动平滑切换至 ColorSync 软件 Gamma 降暗。",
      "feat.c2Kicker": "极简能耗",
      "feat.c2Title": "熄屏零轮询，端侧全离线。",
      "feat.c2Desc":
        "纯 Swift 6 + C/IOKit 驱动，零 Electron 与常驻浏览器开销。显示器休眠自动停止所有遥测定时器；内置 FoundationModels 智能诊断与 ⌘K 意图解析全部在本地芯片完成。",
      "feat.c3Kicker": "效率工作台",
      "feat.c3Title": "剪贴板、贴图与离线 OCR。",
      "feat.c3Desc":
        "基于 SQLite WAL 持久化 1–999 条多格式历史，支持顺序 Paste Stack、区域截图转桌面贴图钉选（缩放/透明/穿透）、Apple Vision 本地识字与密码管理器隐私过滤。",
      "feat.c4Kicker": "开放扩展",
      "feat.c4Title": "本地 JSON，三行扩展胶囊。",
      "feat.c4Desc":
        "无需编译代码或常驻后台服务。放置只读 JSON 即可展示 Git 分支、Docker 容器、番茄钟或 AI 额度，单文件限制 64 KB 且严格封锁符号链接与外部脚本执行。",
      "feat.c4Drawer": "查看内置 JSON 插件写法与复制示例",
      "dl.title": "免费获取 Torus。",
      "dl.sub": "{ver} · Universal 2 (Apple Silicon + Intel) · macOS 14.0+ · Apache 2.0 开源协议",
      "dl.ctaDmg": "下载 Torus-{verRaw}.dmg",
      "dl.ctaAll": "全部发布版本与日志",
      "dl.guideSummary": "安装说明与首次打开放行命令（Gatekeeper 与可选本机固定签名）",
      "dl.guideStep1": "1. 将 Torus.app 拖入 Applications 后，若系统提示无法验证开发者（社区 Ad-hoc 签名版），在终端运行一次即可打开：",
      "dl.guideStep2": "2. 可选：保持 DMG 挂载时运行下方脚本绑定本机可复用证书，今后覆盖升级可自动保留定位、蓝牙与辅助功能授权：",
      "dl.privacySummary": "7 项系统权限全部按需可选 · 零遥测隐私透明承诺",
      "priv.colPerm": "权限",
      "priv.colUse": "用途",
      "priv.colGuard": "隐私边界",
      "footer.note": "Torus 完全在本地 Mac 运行，不收集任何使用统计、硬件序列号或剪贴板内容。",
      "footer.guide": "安装指南",
      "footer.privacy": "隐私政策",
      "footer.terms": "服务条款",
      "footer.license": "开源协议 (Apache 2.0)",
      "common.copy": "复制",
      "common.copied": "已复制",
      clipLabel: "剪贴板",
      awakeActiveFmt: "{mode} · {dur}",
      awakeInf: "持续",
      glassSolid: "实色高对比",
      glassFrosted: "磨砂玻璃",
      glassBalanced: "均衡玻璃",
      glassCrystal: "通透液态玻璃",
      ancStates: { anc: "降噪开启", transparency: "通透模式", off: "关闭" },
      drillTitles: {
        batteryDetails: "电池与功耗流向详情",
        vitalsDetails: "性能与启动项审计",
        networkDetails: "网络、Wi-Fi 与诊断",
        nowPlayingDetails: "正在播放",
        iconGuide: "图标指南与对称几何",
      },
      toastLowBattCutoff: "电量低于 20%，已自动熔断释放防休眠",
      toastSceneDesk: "已切换至「办公」模式",
      toastSceneEco: "已切换至「续航」模式（节电采样）",
      toastScenePresent: "已切换至「演示」模式（屏幕常亮）",
      toastCopiedIP: "已复制局域网 IP：192.168.1.4",
      toastMicMuted: "麦克风已静音",
      toastMicUnmuted: "麦克风已解除静音",
      toastChargingOn: "已接入电源充电（顶部闪电 · 外环亮绿）",
      toastPluggedOn: "已接通电源稳态（顶部插头 · 停充保护）",
      toastChargingOff: "已切回电池供电（顶部留白）",
      toastAirPods: "已切换至 AirPods Pro（蓝牙中心接管）",
      toastDiagDone: "网络诊断完成：11.4 ms · 公网与 DNS 正常",
      toastRulesInfo: "3 条边沿规则就绪：办公 Wi-Fi / 会议防休眠 / 低电降频",
      toastGamma: "已切换为 ColorSync 软件 Gamma 降暗模式",
      toastDDC: "已切回原生 AVService DDC/CI 硬件调光",
    },
    en: {
      metaTitle: "Torus — Native macOS Menu Bar Status & Control Center",
      "brand.name": "Torus",
      "nav.experience": "Experience",
      "nav.features": "Features",
      "nav.download": "Download",
      "theme.system": "Auto",
      "theme.light": "Light",
      "theme.dark": "Dark",
      "theme.systemTitle": "Match System Appearance",
      "theme.lightTitle": "Light Appearance",
      "theme.darkTitle": "Dark Appearance",
      "hero.eyebrow": "Torus",
      "hero.headline": "Everything your Mac does. In one quiet icon.",
      "hero.copy":
        "Keep-awake assertions, AppleSMC power flow & charge limits, 64-bit network telemetry, audio & Now Playing, external DDC/CI displays, SQLite clipboard + OCR, and offline intelligence in one native icon.",
      "hero.ctaBuy": "Download {ver}",
      "hero.ctaLearn": "View on GitHub",
      "hero.footnote": "Requires macOS 14.0 Sonoma or later · Universal 2 (Apple Silicon & Intel) · Free & Apache-2.0 Open Source",
      "stage.title": "Try every real feature right here.",
      "stage.subtitle":
        "All 13 menu bar capsules, 11 cockpit modules, 5 drilldown views, standalone Clipboard & Screen Pin workbench, 8 visual themes, and 4 Dock backdrops match the real app.",
      "stage.menuCockpit": "Cockpit",
      "stage.menuSettings": "Settings",
      "stage.toggleTip": "Click to toggle the Torus cockpit",
      "app.title": "Torus",
      "app.cockpitBadge": "COCKPIT",
      "app.tabDashboard": "Live Console",
      "app.tabCustomize": "Slots & Settings",
      "app.cmdTip": "⌘K Command Palette",
      "app.clipTip": "Open Clipboard Workbench",
      "app.micTip": "Toggle Microphone Mute",
      "app.gearTip": "Open Slots & Settings",
      "app.cmdPlaceholder": "Type an action (awake, mute, AirPods, wide, aurora)...",
      "app.sceneDesk": "Desk",
      "app.sceneEco": "Eco",
      "app.scenePresent": "Present",
      "app.ruleAuto": "Rules",
      "app.tilePower": "Power",
      "app.tileVitals": "Vitals",
      "app.tileNet": "Network",
      "app.tileAudio": "Audio",
      "app.filterAll": "All",
      "app.filterControls": "Controls",
      "app.filterMonitoring": "Monitors",
      "app.filterTools": "Tools",
      "app.cardVitals": "System Vitals & Health",
      "app.pressureNormal": "Pressure Normal",
      "app.ramLabel": "RAM",
      "app.memMini": "App · Wired · Comp",
      "app.tempLabel": "Core Temp",
      "app.diskLabel": "Disk Free",
      "app.uptimeLabel": "Uptime",
      "app.cardBattery": "Battery & AppleSMC Flow",
      "app.acToggle": "Power",
      "app.pwrCharging": "Charging · Bolt",
      "app.pwrPlugged": "Plugged · Plug",
      "app.pwrBattery": "Battery",
      "app.simBatt": "Simulate %",
      "app.lowPower": "Low Power",
      "app.cardAwake": "Keep Awake",
      "app.standby": "Standby",
      "app.awakeLock": "Lock Active",
      "app.awakeDisplay": "Display On",
      "app.off": "Off",
      "app.awakeFailsafe": "<20% auto failsafe cutoff",
      "app.cardAudio": "Audio Output",
      "app.muteTip": "Toggle Mute",
      "app.inUse": "In Use",
      "app.btTakeover": "Bluetooth",
      "app.builtinSpeaker": "MacBook Speakers",
      "app.micGain": "Mic Gain",
      "app.micBtn": "Mute",
      "app.cardBt": "Bluetooth · AirPods Pro",
      "app.ancActive": "ANC On",
      "app.anc": "ANC",
      "app.transp": "Transp",
      "app.copy": "Copy",
      "app.connected": "Connected",
      "app.cardInputSys": "Input Source & Display",
      "app.inPinyin": "Pinyin",
      "app.builtinScreen": "Built-in",
      "app.gammaMode": "Soft Gamma",
      "app.cardClipboard": "SQLite Clipboard & Pins",
      "app.openClip": "Workbench ›",
      "app.clipSample": "Torus Avionics Cobalt Hex · Just copied",
      "drill.back": "Back",
      "drill.energyApps": "1-Min Top Energy Apps",
      "drill.smcLimit": "TorusPowerHelper XPC v4 · Charge Limit",
      "drill.smcDesc": "SecCode-verified SMAppService daemon; auto-exits after 120s idle.",
      "drill.vHw": "Hardware & Fans",
      "drill.vStartup": "Startup Audit",
      "drill.memBreakdown": "Physical Memory (32 GB Unified)",
      "drill.memLegend": "App 12.1 GB · Wired 7.0 GB · Comp 4.8 GB · Fan 1,420 RPM · 120 FPS",
      "drill.wifiZones": "3-Section Wi-Fi Switcher",
      "drill.runDiag": "Run Diagnostics",
      "guide.head": "Primary Icon Styles & States (Symmetric 120×120)",
      "set.bannerTitle": "Triple-Icon & Slots Quick Customization",
      "set.syncBadge": "Syncs Live",
      "set.primaryStyle": "Menu Bar & Dock Primary Icon",
      "set.styleSquircle": "Open Squircle (1:1)",
      "set.styleSplit": "Split Torus",
      "set.styleClassic": "Classic 3-in-1",
      "set.centerSlot": "Center Slot Focus",
      "set.centerAuto": "Auto (Bluetooth)",
      "set.centerInput": "Input",
      "set.layoutAndDock": "Console Layout & Dock Tile Backdrop",
      "set.layCompact": "Compact",
      "set.layPanoramic": "Panoramic",
      "set.layWide": "Wide Dual",
      "set.dockBrand": "Brand Blue",
      "set.dockSystem": "System",
      "set.dockDark": "Dark",
      "set.dockLight": "Light",
      "set.visualThemes": "App-Wide Visual Themes (8 Refraction Styles)",
      "set.accentThemes": "Cockpit Accent Palette",
      "set.glass": "Liquid Glass Intensity",
      "set.capsulesAll": "13 Optional Menu Bar Capsules (Live)",
      "set.preMin": "Minimal",
      "set.preDev": "Developer",
      "set.preAll": "All On",
      "set.dots": "4 Dots",
      "set.arc": "Smooth Arc",
      "set.jsonPlugins": "5 Built-in JSON Icon Plugins (Live in Bar)",
      "footerBar.settings": "Settings... (⌘,)",
      "footerBar.guide": "Icon Guide",
      "footerBar.quit": "Quit",
      "clip.title": "Clipboard & Screen Pins",
      "clip.search": "Search text, HEX colors, or snippets...",
      "clip.all": "All",
      "clip.text": "Text",
      "clip.color": "Color",
      "clip.snippet": "Snippet",
      "clip.ocrHead": "Apple Vision Offline OCR Output",
      "clip.pinTitle": "Floating Screen Pin",
      "quick.wide": "Try Wide Dual",
      "quick.clip": "Open Clipboard & Pins",
      "quick.playing": "Now Playing View",
      "quick.airpods": "AirPods Takeover",
      "quick.allCaps": "Enable All 13 Capsules",
      "feat.title": "Native to the metal. Verified at every step.",
      "feat.c1Kicker": "Hardware Truth",
      "feat.c1Title": "Write, then read back. Never fake success.",
      "feat.c1Desc":
        "Reads AppleSMC wattage and optional SMAppService XPC v4 charge limits (50%–95%). External display DDC/CI commands read back real hardware state and fall back cleanly to ColorSync Software Gamma when I2C is blocked.",
      "feat.c2Kicker": "Zero Idle Draw",
      "feat.c2Title": "Zero polling on sleep. Strictly offline AI.",
      "feat.c2Desc":
        "Written in Swift 6 and C/IOKit with zero Electron overhead. Telemetry timers drop to 0 Hz when displays sleep, while FoundationModels diagnostics and ⌘K parsing stay strictly on-device.",
      "feat.c3Kicker": "Clipboard & OCR",
      "feat.c3Title": "SQLite history, screen pins, and Vision OCR.",
      "feat.c3Desc":
        "Stores 1–999 multi-UTI items in SQLite WAL with Paste Stack, zoomable floating Screen Pins, instant Region Capture to Pin/OCR, and automatic password-manager exclusion.",
      "feat.c4Kicker": "Open Extensions",
      "feat.c4Title": "Local JSON badges in three lines.",
      "feat.c4Desc":
        "Render Git branches, Docker containers, Pomodoro timers, or AI quotas right in your menu bar without compiling code or running daemons — read-only, 64 KB cap, symlinks blocked.",
      "feat.c4Drawer": "View minimal data.json example",
      "dl.title": "Get Torus free.",
      "dl.sub": "{ver} · Universal 2 (Apple Silicon + Intel) · macOS 14.0+ · Apache-2.0 License",
      "dl.ctaDmg": "Download Torus-{verRaw}.dmg",
      "dl.ctaAll": "All Releases & Changelog",
      "dl.guideSummary": "First-launch Gatekeeper bypass & optional local signing guide",
      "dl.guideStep1": "1. Drag Torus.app into Applications. Because community builds use ad-hoc signing, run once in Terminal to bypass Gatekeeper:",
      "dl.guideStep2": "2. Optional: While the DMG is mounted, run this script once to bind a reusable local certificate so overwrite updates keep your permissions:",
      "dl.privacySummary": "All 7 permissions are optional · Zero telemetry guarantee",
      "priv.colPerm": "Permission",
      "priv.colUse": "Purpose",
      "priv.colGuard": "Privacy Boundary",
      "footer.note": "Torus runs 100% locally on your Mac and collects zero analytics, hardware serials, or clipboard data.",
      "footer.guide": "Install Guide",
      "footer.privacy": "Privacy Policy",
      "footer.terms": "Terms",
      "footer.license": "Apache-2.0 License",
      "common.copy": "Copy",
      "common.copied": "Copied",
      clipLabel: "Clip",
      awakeActiveFmt: "{mode} · {dur}",
      awakeInf: "On",
      glassSolid: "Solid High-Contrast",
      glassFrosted: "Frosted Glass",
      glassBalanced: "Balanced Glass",
      glassCrystal: "Crystal Liquid Glass",
      ancStates: { anc: "ANC On", transparency: "Transparency", off: "Off" },
      drillTitles: {
        batteryDetails: "Battery & Power Flow",
        vitalsDetails: "Vitals & Startup Audit",
        networkDetails: "Network & Wi-Fi Diagnostics",
        nowPlayingDetails: "Now Playing",
        iconGuide: "Icon Styles & Symmetry Guide",
      },
      toastLowBattCutoff: "Battery <20% — Keep Awake auto-released",
      toastSceneDesk: "Switched to Desk profile",
      toastSceneEco: "Switched to Eco profile",
      toastScenePresent: "Switched to Present profile (Display On)",
      toastCopiedIP: "Copied LAN IP: 192.168.1.4",
      toastMicMuted: "Microphone muted",
      toastMicUnmuted: "Microphone active",
      toastChargingOn: "Charging AC connected (top bolt · green ring)",
      toastPluggedOn: "Plugged in idle AC (top plug · cyan ring)",
      toastChargingOff: "Switched to battery power",
      toastAirPods: "Switched to AirPods Pro (Bluetooth takeover)",
      toastDiagDone: "Diagnostics OK: 11.4 ms · IP & DNS verified",
      toastRulesInfo: "3 edge rules armed: Office Wi-Fi / Meeting Guard / Low-Battery",
      toastGamma: "Switched to ColorSync Software Gamma dimming",
      toastDDC: "Switched to native AVService DDC/CI hardware control",
    },
  };

  const VISUAL_THEMES = [
    { id: "classic", zh: "经典 Classic", en: "Classic", grad: "linear-gradient(135deg,#e2e8f0,#f8fafc)", lightAccent: "#2563EB", darkAccent: "#5B9DF9" },
    { id: "intelligence", zh: "灵动虹彩", en: "Intelligence", grad: "linear-gradient(135deg,#8B5CF6,#EC4899,#F97316)", lightAccent: "#8B3DFF", darkAccent: "#C084FC" },
    { id: "neon", zh: "赛博霓虹", en: "Neon", grad: "linear-gradient(135deg,#A855F7,#06B6D4)", lightAccent: "#0891B2", darkAccent: "#22D3EE" },
    { id: "nightSky", zh: "晴空夜幕", en: "Night Sky", grad: "linear-gradient(135deg,#6382FF,#3B5BDB)", lightAccent: "#3B5BDB", darkAccent: "#748FFC" },
    { id: "aurora", zh: "北境极光", en: "Aurora", grad: "linear-gradient(135deg,#14E0B8,#38BDF8)", lightAccent: "#0D9488", darkAccent: "#2DD4BF" },
    { id: "synthwave", zh: "合成波", en: "Synthwave", grad: "linear-gradient(135deg,#F43F9E,#FB923C)", lightAccent: "#DB2777", darkAccent: "#F472B6" },
    { id: "ember", zh: "暖阳炽焰", en: "Ember", grad: "linear-gradient(135deg,#FB923C,#EF4444)", lightAccent: "#EA580C", darkAccent: "#FB923C" },
    { id: "abyss", zh: "晴海深渊", en: "Abyss", grad: "linear-gradient(135deg,#22D3EE,#0284C7)", lightAccent: "#0284C7", darkAccent: "#38BDF8" },
  ];

  const ACCENT_THEMES = [
    { id: "cobalt", zh: "航电冷蓝", en: "Cobalt", light: "#2563EB", dark: "#5B9DF9" },
    { id: "pine", zh: "冷杉翠绿", en: "Alpine Pine", light: "#059669", dark: "#34D399" },
    { id: "teal", zh: "冰川松石青", en: "Glacier Teal", light: "#0D9488", dark: "#2DD4BF" },
    { id: "mono", zh: "钛银单色", en: "Monochrome", light: "#1F2937", dark: "#E5E7EB" },
    { id: "amber", zh: "钛金琥珀", en: "Titanium Amber", light: "#C96D12", dark: "#E88B28" },
  ];

  const ALL_CAPSULES = [
    { key: "nowPlaying", zh: "正在播放", en: "Now Playing" },
    { key: "clipboard", zh: "剪贴板", en: "Clipboard" },
    { key: "cpu", zh: "CPU", en: "CPU" },
    { key: "gpu", zh: "GPU", en: "GPU" },
    { key: "memory", zh: "RAM", en: "RAM" },
    { key: "network", zh: "网速", en: "Net ↑/↓" },
    { key: "temperature", zh: "温度", en: "Temp" },
    { key: "fps", zh: "FPS", en: "FPS" },
    { key: "disk", zh: "磁盘", en: "SSD" },
    { key: "power", zh: "功耗", en: "PWR" },
    { key: "focusMic", zh: "会议麦", en: "Focus Mic" },
    { key: "vitals", zh: "性能环", en: "Vitals Ring" },
    { key: "plugin", zh: "JSON 插件", en: "JSON Plugin" },
  ];

  const JSON_PLUGINS = [
    { id: "git-branch", title: "GIT", value: "main", color: "#0A84FF" },
    { id: "docker-containers", title: "DOCK", value: "3 UP", color: "#0EA5E9" },
    { id: "pomodoro-focus", title: "POMO", value: "25:00", color: "#F59E0B" },
    { id: "ci-build-status", title: "CI", value: "PASS", color: "#10B981" },
    { id: "ai-token-quota", title: "LLM", value: "82%", color: "#8B5CF6" },
  ];

  const CLIPBOARD_SEED = [
    { id: "c1", cat: "color", title: "#0A84FF", text: "Avionics Cobalt · #0A84FF", ocr: "Torus Color Token: #0A84FF (sRGB 10, 132, 255)" },
    { id: "c2", cat: "snippet", title: "Gatekeeper", text: "xattr -cr /Applications/Torus.app && open /Applications/Torus.app", ocr: "Terminal command verified for community ad-hoc launch" },
    { id: "c3", cat: "text", title: "SMC", text: "AppleSMC PSTR 9.9W · Battery Charge Limit 80%", ocr: "Extracted 42 characters offline via VNRecognizeTextRequest" },
    { id: "c4", cat: "color", title: "#30D158", text: "Charging Emerald · #30D158", ocr: "Apple System Green · Charging Ring Token" },
  ];

  const WIFI_LIST = [
    { ssid: "JDC-5G", sec: "WPA3 · 5 GHz", rssi: "-48 dBm" },
    { ssid: "iPhone Hotspot", sec: "Personal Hotspot", rssi: "-41 dBm" },
    { ssid: "Office-Studio", sec: "WPA2 · 5 GHz", rssi: "-62 dBm" },
  ];

  const STARTUP_ITEMS = [
    { id: "s1", name: "com.torus.powerhelper", sig: "Signed · LaunchDaemon", on: true },
    { id: "s2", name: "homebrew.mxcl.redis", sig: "Unsigned · LaunchAgent", on: true },
    { id: "s3", name: "com.docker.helper", sig: "Signed · LaunchDaemon", on: false },
  ];

  const TRACKS = [
    { title: "OAOA（现在就是永远）· 五月天", source: "Apple Music" },
    { title: "Lofi Coding Beats · 2026 Mix", source: "YouTube (Chrome)" },
    { title: "Midnight Telemetry · Torus OST", source: "Spotify" },
  ];

  const COMMAND_ACTIONS = [
    { id: "awake1h", zh: "防休眠保活 1 小时", en: "Keep Awake for 1 Hour", tag: "awake" },
    { id: "awakeOff", zh: "关闭防休眠保活", en: "Turn Off Keep Awake", tag: "awake" },
    { id: "toggleMute", zh: "切换声音静音 / 恢复", en: "Toggle Output Mute", tag: "volume" },
    { id: "airpods", zh: "切换输出至 AirPods Pro (蓝牙接管)", en: "Switch Audio to AirPods Pro", tag: "bluetooth" },
    { id: "wide", zh: "切换驾驶舱为「宽屏双栏」布局", en: "Switch Console to Wide Dual", tag: "layout" },
    { id: "clip", zh: "打开独立剪贴板与贴图工作台", en: "Open Clipboard Workbench", tag: "clipboard" },
    { id: "aurora", zh: "切换视觉主题：北境极光", en: "Switch Visual Theme: Aurora", tag: "theme" },
    { id: "classic", zh: "恢复经典外观 + 航电冷蓝", en: "Reset Theme: Classic Cobalt", tag: "theme" },
  ];

  const PRIVACY_ROWS = [
    { zhPerm: "蓝牙", enPerm: "Bluetooth", zhUse: "读取连接外设分体电量与切换音频输出", enUse: "Read peripheral battery & switch audio", zhGuard: "仅本地 HID / IOBluetooth 查询", enGuard: "Local HID / IOBluetooth only" },
    { zhPerm: "定位服务", enPerm: "Location", zhUse: "满足 macOS 14+ 系统要求显示 Wi-Fi SSID", enUse: "Required by macOS 14+ for Wi-Fi SSID", zhGuard: "不记录、不存储、不上传坐标", enGuard: "Zero coordinate storage/upload" },
    { zhPerm: "本地网络", enPerm: "Local Network", zhUse: "读取活跃网卡局域网 IPv4 地址", enUse: "Read active LAN IPv4 address", zhGuard: "仅在网络卡片本地展示", enGuard: "Local display only" },
    { zhPerm: "辅助功能", enPerm: "Accessibility", zhUse: "剪贴板自动粘贴 / 队列粘贴发送 ⌘V", enUse: "Dispatch ⌘V for Paste Stack", zhGuard: "零按键记录，跳过密码管理器字段", enGuard: "Zero keylogging; skips concealed types" },
    { zhPerm: "自动化", enPerm: "Automation", zhUse: "读取运行中的播放器或浏览器媒体曲目", enUse: "Read track info from running players", zhGuard: "默认关闭，绝不冷启动关闭软件", enGuard: "Off by default; never cold-launches" },
    { zhPerm: "屏幕录制", enPerm: "Screen Recording", zhUse: "仅手动触发区域截图贴图或 OCR 时调用", enUse: "Used strictly for Region Pin / OCR", zhGuard: "零后台静默截图与录屏", enGuard: "Zero background capture" },
    { zhPerm: "特权助手", enPerm: "Power Helper", zhUse: "高低电量模式与 AppleSMC 限充", enUse: "Power modes & SMC charge limits", zhGuard: "登录项显式授权，SecCode 验签，120s 退出", enGuard: "Explicit approval, SecCode, 120s idle exit" },
  ];

  const state = {
    lang: document.documentElement.dataset.lang || "zh",
    themeMode: document.documentElement.dataset.themeMode || "system",
    isPopoverOpen: true,
    activeTab: "dashboard",
    activeDrill: null,
    vitalsSubTab: "hw",
    sceneProfile: "desk",
    sectionFilter: "all",
    primaryStyle: "prismCapsule",
    centerSlot: "auto",
    layoutPreset: "panoramic",
    dockBackdrop: "brandBlue",
    visualTheme: "classic",
    accentTheme: "cobalt",
    glassIntensity: 65,
    bottomStyle: "dots",
    battery: 85,
    powerSource: "charging", // 默认充电态：顶部豁口展示饱满充电闪电，更贴合日常插电与 AppIcon 形象
    lowPowerMode: false,
    smcLimit: 80,
    awakeMode: "lock",
    awakeMinutes: 0,
    volume: 45,
    muted: false,
    micGain: 72,
    micMuted: false,
    audioDevice: "edifier",
    btAnc: "anc",
    btConnected: new Set(["kb", "mouse"]),
    inputSource: "pinyin",
    capsLock: false,
    builtinBrightness: 80,
    ddcBrightness: 75,
    gammaMode: false,
    wifiSsid: "JDC-5G",
    vpnConnected: true,
    trackIndex: 0,
    isPlaying: true,
    capsules: new Set(["nowPlaying", "cpu", "gpu", "clipboard"]),
    jsonPluginId: "git-branch",
    clipOpen: false,
    clipCat: "all",
    clipQuery: "",
    clipItems: CLIPBOARD_SEED.map((x) => ({ ...x })),
    startupItems: STARTUP_ITEMS.map((x) => ({ ...x })),
    latestVersion: "v1.0.0",
    latestDmgUrl: "https://github.com/LunvexAI/Torus/releases/latest",
    toastTimer: null,
  };

  const $ = (sel) => document.querySelector(sel);
  const $$ = (sel) => Array.from(document.querySelectorAll(sel));

  function t(key, vars = {}) {
    const dict = I18N[state.lang] || I18N.zh;
    let str = dict[key] ?? I18N.zh[key] ?? key;
    for (const [k, v] of Object.entries(vars)) {
      str = str.replaceAll(`{${k}}`, String(v));
    }
    return str;
  }

  function resolveEffectiveCenterMode() {
    if (state.centerSlot === "wifi") return "wifi";
    if (state.centerSlot === "input") return "input";
    if (state.audioDevice === "airpods") return "bluetooth";
    if (state.capsLock || state.inputSource === "ja") return "input";
    return "wifi";
  }

  function iconParams(sizePx, overrideInk = null, overrideStyle = null) {
    const isDark = document.documentElement.dataset.theme === "dark";
    const resolvedInk = overrideInk || (isDark ? "#F5F5F7" : "#1D1D1F");
    return {
      sizePx,
      style: overrideStyle || state.primaryStyle,
      battery: state.battery,
      powerSource: state.powerSource,
      awake: state.awakeMinutes !== 0,
      lowPower: state.lowPowerMode,
      volume: state.volume,
      muted: state.muted,
      bottomStyle: state.bottomStyle,
      centerMode: resolveEffectiveCenterMode(),
      capsLock: state.capsLock,
      ink: resolvedInk,
      accentInk: overrideInk || "#0A84FF",
    };
  }

  /* 深浅外观 */
  const mediaDark = window.matchMedia ? window.matchMedia("(prefers-color-scheme: dark)") : null;
  function applyTheme(mode) {
    state.themeMode = mode;
    localStorage.setItem("torusThemeMode", mode);
    const resolved = mode === "system" ? (mediaDark && mediaDark.matches ? "dark" : "light") : mode;
    document.documentElement.dataset.themeMode = mode;
    document.documentElement.dataset.theme = resolved;
    $$("[data-theme-mode]").forEach((b) => b.classList.toggle("active", b.dataset.themeMode === mode));
    syncConsoleColors();
    renderMenubarAndDock();
  }
  if (mediaDark) {
    mediaDark.addEventListener("change", () => {
      if (state.themeMode === "system") applyTheme("system");
    });
  }

  function syncConsoleColors() {
    const isDark = document.documentElement.dataset.theme === "dark";
    const vis = VISUAL_THEMES.find((v) => v.id === state.visualTheme) || VISUAL_THEMES[0];
    const acc = ACCENT_THEMES.find((a) => a.id === state.accentTheme) || ACCENT_THEMES[0];
    const resolvedAccent =
      state.visualTheme === "classic" ? (isDark ? acc.dark : acc.light) : (isDark ? vis.darkAccent : vis.lightAccent);

    const consoleEl = $("#omni-console");
    if (consoleEl) {
      consoleEl.dataset.visual = state.visualTheme;
      consoleEl.dataset.accent = state.accentTheme;
      consoleEl.dataset.layout = state.layoutPreset;
      consoleEl.style.setProperty("--console-accent", resolvedAccent);
    }

    const clamped = Math.max(0, Math.min(100, state.glassIntensity));
    const alpha = (0.96 - (clamped / 100) * 0.34).toFixed(2);
    const blur = Math.round((clamped / 100) * 32);
    document.documentElement.style.setProperty("--glass-alpha", alpha);
    document.documentElement.style.setProperty("--glass-blur", `${blur}px`);

    const label =
      clamped <= 5 ? t("glassSolid") : clamped <= 45 ? t("glassFrosted") : clamped <= 80 ? t("glassBalanced") : t("glassCrystal");
    const badge = $("#set-glass-badge");
    if (badge) badge.textContent = `${label} · ${clamped}%`;
  }

  /* 菜单栏全 13 胶囊 + 1:1 品牌蓝底雷达 Dock */
  function renderMenubarAndDock() {
    const host = $("#mb-capsules");
    const primary = $("#mb-primary-trigger");
    if (!host || !primary) return;

    const pills = [];
    const cpuPct = state.sceneProfile === "eco" ? "6%" : state.sceneProfile === "present" ? "14%" : "11%";
    const plug = JSON_PLUGINS.find((p) => p.id === state.jsonPluginId) || JSON_PLUGINS[0];

    if (state.capsules.has("nowPlaying")) {
      const shortT = TRACKS[state.trackIndex].title.split("·")[0].trim();
      pills.push(`<button type="button" class="mb-cap-pill" data-cap-action="nowPlaying">${state.isPlaying ? "&#9835;" : "&#10074;&#10074;"} ${shortT}</button>`);
    }
    if (state.capsules.has("clipboard")) {
      pills.push(`<button type="button" class="mb-cap-pill" data-cap-action="clipboard">${t("clipLabel")}</button>`);
    }
    if (state.capsules.has("cpu")) {
      pills.push(`<button type="button" class="mb-cap-pill mb-cap-two" data-cap-action="vitals"><span class="k">CPU</span><span class="v">${cpuPct}</span></button>`);
    }
    if (state.capsules.has("gpu")) {
      pills.push(`<button type="button" class="mb-cap-pill mb-cap-two" data-cap-action="vitals"><span class="k">GPU</span><span class="v">34%</span></button>`);
    }
    if (state.capsules.has("memory")) {
      pills.push(`<button type="button" class="mb-cap-pill mb-cap-two" data-cap-action="vitals"><span class="k">RAM</span><span class="v">75%</span></button>`);
    }
    if (state.capsules.has("network")) {
      pills.push(`<button type="button" class="mb-cap-pill mb-cap-two" data-cap-action="network"><span class="k">&uarr; 42K</span><span class="v">&darr; 10M</span></button>`);
    }
    if (state.capsules.has("temperature")) {
      pills.push(`<button type="button" class="mb-cap-pill mb-cap-two" data-cap-action="vitals"><span class="k">TEMP</span><span class="v">46&deg;</span></button>`);
    }
    if (state.capsules.has("fps")) {
      pills.push(`<button type="button" class="mb-cap-pill mb-cap-two" data-cap-action="vitals"><span class="k">FPS</span><span class="v">120</span></button>`);
    }
    if (state.capsules.has("disk")) {
      pills.push(`<button type="button" class="mb-cap-pill mb-cap-two" data-cap-action="vitals"><span class="k">SSD</span><span class="v">345G</span></button>`);
    }
    if (state.capsules.has("power")) {
      const pwrV = state.powerSource === "charging" ? "+28W" : state.powerSource === "pluggedIn" ? "AC 10W" : "-9.9W";
      pills.push(`<button type="button" class="mb-cap-pill mb-cap-two" data-cap-action="battery"><span class="k">PWR</span><span class="v">${pwrV}</span></button>`);
    }
    if (state.capsules.has("focusMic")) {
      pills.push(`<button type="button" class="mb-cap-pill ${state.micMuted ? "mic-red" : ""}" data-cap-action="mic">${state.micMuted ? "MIC OFF" : "MIC ON"}</button>`);
    }
    if (state.capsules.has("vitals")) {
      pills.push(`<button type="button" class="mb-cap-pill" data-cap-action="vitals">46&deg;</button>`);
    }
    if (state.capsules.has("plugin")) {
      pills.push(`<button type="button" class="mb-cap-pill mb-cap-two" data-cap-action="plugin" style="border-bottom:2px solid ${plug.color};"><span class="k">${plug.title}</span><span class="v">${plug.value}</span></button>`);
    }

    host.innerHTML = pills.join("");
    primary.innerHTML = renderPrimaryIconFromParams(iconParams(18));

    const brandMini = $("#oc-brand-icon");
    if (brandMini) brandMini.innerHTML = renderPrimaryIconFromParams(iconParams(16));

    // OmniWidgetRenderer+Dock.swift 1:1 品牌蓝底 (#00A9FF -> #148EFF -> #2672FF) + 极坐标雷达底纹 + 86% 图标
    const dockBtn = $("#dock-torus-tile");
    if (dockBtn) {
      const sysDark = document.documentElement.dataset.theme === "dark";
      let bgFill = "url(#torusDockBlueGrad)";
      let ink = "#FFFFFF";
      let border = "rgba(255,255,255,0.3)";
      let radarColor = "#B8F0FF";
      let radarOp = 0.24;
      if (state.dockBackdrop === "dark" || (state.dockBackdrop === "system" && sysDark)) {
        bgFill = "#17171C";
        ink = "#FFFFFF";
        border = "rgba(255,255,255,0.2)";
        radarColor = "#FFFFFF";
        radarOp = 0.08;
      } else if (state.dockBackdrop === "light" || (state.dockBackdrop === "system" && !sysDark)) {
        bgFill = "#FFFFFF";
        ink = "#1F1F24";
        border = "rgba(0,0,0,0.12)";
        radarColor = "#0A84FF";
        radarOp = 0.08;
      }

      const inner = renderPrimaryIconFromParams(iconParams(27, ink));
      dockBtn.innerHTML = `<svg viewBox="0 0 40 40" width="38" height="38" aria-hidden="true">
        <defs>
          <linearGradient id="torusDockBlueGrad" x1="0.5" y1="0" x2="0.5" y2="1">
            <stop offset="0%" stop-color="#00A9FF"/>
            <stop offset="50%" stop-color="#148EFF"/>
            <stop offset="100%" stop-color="#2672FF"/>
          </linearGradient>
          <radialGradient id="radarCenterMask" cx="50%" cy="50%" r="50%">
            <stop offset="0%" stop-color="#000" stop-opacity="0"/>
            <stop offset="45%" stop-color="#000" stop-opacity="0.25"/>
            <stop offset="100%" stop-color="#fff" stop-opacity="1"/>
          </radialGradient>
          <mask id="dockRadarMask"><rect width="40" height="40" fill="url(#radarCenterMask)"/></mask>
        </defs>
        <rect x="0.5" y="0.5" width="39" height="39" rx="9" fill="${bgFill}" stroke="${border}"/>
        <g mask="url(#dockRadarMask)" stroke="${radarColor}" stroke-opacity="${radarOp}" stroke-width="0.65" fill="none">
          <circle cx="20" cy="20" r="12.1"/>
          <circle cx="20" cy="20" r="18.7"/>
          <line x1="3" y1="3" x2="37" y2="37"/>
          <line x1="37" y1="3" x2="3" y2="37"/>
        </g>
        <g transform="translate(6.5,6.5)">${inner}</g>
      </svg>`;
    }
  }

  function renderIconGuideGrid() {
    const grid = $("#icon-guide-grid");
    if (!grid) return;
    const items = [
      { style: "prismCapsule", zh: "双豁口 · 充电闪电", en: "Squircle · Charging", st: state.lang === "zh" ? "顶部闪电 + 绿弧" : "Bolt + Green Ring", p: { battery: 85, powerSource: "charging" } },
      { style: "prismCapsule", zh: "双豁口 · 插电稳态", en: "Squircle · Plugged", st: state.lang === "zh" ? "顶部插头 + 青蓝弧" : "Plug + Cyan Ring", p: { battery: 85, powerSource: "pluggedIn" } },
      { style: "prismCapsule", zh: "方环 · 蓝牙接管", en: "Squircle · Bluetooth", st: state.lang === "zh" ? "中心蓝牙 + 蓝点" : "Bluetooth Center", p: { battery: 85, powerSource: "battery", centerMode: "bluetooth" } },
      { style: "splitTorus", zh: "双弧环枢 · 常态", en: "Split Torus · Normal", st: state.lang === "zh" ? "左电量 / 右音量" : "Left Batt / Right Vol", p: { battery: 85, powerSource: "charging", volume: 65 } },
      { style: "splitTorus", zh: "双弧 · 防休眠琥珀", en: "Split Torus · Awake", st: state.lang === "zh" ? "琥珀外弧保活态" : "Awake Amber Arc", p: { battery: 85, powerSource: "battery", awake: true } },
      { style: "classicRing", zh: "经典三合一微环", en: "Classic 3-in-1 Ring", st: state.lang === "zh" ? "顶部闪电 + 4 圆点" : "Top Bolt + 4 Dots", p: { battery: 85, powerSource: "charging" } },
    ];
    const isDark = document.documentElement.dataset.theme === "dark";
    const ink = isDark ? "#F5F5F7" : "#1D1D1F";
    grid.innerHTML = items
      .map((item) => {
        const svg = renderPrimaryIconFromParams({
          sizePx: 34,
          style: item.style,
          battery: item.p.battery ?? 85,
          powerSource: item.p.powerSource || "charging",
          awake: !!item.p.awake,
          volume: item.p.volume ?? 65,
          centerMode: item.p.centerMode || "wifi",
          ink,
        });
        return `<div class="guide-cell">${svg}<strong>${state.lang === "zh" ? item.zh : item.en}</strong><span>${item.st}</span></div>`;
      })
      .join("");
  }

  function showToast(msg) {
    const box = $("#oc-toast");
    const txt = $("#oc-toast-text");
    if (!box || !txt) return;
    txt.textContent = msg;
    box.hidden = false;
    clearTimeout(state.toastTimer);
    state.toastTimer = setTimeout(() => {
      box.hidden = true;
    }, 2600);
  }

  function openDrill(drillId) {
    state.activeDrill = drillId;
    if (!state.isPopoverOpen) {
      state.isPopoverOpen = true;
      $("#omni-console").classList.remove("collapsed");
    }
    $("#oc-view-dashboard").hidden = true;
    $("#oc-view-settings").hidden = true;
    $("#oc-view-drilldown").hidden = false;
    $("#oc-drill-nav").hidden = false;
    $("#oc-drill-title").textContent = t("drillTitles")[drillId] || "";
    $$(".drill-pane").forEach((p) => {
      p.hidden = p.id !== `drill-${drillId}`;
    });
    if (drillId === "iconGuide") renderIconGuideGrid();
  }

  function closeDrill() {
    state.activeDrill = null;
    $("#oc-drill-nav").hidden = true;
    $("#oc-view-drilldown").hidden = true;
    $("#oc-view-dashboard").hidden = state.activeTab !== "dashboard";
    $("#oc-view-settings").hidden = state.activeTab !== "settings";
  }

  function switchConsoleTab(tabId) {
    state.activeTab = tabId;
    $$("[data-console-tab]").forEach((b) => b.classList.toggle("active", b.dataset.consoleTab === tabId));
    closeDrill();
  }

  function renderClipboardPanel() {
    const panel = $("#omni-clip-panel");
    if (!panel) return;
    panel.hidden = !state.clipOpen;
    $("#oc-clip-btn").classList.toggle("active", state.clipOpen);
    if (!state.clipOpen) return;

    const listEl = $("#clip-items-list");
    const q = state.clipQuery.trim().toLowerCase();
    const filtered = state.clipItems.filter((item) => {
      if (state.clipCat !== "all" && item.cat !== state.clipCat) return false;
      if (q && !item.text.toLowerCase().includes(q) && !item.title.toLowerCase().includes(q)) return false;
      return true;
    });

    listEl.innerHTML = filtered
      .map(
        (item) => `
      <div class="clip-row">
        <div class="clip-row-top">
          <span>${item.cat === "color" ? `<span class="clip-swatch" style="background:${item.title};"></span>` : ""}<strong>${item.title}</strong></span>
          <code>${item.cat}</code>
        </div>
        <div>${item.text}</div>
        <div class="clip-row-actions">
          <button type="button" class="oc-mini-link" data-clip-act="copy" data-clip-id="${item.id}">${t("common.copy")}</button>
          <button type="button" class="oc-mini-link" data-clip-act="pin" data-clip-id="${item.id}">${state.lang === "zh" ? "桌面贴图" : "Pin"}</button>
          <button type="button" class="oc-mini-link" data-clip-act="ocr" data-clip-id="${item.id}">OCR</button>
        </div>
      </div>`
      )
      .join("");
  }

  function renderDrillDetails() {
    const wifiHost = $("#wifi-list-host");
    if (wifiHost) {
      wifiHost.innerHTML = WIFI_LIST.map(
        (w) => `
        <button type="button" class="oc-dev-row ${w.ssid === state.wifiSsid ? "active" : ""}" data-wifi-ssid="${w.ssid}">
          <span><strong>${w.ssid}</strong> · <small>${w.sec}</small></span>
          <span class="oc-dev-badge">${w.ssid === state.wifiSsid ? t("app.inUse") : w.rssi}</span>
        </button>`
      ).join("");
    }

    const startHost = $("#startup-items-list");
    if (startHost) {
      startHost.innerHTML = state.startupItems
        .map(
          (s) => `
        <button type="button" class="oc-dev-row ${s.on ? "active" : ""}" data-startup-id="${s.id}">
          <span><strong>${s.name}</strong><br/><small>${s.sig}</small></span>
          <span class="oc-dev-badge">${s.on ? "ON" : "OFF"}</span>
        </button>`
        )
        .join("");
    }
  }

  function syncDashboardControls() {
    $$("[data-app-scene]").forEach((b) => b.classList.toggle("active", b.dataset.appScene === state.sceneProfile));
    const cpuPct = state.sceneProfile === "eco" ? 6 : state.sceneProfile === "present" ? 14 : 11;
    const isChg = state.powerSource === "charging";
    const isPlug = state.powerSource === "pluggedIn";
    const wattage = isChg ? "28.4 W AC" : isPlug ? "9.9 W AC" : state.sceneProfile === "eco" ? "6.2 W" : "9.9 W";
    $("#tile-power-v").textContent = `${state.battery}%`;
    $("#tile-power-sub").textContent = wattage;
    $("#batt-card-pct").textContent = `${state.battery}%`;
    $("#app-batt-slider").value = state.battery;
    $("#app-lowpower-btn").classList.toggle("active", state.lowPowerMode);
    const acBtn = $("#oc-charge-btn");
    acBtn.classList.toggle("active", state.powerSource !== "battery");
    acBtn.textContent = isChg ? t("app.pwrCharging") : isPlug ? t("app.pwrPlugged") : t("app.pwrBattery");
    $("#pf-adapter").textContent = isChg ? "AC 38.3 W" : isPlug ? "AC 9.9 W" : "AC 0 W";
    $("#pf-system").textContent = `SYS ${state.sceneProfile === "eco" ? "6.2" : "9.9"} W`;
    $("#pf-battery").textContent = isChg ? "BAT +28.4 W" : isPlug ? "BAT 0 W" : "BAT -9.9 W";

    $("#tile-vitals-v").textContent = `${cpuPct}%`;
    $("#vitals-cpu-txt").textContent = `${cpuPct}%`;
    $("#cpu-ring-fill").setAttribute("stroke-dashoffset", String(Math.round(113 * (1 - cpuPct / 100))));

    $$("[data-sec-filter]").forEach((b) => b.classList.toggle("active", b.dataset.secFilter === state.sectionFilter));
    $$("[data-card-cat]").forEach((card) => {
      card.hidden = state.sectionFilter !== "all" && card.dataset.cardCat !== state.sectionFilter;
    });

    $$("[data-awake-mode]").forEach((b) => b.classList.toggle("active", b.dataset.awakeMode === state.awakeMode));
    $$("[data-awake-dur]").forEach((b) => b.classList.toggle("active", Number(b.dataset.awakeDur) === state.awakeMinutes));
    const awakeTag = $("#awake-status-tag");
    if (state.awakeMinutes === 0) {
      awakeTag.textContent = t("app.standby");
      awakeTag.classList.remove("awake-on");
    } else {
      const modeName = state.awakeMode === "display" ? t("app.awakeDisplay") : t("app.awakeLock");
      const durStr = state.awakeMinutes === -1 ? t("awakeInf") : `${state.awakeMinutes}m`;
      awakeTag.textContent = t("awakeActiveFmt", { mode: modeName, dur: durStr });
      awakeTag.classList.add("awake-on");
    }

    const volStr = state.muted ? (state.lang === "zh" ? "静音" : "Muted") : `${state.volume}%`;
    $("#audio-pct-txt").textContent = volStr;
    $("#tile-audio-v").textContent = volStr;
    $("#app-vol-slider").value = state.muted ? 0 : state.volume;
    $("#audio-mute-btn").classList.toggle("muted", state.muted);
    $("#app-mic-slider").value = state.micGain;
    $("#app-mic-mute-btn").classList.toggle("active", state.micMuted);
    $("#oc-mic-btn").classList.toggle("active", state.micMuted);

    const devLabels = { edifier: "EDIFIER M230", airpods: "AirPods Pro", speakers: t("app.builtinSpeaker") };
    $("#audio-dev-name").textContent = devLabels[state.audioDevice];
    $("#tile-audio-sub").textContent = devLabels[state.audioDevice];
    $$("[data-audio-dev]").forEach((b) => b.classList.toggle("active", b.dataset.audioDev === state.audioDevice));

    $("#bt-anc-label").textContent = t("ancStates")[state.btAnc];
    $$("[data-anc]").forEach((b) => b.classList.toggle("active", b.dataset.anc === state.btAnc));
    $$("[data-bt-id]").forEach((b) => b.classList.toggle("active", state.btConnected.has(b.dataset.btId)));

    $("#net-card-ssid").textContent = state.wifiSsid;
    $("#tile-net-sub").textContent = `${state.wifiSsid}${state.vpnConnected ? " · VPN" : ""}`;
    $("#vpn-toggle-btn").textContent = state.vpnConnected ? t("app.connected") : t("app.off");
    $("#vpn-proxy-txt").textContent = state.vpnConnected ? "HTTPS 127.0.0.1:1082" : "Direct";

    $$("[data-input-src]").forEach((b) => b.classList.toggle("active", b.dataset.inputSrc === state.inputSource));
    $("#app-caps-btn").classList.toggle("active", state.capsLock);
    $("#builtin-pct-txt").textContent = `${state.builtinBrightness}%`;
    $("#app-builtin-slider").value = state.builtinBrightness;
    $("#app-ddc-slider").value = state.ddcBrightness;
    $("#ddc-label").textContent = state.gammaMode ? `Studio 27 Gamma · ${state.ddcBrightness}%` : `Studio 27 DDC · ${state.ddcBrightness}%`;
    $("#app-gamma-btn").classList.toggle("active", state.gammaMode);

    const tr = TRACKS[state.trackIndex];
    $("#np-track").textContent = tr.title;
    $("#np-source").textContent = tr.source;
    $("#np-play").innerHTML = state.isPlaying ? "&#10074;&#10074;" : "&#9654;";
    $("#npd-title").textContent = tr.title;
    $("#npd-source").textContent = tr.source;
    $$("[data-np-src]").forEach((b) => b.classList.toggle("active", Number(b.dataset.npSrc) === state.trackIndex));

    $$("[data-app-style]").forEach((b) => b.classList.toggle("active", b.dataset.appStyle === state.primaryStyle));
    $$("[data-app-center]").forEach((b) => b.classList.toggle("active", b.dataset.appCenter === state.centerSlot));
    $$("[data-app-layout]").forEach((b) => b.classList.toggle("active", b.dataset.appLayout === state.layoutPreset));
    $$("[data-app-dock]").forEach((b) => b.classList.toggle("active", b.dataset.appDock === state.dockBackdrop));
    $$("[data-app-bottom]").forEach((b) => b.classList.toggle("active", b.dataset.appBottom === state.bottomStyle));
    $$("[data-app-cap]").forEach((b) => b.classList.toggle("active", state.capsules.has(b.dataset.appCap)));
    $$("[data-visual-id]").forEach((b) => b.classList.toggle("active", b.dataset.visualId === state.visualTheme));
    $$("[data-accent-id]").forEach((b) => b.classList.toggle("active", b.dataset.accentId === state.accentTheme));
    $$("[data-json-pid]").forEach((b) => b.classList.toggle("active", b.dataset.jsonPid === state.jsonPluginId));
    $("#set-glass-slider").value = state.glassIntensity;

    renderDrillDetails();
    renderClipboardPanel();
    syncConsoleColors();
    renderMenubarAndDock();
    if (state.activeDrill === "iconGuide") renderIconGuideGrid();
  }

  function renderSettingsControls() {
    const vGrid = $("#set-visual-grid");
    if (vGrid) {
      vGrid.innerHTML = VISUAL_THEMES.map(
        (v) => `
        <button type="button" class="oc-theme-swatch ${v.id === state.visualTheme ? "active" : ""}" data-visual-id="${v.id}">
          <span class="swatch-box" style="background:${v.grad};"></span>
          <span>${state.lang === "zh" ? v.zh : v.en}</span>
        </button>`
      ).join("");
    }

    const aBar = $("#set-accent-bar");
    if (aBar) {
      aBar.innerHTML = ACCENT_THEMES.map(
        (a) => `
        <button type="button" class="oc-accent-pill ${a.id === state.accentTheme ? "active" : ""}" data-accent-id="${a.id}">
          <span class="accent-dot" style="background:${a.light};"></span>
          <span>${state.lang === "zh" ? a.zh : a.en}</span>
        </button>`
      ).join("");
    }

    const capHost = $("#set-capsule-checks");
    if (capHost) {
      capHost.innerHTML = ALL_CAPSULES.map(
        (c) => `
        <button type="button" class="oc-cap-btn ${state.capsules.has(c.key) ? "active" : ""}" data-app-cap="${c.key}">
          ${state.lang === "zh" ? c.zh : c.en}
        </button>`
      ).join("");
    }

    const jBar = $("#set-json-bar");
    if (jBar) {
      jBar.innerHTML = JSON_PLUGINS.map(
        (p) => `
        <button type="button" class="oc-cap-btn ${p.id === state.jsonPluginId ? "active" : ""}" data-json-pid="${p.id}">
          <span class="accent-dot" style="background:${p.color};"></span>
          <span>${p.title}: ${p.value}</span>
        </button>`
      ).join("");
    }
  }

  function renderCommandDrawer() {
    const host = $("#oc-cmd-results");
    if (!host) return;
    const q = ($("#oc-cmd-input").value || "").trim().toLowerCase();
    const list = COMMAND_ACTIONS.filter((item) => {
      if (!q) return true;
      return item.zh.toLowerCase().includes(q) || item.en.toLowerCase().includes(q) || item.tag.includes(q);
    });
    host.innerHTML = list
      .map(
        (item) => `
        <button type="button" class="oc-cmd-item" data-exec-cmd="${item.id}">
          <span>${state.lang === "zh" ? item.zh : item.en}</span>
          <code>${item.tag}</code>
        </button>`
      )
      .join("");
  }

  function renderPrivacyTable() {
    const tbody = $("#privacy-table-body");
    if (!tbody) return;
    tbody.innerHTML = PRIVACY_ROWS.map(
      (r) => `
      <tr>
        <td><strong>${state.lang === "zh" ? r.zhPerm : r.enPerm}</strong></td>
        <td>${state.lang === "zh" ? r.zhUse : r.enUse}</td>
        <td>${state.lang === "zh" ? r.zhGuard : r.enGuard}</td>
      </tr>`
    ).join("");
  }

  function applyLanguage(lang) {
    state.lang = lang === "en" ? "en" : "zh";
    localStorage.setItem("torusLang", state.lang);
    document.documentElement.dataset.lang = state.lang;
    document.documentElement.lang = state.lang === "zh" ? "zh-CN" : "en";
    document.title = t("metaTitle");

    const verRaw = state.latestVersion.replace(/^v/, "");
    $$("[data-set-lang]").forEach((b) => b.classList.toggle("active", b.dataset.setLang === state.lang));
    $$("[data-i18n]").forEach((el) => {
      el.textContent = t(el.dataset.i18n, { ver: state.latestVersion, verRaw });
    });
    $$("[data-i18n-title]").forEach((el) => {
      el.title = t(el.dataset.i18nTitle);
    });
    $$("[data-i18n-placeholder]").forEach((el) => {
      el.placeholder = t(el.dataset.i18nPlaceholder);
    });

    const isZh = state.lang === "zh";
    const guideLink = $("#footer-guide-link");
    if (guideLink) {
      guideLink.href = isZh
        ? "https://github.com/LunvexAI/Torus/blob/main/docs/zh-Hans/INSTALL_GUIDE.md"
        : "https://github.com/LunvexAI/Torus/blob/main/docs/INSTALL_GUIDE.md";
    }

    renderSettingsControls();
    renderCommandDrawer();
    renderPrivacyTable();
    syncDashboardControls();
    if (state.activeDrill) {
      $("#oc-drill-title").textContent = t("drillTitles")[state.activeDrill] || "";
    }
  }

  async function fetchLatestRelease() {
    try {
      const resp = await fetch("https://api.github.com/repos/LunvexAI/Torus/releases/latest", {
        headers: { Accept: "application/vnd.github+json" },
      });
      if (!resp.ok) return;
      const data = await resp.json();
      if (!data || !data.tag_name) return;
      state.latestVersion = data.tag_name.startsWith("v") ? data.tag_name : `v${data.tag_name}`;
      const dmgAsset = (data.assets || []).find((a) => a.name && a.name.endsWith(".dmg"));
      if (dmgAsset && dmgAsset.browser_download_url) state.latestDmgUrl = dmgAsset.browser_download_url;
      else if (data.html_url) state.latestDmgUrl = data.html_url;
      $("#dl-dmg-btn").href = state.latestDmgUrl;
      applyLanguage(state.lang);
    } catch (_) {}
  }

  function bindEvents() {
    $$("[data-theme-mode]").forEach((b) => b.addEventListener("click", () => applyTheme(b.dataset.themeMode)));
    $$("[data-set-lang]").forEach((b) => b.addEventListener("click", () => applyLanguage(b.dataset.setLang)));

    const togglePopover = () => {
      state.isPopoverOpen = !state.isPopoverOpen;
      $("#omni-console").classList.toggle("collapsed", !state.isPopoverOpen);
    };
    $("#mb-primary-trigger").addEventListener("click", togglePopover);
    $("#dock-torus-tile").addEventListener("click", togglePopover);

    $("#mb-capsules").addEventListener("click", (e) => {
      const btn = e.target.closest("[data-cap-action]");
      if (!btn) return;
      const act = btn.dataset.capAction;
      if (act === "clipboard") {
        state.clipOpen = !state.clipOpen;
        renderClipboardPanel();
      } else if (act === "mic") {
        state.micMuted = !state.micMuted;
        showToast(state.micMuted ? t("toastMicMuted") : t("toastMicUnmuted"));
        syncDashboardControls();
      } else if (act === "nowPlaying") openDrill("nowPlayingDetails");
      else if (act === "vitals") openDrill("vitalsDetails");
      else if (act === "network") openDrill("networkDetails");
      else if (act === "battery") openDrill("batteryDetails");
      else if (act === "plugin") switchConsoleTab("settings");
    });

    $$("[data-console-tab]").forEach((btn) =>
      btn.addEventListener("click", () => switchConsoleTab(btn.dataset.consoleTab))
    );
    $("#oc-gear-btn").addEventListener("click", () => switchConsoleTab(state.activeTab === "settings" ? "dashboard" : "settings"));
    $("#footer-settings-btn").addEventListener("click", () => switchConsoleTab("settings"));
    $("#footer-guide-btn").addEventListener("click", () => openDrill("iconGuide"));
    $("#footer-quit-btn").addEventListener("click", togglePopover);

    document.addEventListener("click", (e) => {
      const btn = e.target.closest("[data-drill]");
      if (!btn) return;
      openDrill(btn.dataset.drill);
    });
    $("#oc-drill-back").addEventListener("click", closeDrill);

    $("#vitals-subtab-bar").addEventListener("click", (e) => {
      const btn = e.target.closest("[data-vsub]");
      if (!btn) return;
      state.vitalsSubTab = btn.dataset.vsub;
      $$("#vitals-subtab-bar .oc-seg-btn").forEach((b) => b.classList.toggle("active", b === btn));
      $("#vitals-hw-pane").hidden = state.vitalsSubTab !== "hw";
      $("#vitals-startup-pane").hidden = state.vitalsSubTab !== "startup";
    });
    $("#startup-items-list").addEventListener("click", (e) => {
      const row = e.target.closest("[data-startup-id]");
      if (!row) return;
      const item = state.startupItems.find((x) => x.id === row.dataset.startupId);
      if (item) item.on = !item.on;
      renderDrillDetails();
    });

    $("#wifi-list-host").addEventListener("click", (e) => {
      const row = e.target.closest("[data-wifi-ssid]");
      if (!row) return;
      state.wifiSsid = row.dataset.wifiSsid;
      syncDashboardControls();
    });
    $("#run-net-diag-btn").addEventListener("click", () => {
      $("#net-diag-result").hidden = false;
      showToast(t("toastDiagDone"));
    });

    $("#smc-limit-slider").addEventListener("input", (e) => {
      state.smcLimit = Number(e.target.value);
      $("#smc-limit-val").textContent = `${state.smcLimit}%`;
    });

    $("#oc-cmd-btn").addEventListener("click", () => {
      const drawer = $("#oc-cmd-drawer");
      drawer.hidden = !drawer.hidden;
      $("#oc-cmd-btn").classList.toggle("active", !drawer.hidden);
      if (!drawer.hidden) {
        renderCommandDrawer();
        $("#oc-cmd-input").focus();
      }
    });
    $("#oc-cmd-input").addEventListener("input", renderCommandDrawer);
    $("#oc-cmd-results").addEventListener("click", (e) => {
      const btn = e.target.closest("[data-exec-cmd]");
      if (!btn) return;
      const cmd = btn.dataset.execCmd;
      if (cmd === "awake1h") state.awakeMinutes = 60;
      else if (cmd === "awakeOff") state.awakeMinutes = 0;
      else if (cmd === "toggleMute") state.muted = !state.muted;
      else if (cmd === "airpods") {
        state.audioDevice = "airpods";
        showToast(t("toastAirPods"));
      } else if (cmd === "wide") {
        state.layoutPreset = "wideDual";
        switchConsoleTab("dashboard");
      } else if (cmd === "clip") state.clipOpen = true;
      else if (cmd === "aurora") state.visualTheme = "aurora";
      else if (cmd === "classic") {
        state.visualTheme = "classic";
        state.accentTheme = "cobalt";
      }
      $("#oc-cmd-drawer").hidden = true;
      $("#oc-cmd-btn").classList.remove("active");
      syncDashboardControls();
    });

    $("#oc-clip-btn").addEventListener("click", () => {
      state.clipOpen = !state.clipOpen;
      renderClipboardPanel();
    });
    $("#open-clip-panel-btn").addEventListener("click", () => {
      state.clipOpen = true;
      renderClipboardPanel();
    });
    $("#close-clip-panel-btn").addEventListener("click", () => {
      state.clipOpen = false;
      renderClipboardPanel();
    });
    $("#clip-search-input").addEventListener("input", (e) => {
      state.clipQuery = e.target.value;
      renderClipboardPanel();
    });
    $("#clip-cat-bar").addEventListener("click", (e) => {
      const btn = e.target.closest("[data-clip-cat]");
      if (!btn) return;
      state.clipCat = btn.dataset.clipCat;
      $$("#clip-cat-bar .oc-dur-btn").forEach((b) => b.classList.toggle("active", b === btn));
      renderClipboardPanel();
    });
    $("#clip-items-list").addEventListener("click", async (e) => {
      const btn = e.target.closest("[data-clip-act]");
      if (!btn) return;
      const item = state.clipItems.find((x) => x.id === btn.dataset.clipId);
      if (!item) return;
      if (btn.dataset.clipAct === "copy") {
        try {
          await navigator.clipboard.writeText(item.text);
        } catch (_) {}
        showToast(`${t("common.copied")}: ${item.title}`);
      } else if (btn.dataset.clipAct === "pin") {
        $("#pin-body-content").textContent = item.text;
        $("#omni-pin-window").hidden = false;
      } else if (btn.dataset.clipAct === "ocr") {
        $("#clip-ocr-text").textContent = item.ocr;
        $("#clip-ocr-box").hidden = false;
      }
    });
    $("#close-pin-btn").addEventListener("click", () => {
      $("#omni-pin-window").hidden = true;
    });

    $("#oc-mic-btn").addEventListener("click", () => {
      state.micMuted = !state.micMuted;
      showToast(state.micMuted ? t("toastMicMuted") : t("toastMicUnmuted"));
      syncDashboardControls();
    });
    $("#app-mic-mute-btn").addEventListener("click", () => {
      state.micMuted = !state.micMuted;
      syncDashboardControls();
    });
    $("#app-mic-slider").addEventListener("input", (e) => {
      state.micGain = Number(e.target.value);
    });
    $("#oc-charge-btn").addEventListener("click", () => {
      if (state.powerSource === "charging") {
        state.powerSource = "pluggedIn";
        showToast(t("toastPluggedOn"));
      } else if (state.powerSource === "pluggedIn") {
        state.powerSource = "battery";
        showToast(t("toastChargingOff"));
      } else {
        state.powerSource = "charging";
        showToast(t("toastChargingOn"));
      }
      syncDashboardControls();
    });

    $("#app-batt-slider").addEventListener("input", (e) => {
      state.battery = Number(e.target.value);
      if (state.battery <= 20 && state.awakeMinutes !== 0) {
        state.awakeMinutes = 0;
        showToast(t("toastLowBattCutoff"));
      }
      syncDashboardControls();
    });
    $("#app-lowpower-btn").addEventListener("click", () => {
      state.lowPowerMode = !state.lowPowerMode;
      syncDashboardControls();
    });

    $$("[data-app-scene]").forEach((b) =>
      b.addEventListener("click", () => {
        state.sceneProfile = b.dataset.appScene;
        if (state.sceneProfile === "present") {
          state.awakeMode = "display";
          state.awakeMinutes = -1;
          showToast(t("toastScenePresent"));
        } else if (state.sceneProfile === "eco") {
          state.awakeMinutes = 0;
          showToast(t("toastSceneEco"));
        } else showToast(t("toastSceneDesk"));
        syncDashboardControls();
      })
    );
    $("#oc-rule-btn").addEventListener("click", () => showToast(t("toastRulesInfo")));
    $$("[data-sec-filter]").forEach((b) =>
      b.addEventListener("click", () => {
        state.sectionFilter = b.dataset.secFilter;
        syncDashboardControls();
      })
    );

    $$("[data-awake-mode]").forEach((b) =>
      b.addEventListener("click", () => {
        state.awakeMode = b.dataset.awakeMode;
        if (state.awakeMinutes === 0) state.awakeMinutes = 60;
        syncDashboardControls();
      })
    );
    $$("[data-awake-dur]").forEach((b) =>
      b.addEventListener("click", () => {
        const val = Number(b.dataset.awakeDur);
        state.awakeMinutes = state.awakeMinutes === val && val !== 0 ? 0 : val;
        syncDashboardControls();
      })
    );

    $("#app-vol-slider").addEventListener("input", (e) => {
      state.volume = Number(e.target.value);
      state.muted = state.volume === 0;
      syncDashboardControls();
    });
    $("#vol-minus-btn").addEventListener("click", () => {
      state.volume = Math.max(0, state.volume - 5);
      state.muted = state.volume === 0;
      syncDashboardControls();
    });
    $("#vol-plus-btn").addEventListener("click", () => {
      state.volume = Math.min(100, state.volume + 5);
      state.muted = false;
      syncDashboardControls();
    });
    $("#audio-mute-btn").addEventListener("click", () => {
      state.muted = !state.muted;
      syncDashboardControls();
    });
    $("#audio-device-list").addEventListener("click", (e) => {
      const btn = e.target.closest("[data-audio-dev]");
      if (!btn) return;
      state.audioDevice = btn.dataset.audioDev;
      if (state.audioDevice === "airpods") showToast(t("toastAirPods"));
      syncDashboardControls();
    });
    $("#np-prev").addEventListener("click", () => {
      state.trackIndex = (state.trackIndex + TRACKS.length - 1) % TRACKS.length;
      state.isPlaying = true;
      syncDashboardControls();
    });
    $("#np-next").addEventListener("click", () => {
      state.trackIndex = (state.trackIndex + 1) % TRACKS.length;
      state.isPlaying = true;
      syncDashboardControls();
    });
    $("#np-play").addEventListener("click", () => {
      state.isPlaying = !state.isPlaying;
      syncDashboardControls();
    });
    $("#npd-progress").addEventListener("input", (e) => {
      const sec = Number(e.target.value);
      const m = String(Math.floor(sec / 60)).padStart(2, "0");
      const s = String(sec % 60).padStart(2, "0");
      $("#npd-cur").textContent = `${m}:${s}`;
    });
    $("#npd-source-chips").addEventListener("click", (e) => {
      const btn = e.target.closest("[data-np-src]");
      if (!btn) return;
      state.trackIndex = Number(btn.dataset.npSrc);
      state.isPlaying = true;
      syncDashboardControls();
    });

    $("#bt-anc-bar").addEventListener("click", (e) => {
      const btn = e.target.closest("[data-anc]");
      if (!btn) return;
      state.btAnc = btn.dataset.anc;
      syncDashboardControls();
    });
    $("#bt-peripherals-list").addEventListener("click", (e) => {
      const btn = e.target.closest("[data-bt-id]");
      if (!btn) return;
      const id = btn.dataset.btId;
      if (state.btConnected.has(id)) state.btConnected.delete(id);
      else state.btConnected.add(id);
      syncDashboardControls();
    });

    $("#input-source-bar").addEventListener("click", (e) => {
      const btn = e.target.closest("[data-input-src]");
      if (!btn) return;
      state.inputSource = btn.dataset.inputSrc;
      syncDashboardControls();
    });
    $("#app-caps-btn").addEventListener("click", () => {
      state.capsLock = !state.capsLock;
      syncDashboardControls();
    });
    $("#app-builtin-slider").addEventListener("input", (e) => {
      state.builtinBrightness = Number(e.target.value);
      $("#builtin-pct-txt").textContent = `${state.builtinBrightness}%`;
    });
    $("#app-ddc-slider").addEventListener("input", (e) => {
      state.ddcBrightness = Number(e.target.value);
      syncDashboardControls();
    });
    $("#app-gamma-btn").addEventListener("click", () => {
      state.gammaMode = !state.gammaMode;
      showToast(state.gammaMode ? t("toastGamma") : t("toastDDC"));
      syncDashboardControls();
    });
    $("#vpn-toggle-btn").addEventListener("click", () => {
      state.vpnConnected = !state.vpnConnected;
      syncDashboardControls();
    });
    $("#oc-copy-ip").addEventListener("click", async () => {
      try {
        await navigator.clipboard.writeText("192.168.1.4");
      } catch (_) {}
      showToast(t("toastCopiedIP"));
    });

    $$("[data-app-style]").forEach((b) =>
      b.addEventListener("click", () => {
        state.primaryStyle = b.dataset.appStyle;
        syncDashboardControls();
      })
    );
    $("#set-center-bar").addEventListener("click", (e) => {
      const btn = e.target.closest("[data-app-center]");
      if (!btn) return;
      state.centerSlot = btn.dataset.appCenter;
      syncDashboardControls();
    });
    $$("[data-app-layout]").forEach((b) =>
      b.addEventListener("click", () => {
        state.layoutPreset = b.dataset.appLayout;
        syncDashboardControls();
      })
    );
    $("#set-dock-bar").addEventListener("click", (e) => {
      const btn = e.target.closest("[data-app-dock]");
      if (!btn) return;
      state.dockBackdrop = btn.dataset.appDock;
      syncDashboardControls();
    });
    $("#set-visual-grid").addEventListener("click", (e) => {
      const btn = e.target.closest("[data-visual-id]");
      if (!btn) return;
      state.visualTheme = btn.dataset.visualId;
      syncDashboardControls();
    });
    $("#set-accent-bar").addEventListener("click", (e) => {
      const btn = e.target.closest("[data-accent-id]");
      if (!btn) return;
      state.accentTheme = btn.dataset.accentId;
      state.visualTheme = "classic";
      syncDashboardControls();
    });
    $("#set-glass-slider").addEventListener("input", (e) => {
      state.glassIntensity = Number(e.target.value);
      syncConsoleColors();
    });
    $$("[data-app-bottom]").forEach((b) =>
      b.addEventListener("click", () => {
        state.bottomStyle = b.dataset.appBottom;
        syncDashboardControls();
      })
    );
    $("#set-capsule-checks").addEventListener("click", (e) => {
      const btn = e.target.closest("[data-app-cap]");
      if (!btn) return;
      const cap = btn.dataset.appCap;
      if (state.capsules.has(cap)) state.capsules.delete(cap);
      else state.capsules.add(cap);
      syncDashboardControls();
    });
    $$("[data-cap-preset]").forEach((b) =>
      b.addEventListener("click", () => {
        const p = b.dataset.capPreset;
        if (p === "minimal") state.capsules = new Set();
        else if (p === "dev") state.capsules = new Set(["cpu", "gpu", "memory", "network", "plugin"]);
        else state.capsules = new Set(ALL_CAPSULES.map((x) => x.key));
        syncDashboardControls();
      })
    );
    $("#set-json-bar").addEventListener("click", (e) => {
      const btn = e.target.closest("[data-json-pid]");
      if (!btn) return;
      state.jsonPluginId = btn.dataset.jsonPid;
      state.capsules.add("plugin");
      syncDashboardControls();
    });

    $("#stage-shortcuts").addEventListener("click", (e) => {
      const btn = e.target.closest("[data-quick-demo]");
      if (!btn) return;
      const act = btn.dataset.quickDemo;
      if (act === "wide") {
        state.layoutPreset = "wideDual";
        switchConsoleTab("dashboard");
      } else if (act === "clip") {
        state.clipOpen = true;
      } else if (act === "playing") {
        openDrill("nowPlayingDetails");
      } else if (act === "airpods") {
        state.audioDevice = "airpods";
        showToast(t("toastAirPods"));
      } else if (act === "allCaps") {
        state.capsules = new Set(ALL_CAPSULES.map((x) => x.key));
      }
      syncDashboardControls();
    });

    document.addEventListener("click", async (e) => {
      const btn = e.target.closest("[data-copy-target]");
      if (!btn) return;
      const target = document.getElementById(btn.dataset.copyTarget);
      if (!target) return;
      try {
        await navigator.clipboard.writeText(target.textContent);
        btn.textContent = t("common.copied");
        setTimeout(() => {
          btn.textContent = t("common.copy");
        }, 1600);
      } catch (_) {}
    });
  }

  function init() {
    applyTheme(state.themeMode);
    applyLanguage(state.lang);
    bindEvents();
    fetchLatestRelease();
  }

  init();
})();
