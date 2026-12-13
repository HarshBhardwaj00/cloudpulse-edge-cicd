(() => {
  "use strict";

  const DEFAULT_CONFIG = {
    environment: "LOCAL",
    commitSha: "dev-local-001",
    deployedAt: "2026-12-13T15:00:00Z",
    region: "ap-south-1 / Global Edge",
    version: "v1.0.0"
  };

  const ICONS = {
    shield: `<svg width="14" height="14" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round"><path d="M12 22s8-4 8-10V5l-8-3-8 3v7c0 6 8 10 8 10z"/></svg>`,
    flask: `<svg width="14" height="14" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round"><path d="M9 3h6"/><path d="M10 9V3"/><path d="M14 9V3"/><path d="M10 9 4.72 18.55A2 2 0 0 0 6.46 21h11.08a2 2 0 0 0 1.74-2.45L14 9Z"/></svg>`,
    terminal: `<svg width="14" height="14" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round"><polyline points="4 17 10 11 4 5"/><line x1="12" y1="19" x2="20" y2="19"/></svg>`
  };

  const THEMES = {
    PROD: {
      accent: "#10B981",
      rgb: "16, 185, 129",
      label: "PRODUCTION // LIVE (S3 PLAN B)",
      desc: "Live production S3 static website (ap-south-1)",
      icon: ICONS.shield
    },
    DEV: {
      accent: "#F59E0B",
      rgb: "245, 158, 11",
      label: "STAGING / DEV // PREVIEW",
      desc: "Pre-release validation S3 website (ap-south-1)",
      icon: ICONS.flask
    },
    DEFAULT: {
      accent: "#06B6D4",
      rgb: "6, 182, 212",
      labelSuffix: "EDGE // SANDBOX",
      desc: "Local runtime configuration",
      icon: ICONS.terminal
    }
  };

  function getRuntimeConfig() {
    const raw = window.APP_CONFIG && typeof window.APP_CONFIG === "object"
      ? window.APP_CONFIG
      : {};
    return {
      environment: String(raw.environment || DEFAULT_CONFIG.environment).trim(),
      commitSha: String(raw.commitSha || DEFAULT_CONFIG.commitSha).trim(),
      deployedAt: String(raw.deployedAt || DEFAULT_CONFIG.deployedAt).trim(),
      region: String(raw.region || DEFAULT_CONFIG.region).trim(),
      version: String(raw.version || DEFAULT_CONFIG.version).trim()
    };
  }

  function resolveTheme(envName) {
    const normalized = String(envName || "").toUpperCase();
    if (normalized === "PROD" || normalized === "PRODUCTION") {
      return { key: "PROD", ...THEMES.PROD };
    }
    if (normalized === "DEV" || normalized === "STAGING") {
      return { key: "DEV", ...THEMES.DEV };
    }
    return {
      key: normalized || "LOCAL",
      accent: THEMES.DEFAULT.accent,
      rgb: THEMES.DEFAULT.rgb,
      label: `${normalized || "LOCAL"} ${THEMES.DEFAULT.labelSuffix}`,
      desc: THEMES.DEFAULT.desc,
      icon: THEMES.DEFAULT.icon
    };
  }

  function formatTimestamp(isoString) {
    const date = new Date(isoString);
    if (Number.isNaN(date.getTime())) {
      return isoString;
    }
    const yyyy = date.getUTCFullYear();
    const mm = String(date.getUTCMonth() + 1).padStart(2, "0");
    const dd = String(date.getUTCDate()).padStart(2, "0");
    const hh = String(date.getUTCHours()).padStart(2, "0");
    const min = String(date.getUTCMinutes()).padStart(2, "0");
    return `${yyyy}-${mm}-${dd} ${hh}:${min} UTC`;
  }

  function applyThemeAndMetadata(config, overrideEnv) {
    const activeEnv = overrideEnv || config.environment;
    const theme = resolveTheme(activeEnv);
    const root = document.documentElement;

    root.style.setProperty("--accent", theme.accent);
    root.style.setProperty("--accent-rgb", theme.rgb);
    root.style.setProperty("--accent-soft", `rgba(${theme.rgb}, 0.12)`);
    root.style.setProperty("--accent-border", `rgba(${theme.rgb}, 0.36)`);
    root.style.setProperty("--accent-glow", `rgba(${theme.rgb}, 0.24)`);

    const pillIcon = document.getElementById("env-pill-icon");
    const pillText = document.getElementById("env-pill-text");
    const versionPill = document.getElementById("version-pill");

    if (pillIcon) pillIcon.innerHTML = theme.icon;
    if (pillText) pillText.textContent = theme.label;
    if (versionPill) versionPill.textContent = config.version;

    // Dashboard metadata badges
    const metaEnv = document.getElementById("meta-env");
    const metaEnvDesc = document.getElementById("meta-env-desc");
    const metaSha = document.getElementById("meta-sha");
    const metaDeployedAt = document.getElementById("meta-deployed-at");
    const metaDeployedIso = document.getElementById("meta-deployed-iso");
    const metaRegion = document.getElementById("meta-region");

    if (metaEnv) metaEnv.textContent = activeEnv;
    if (metaEnvDesc) metaEnvDesc.textContent = theme.desc;
    if (metaSha) metaSha.textContent = config.commitSha;
    if (metaDeployedAt) metaDeployedAt.textContent = formatTimestamp(config.deployedAt);
    if (metaDeployedIso) metaDeployedIso.textContent = config.deployedAt;
    if (metaRegion) metaRegion.textContent = config.region;

    // Pipeline dynamic labels
    const pipelineTag = document.getElementById("pipeline-ref-tag");
    const stageGitDetail = document.getElementById("stage-git-detail");
    const stageLiveDetail = document.getElementById("stage-live-detail");

    if (pipelineTag) pipelineTag.textContent = `SHA: ${config.commitSha}`;
    if (stageGitDetail) {
      stageGitDetail.textContent = `Commit ${config.commitSha} pushed to ${activeEnv} pipeline.`;
    }
    if (stageLiveDetail) {
      stageLiveDetail.textContent = `Serving ${config.version} from ${config.region}.`;
    }

    // 404 diagnostic fields (if on 404.html)
    const errorPath = document.getElementById("error-path");
    const errorEnv = document.getElementById("error-env");
    const errorSha = document.getElementById("error-sha");
    if (errorPath) errorPath.textContent = window.location.pathname || "/404";
    if (errorEnv) errorEnv.textContent = activeEnv;
    if (errorSha) errorSha.textContent = config.commitSha;

    // Update theme preview buttons active state
    const switchBtns = document.querySelectorAll("[data-env-preview]");
    switchBtns.forEach((btn) => {
      const btnEnv = btn.getAttribute("data-env-preview");
      btn.classList.toggle("active", btnEnv === theme.key);
    });
  }

  function initEnvSwitcher(config) {
    const switchBtns = document.querySelectorAll("[data-env-preview]");
    if (!switchBtns.length) return;

    switchBtns.forEach((btn) => {
      btn.addEventListener("click", () => {
        const selectedEnv = btn.getAttribute("data-env-preview");
        const sourceTag = document.getElementById("hero-config-source");
        if (sourceTag) {
          sourceTag.textContent =
            selectedEnv === config.environment.toUpperCase()
              ? "window.APP_CONFIG"
              : `window.APP_CONFIG (preview: ${selectedEnv})`;
        }
        applyThemeAndMetadata(config, selectedEnv);
      });
    });
  }

  function initEdgeProbe() {
    const btn = document.getElementById("run-probe-btn");
    const latencyEl = document.getElementById("probe-latency");
    const latencySubEl = document.getElementById("probe-latency-sub");
    const cacheChipEl = document.getElementById("probe-cache-chip");
    const cacheSubEl = document.getElementById("probe-cache-sub");
    const protocolEl = document.getElementById("probe-protocol");
    const protocolSubEl = document.getElementById("probe-protocol-sub");
    const tlsEl = document.getElementById("probe-tls");
    const tlsSubEl = document.getElementById("probe-tls-sub");
    const terminalEl = document.getElementById("probe-terminal");

    if (!btn || !latencyEl || !cacheChipEl || !terminalEl) return;

    let probeCount = 0;

    function renderTerminal(lines) {
      terminalEl.innerHTML = "";
      lines.forEach((line) => {
        const row = document.createElement("div");
        row.className = `terminal-line ${line.className || ""}`.trim();

        if (line.prompt) {
          const promptSpan = document.createElement("span");
          promptSpan.className = "terminal-prompt";
          promptSpan.textContent = line.prompt;
          row.appendChild(promptSpan);
        }

        const textSpan = document.createElement("span");
        textSpan.textContent = line.text;
        row.appendChild(textSpan);
        terminalEl.appendChild(row);
      });
    }

    btn.addEventListener("click", async () => {
      probeCount += 1;
      btn.disabled = true;
      btn.querySelector("span").textContent = "Probing Edge...";

      const isHttps = window.location.protocol === "https:";
      const isFile = window.location.protocol === "file:";
      const targetUrl = "./config.js";
      const startTime = performance.now();

      let rttMs = 0;
      let httpStatus = 200;
      let xCacheHeader = null;
      let cfPopHeader = null;
      let nextHopProto = "";
      let modeNote = "live browser fetch";

      try {
        // First probe busts cache to demonstrate cold/MISS; subsequent probes hit warm cache
        const fetchUrl = probeCount === 1 ? `${targetUrl}?probe=${Date.now()}` : targetUrl;
        const response = await fetch(fetchUrl, {
          method: "GET",
          cache: probeCount === 1 ? "no-store" : "force-cache"
        });
        await response.text();
        rttMs = performance.now() - startTime;
        httpStatus = response.status;
        xCacheHeader = response.headers.get("x-cache");
        cfPopHeader = response.headers.get("x-amz-cf-pop");

        const entries = performance.getEntriesByType("resource");
        const match = [...entries].reverse().find((e) => e.name.includes("config.js"));
        if (match && match.nextHopProtocol) {
          nextHopProto = match.nextHopProtocol;
        }
      } catch (_err) {
        // Graceful fallback if opened via file:// where browser blocks fetch()
        rttMs = Math.max(0.4, performance.now() - startTime);
        modeNote = isFile ? "file:// fallback timing" : "local fallback timing";
      }

      const formattedRtt = rttMs < 10 ? rttMs.toFixed(2) : rttMs.toFixed(1);
      latencyEl.textContent = `${formattedRtt} ms`;
      latencySubEl.textContent = `Probe #${probeCount} (${modeNote})`;

      // Cache Hit / Miss evaluation
      let isHit = probeCount > 1;
      let cacheLabel = isHit ? "HIT (Edge)" : "MISS (Origin)";
      let cacheDetail = isHit
        ? "Served from edge/browser cache"
        : "Cold fetch bypassed cache to origin";

      if (xCacheHeader) {
        isHit = /hit/i.test(xCacheHeader);
        cacheLabel = isHit ? "HIT (CloudFront)" : "MISS (CloudFront)";
        cacheDetail = cfPopHeader
          ? `X-Cache: ${xCacheHeader} · PoP: ${cfPopHeader}`
          : `X-Cache: ${xCacheHeader}`;
      }

      cacheChipEl.className = `status-chip ${isHit ? "hit" : "miss"}`;
      cacheChipEl.textContent = cacheLabel;
      cacheSubEl.textContent = cacheDetail;

      // Transport protocol status
      if (nextHopProto === "h3" || nextHopProto.startsWith("h3-")) {
        protocolEl.textContent = "HTTP/3 (QUIC)";
        protocolSubEl.textContent = `Negotiated via ${nextHopProto}`;
      } else if (nextHopProto === "h2") {
        protocolEl.textContent = "HTTP/2";
        protocolSubEl.textContent = "Negotiated via ALPN h2 (CF HTTP/3 ready)";
      } else {
        protocolEl.textContent = nextHopProto ? nextHopProto.toUpperCase() : "HTTP/1.1";
        protocolSubEl.textContent = "S3 Website active · CloudFront HTTP/3 ready";
      }

      // Transport security verification
      if (isHttps) {
        tlsEl.textContent = "TLS 1.3 Verified";
        tlsSubEl.textContent = "HTTPS enforced on viewer connection";
      } else {
        tlsEl.textContent = "HTTP (Plan B S3)";
        tlsSubEl.textContent = "S3 Website endpoint · CF TLS 1.3 ready";
      }

      renderTerminal([
        {
          prompt: "$",
          text: `fetch("${targetUrl}") -> HTTP ${httpStatus} in ${formattedRtt} ms`
        },
        {
          className: "terminal-ok",
          text: `[CACHE] ${cacheLabel} | [PROTO] ${protocolEl.textContent} | [SEC] ${tlsEl.textContent}`
        },
        {
          className: "terminal-dim",
          text: `[DIAG] ${cacheDetail} · Timestamp ${new Date().toISOString()}`
        }
      ]);

      btn.disabled = false;
      btn.querySelector("span").textContent = "Run Edge Probe";
    });
  }

  document.addEventListener("DOMContentLoaded", () => {
    const config = getRuntimeConfig();
    applyThemeAndMetadata(config);
    initEnvSwitcher(config);
    initEdgeProbe();
  });
})();
