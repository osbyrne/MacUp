import { useEffect, useState } from "react";
import * as stylex from "@stylexjs/stylex";
import { Effect } from "effect";

const mobile = "@media (max-width: 680px)";
const dark = "@media (prefers-color-scheme: dark)";

const styles = stylex.create({
  shell: {
    minHeight: "100vh",
    display: "flex",
    flexDirection: "column",
  },
  page: {
    flex: 1,
    display: "flex",
    flexDirection: "column",
    alignItems: "center",
    padding: "48px 20px 64px",
  },
  container: {
    width: "100%",
    maxWidth: "760px",
    display: "flex",
    flexDirection: "column",
    gap: "64px",
  },
  hero: {
    display: "flex",
    flexDirection: "column",
    alignItems: "center",
    textAlign: "center",
    gap: "20px",
    paddingTop: "48px",
    paddingBottom: "16px",
  },
  iconWrap: {
    width: "112px",
    height: "112px",
    borderRadius: "28px",
    filter: "var(--icon-shadow)",
  },
  iconImg: {
    width: "100%",
    height: "100%",
    display: "block",
  },
  badge: {
    display: "inline-flex",
    alignItems: "center",
    gap: "8px",
    padding: "6px 14px",
    borderRadius: "999px",
    fontSize: "13px",
    fontWeight: 600,
    color: "var(--badge-text)",
    backgroundColor: "var(--surface-glass)",
    borderWidth: "1px",
    borderStyle: "solid",
    borderColor: "var(--surface-border)",
    backdropFilter: "blur(16px)",
    boxShadow: "var(--badge-shadow)",
  },
  title: {
    fontSize: "clamp(2.5rem, 6vw, 3.75rem)",
    fontWeight: 700,
    letterSpacing: "-0.03em",
    lineHeight: 1.05,
    color: "var(--text-primary)",
  },
  subtitle: {
    maxWidth: "560px",
    fontSize: "18px",
    lineHeight: 1.55,
    color: "var(--text-secondary)",
  },
  ctaRow: {
    display: "flex",
    flexWrap: "wrap",
    alignItems: "flex-start",
    justifyContent: "center",
    gap: "14px",
    paddingTop: "4px",
  },
  nixGroup: {
    display: "flex",
    flexDirection: "column",
    alignItems: "center",
    gap: "6px",
  },
  nixSubtext: {
    fontSize: "13px",
    fontWeight: 500,
    color: {
      default: "#464866",
      [dark]: "#c4c9eb",
      ":hover": {
        default: "#141420",
        [dark]: "#ffffff",
      },
    },
    textDecoration: {
      default: "none",
      ":hover": "underline",
    },
  },
  downloadButton: {
    display: "inline-flex",
    alignItems: "center",
    gap: "10px",
    padding: "14px 26px",
    borderRadius: "999px",
    backgroundColor: {
      default: "var(--accent)",
      ":hover": "var(--accent-hover)",
    },
    color: "#ffffff",
    fontSize: "15px",
    fontWeight: 600,
    textDecoration: "none",
    boxShadow: {
      default: "var(--accent-shadow)",
      ":hover": "var(--accent-shadow-hover)",
    },
    transform: {
      default: "translateY(0)",
      ":hover": "translateY(-1px)",
    },
    transition: "transform 160ms ease, box-shadow 160ms ease, background-color 160ms ease",
  },
  nixButton: {
    display: "inline-flex",
    alignItems: "center",
    gap: "10px",
    padding: "14px 24px",
    borderRadius: "999px",
    backgroundColor: {
      default: "var(--surface-glass)",
      ":hover": {
        default: "rgba(255, 255, 255, 0.9)",
        [dark]: "rgba(30, 41, 59, 0.85)",
      },
    },
    borderWidth: "1px",
    borderStyle: "solid",
    borderColor: "var(--surface-border)",
    backdropFilter: "blur(16px)",
    color: "var(--text-primary)",
    fontSize: "15px",
    fontWeight: 600,
    textDecoration: "none",
    boxShadow: "var(--surface-shadow)",
    transform: {
      default: "translateY(0)",
      ":hover": "translateY(-1px)",
    },
    transition: "transform 160ms ease, box-shadow 160ms ease, background-color 160ms ease",
  },
  sections: {
    width: "100%",
    maxWidth: "620px",
    marginInline: "auto",
    display: "flex",
    flexDirection: "column",
    gap: "48px",
    paddingBlock: "16px",
  },
  sectionItem: {
    display: "flex",
    flexDirection: "column",
    gap: "12px",
  },
  sectionTitle: {
    fontSize: "clamp(1.375rem, 2.5vw, 1.75rem)",
    fontWeight: 650,
    letterSpacing: "-0.02em",
    lineHeight: 1.2,
    color: "var(--text-primary)",
  },
  sectionBody: {
    fontSize: "17px",
    lineHeight: 1.7,
    color: "var(--text-secondary)",
  },
  footer: {
    width: "100%",
    display: "flex",
    alignItems: "center",
    flexWrap: "wrap",
    maxWidth: "1120px",
    padding: "24px",
    marginInline: "auto",
    justifyContent: {
      default: "space-between",
      [mobile]: "center",
    },
    gap: {
      default: "16px 26px",
      [mobile]: "12px 18px",
    },
    fontSize: "14px",
    fontWeight: 500,
    color: "var(--text-primary)",
    boxSizing: "border-box",
  },
  credit: {
    display: "inline-flex",
    alignItems: "center",
    flexWrap: "wrap",
    justifyContent: "center",
    gap: "6px",
    fontWeight: 450,
    color: {
      default: "#5b5c74",
      [dark]: "#a6abcb",
    },
  },
  link: {
    textDecoration: "none",
    color: "inherit",
  },
  navLink: {
    textDecoration: {
      default: "none",
      ":hover": "underline",
    },
  },
  authorPill: {
    display: "inline-flex",
    alignItems: "center",
    gap: "6px",
    padding: "3px 9px 3px 3px",
    borderRadius: "999px",
    fontWeight: 550,
    color: {
      default: "#141420",
      [dark]: "#f6f7ff",
    },
    backgroundColor: {
      default: "#f1f2f9",
      [dark]: "#1b1e33",
      ":hover": {
        default: "#e5e7f4",
        [dark]: "#262a45",
      },
    },
    borderWidth: 1,
    borderStyle: "solid",
    borderColor: {
      default: "#1a1c3814",
      [dark]: "#ffffff18",
    },
    boxSizing: "border-box",
  },
  authorAvatar: {
    width: "20px",
    height: "20px",
    borderRadius: "50%",
    objectFit: "cover",
    display: "block",
    flexShrink: 0,
  },
});

const DOWNLOAD_URL =
  "https://github.com/osbyrne/MacUp/releases/latest/download/MacUp.dmg";
const NIX_APP_STORE_URL =
  "nix-app-store://install?flake=github%3Aosbyrne%2FMacUp&name=MacUp";
const NIX_APP_STORE_SITE_URL = "https://nixappstore.osbyrne.workers.dev/";
const LATEST_RELEASE_API =
  "https://api.github.com/repos/osbyrne/MacUp/releases/latest";

const FEATURES = [
  {
    title: "Native Control Center Toggle",
    body: "Lives directly in macOS 26 Control Center via WidgetKit and App Intents. No Dock icon, no menu bar clutter, no background window.",
  },
  {
    title: "Locks When the Lid Closes",
    body: "Keeps your Mac running and reachable on the network with the lid shut, while immediately locking the session and sleeping the display.",
  },
  {
    title: "10% Battery Safety Cutoff",
    body: "Automatically restores normal sleep at 10% battery or below and stays off until you turn Keep awake back on.",
  },
  {
    title: "Lightweight C LaunchAgent",
    body: "A tiny native IOKit daemon communicates with Control Center over Darwin notifications with negligible CPU and memory overhead.",
  },
];

interface ReleaseInfo {
  tagName: string | null;
  downloadUrl: string;
}

const fetchLatestReleaseEffect = Effect.tryPromise({
  try: async (): Promise<ReleaseInfo> => {
    const res = await fetch(LATEST_RELEASE_API, {
      headers: { Accept: "application/vnd.github+json" },
    });
    if (!res.ok) throw new Error(`HTTP ${res.status}`);
    const data = (await res.json()) as {
      tag_name?: string;
      assets?: Array<{ name?: string; browser_download_url?: string }>;
    };
    const dmgAsset = data.assets?.find((a) => a.name?.endsWith(".dmg"));
    return {
      tagName: data.tag_name ?? null,
      downloadUrl: dmgAsset?.browser_download_url ?? DOWNLOAD_URL,
    };
  },
  catch: (error) => new Error(`Release lookup failed: ${String(error)}`),
});

export function App() {
  const [release, setRelease] = useState<ReleaseInfo>({
    tagName: null,
    downloadUrl: DOWNLOAD_URL,
  });

  useEffect(() => {
    let active = true;
    void Effect.runPromise(
      fetchLatestReleaseEffect.pipe(
        Effect.tap((info) =>
          Effect.sync(() => {
            if (active) setRelease(info);
          }),
        ),
        Effect.catch(() => Effect.void),
      ),
    );
    return () => {
      active = false;
    };
  }, []);

  return (
    <div {...stylex.props(styles.shell)}>
      <main {...stylex.props(styles.page)}>
        <div {...stylex.props(styles.container)}>
          <section {...stylex.props(styles.hero)}>
            <div {...stylex.props(styles.iconWrap)}>
              <img src="/app-icon.png" alt="MacUp Liquid Glass app icon" {...stylex.props(styles.iconImg)} />
            </div>
            <span {...stylex.props(styles.badge)}>macOS 26 Control Center Utility</span>
            <h1 {...stylex.props(styles.title)}>MacUp</h1>
            <p {...stylex.props(styles.subtitle)}>
              let your agents work with the lid closed
            </p>

            <div {...stylex.props(styles.ctaRow)}>
              <a href={release.downloadUrl} {...stylex.props(styles.downloadButton)}>
                <svg width="18" height="18" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2.2" strokeLinecap="round" strokeLinejoin="round" aria-hidden="true">
                  <path d="M12 3v12" />
                  <path d="m7 10 5 5 5-5" />
                  <path d="M5 21h14" />
                </svg>
                {release.tagName ? `Download MacUp ${release.tagName} (.dmg)` : "Download Latest (.dmg)"}
              </a>
              <div {...stylex.props(styles.nixGroup)}>
                <a href={NIX_APP_STORE_URL} {...stylex.props(styles.nixButton)}>
                  <svg width="18" height="18" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2" strokeLinecap="round" strokeLinejoin="round" aria-hidden="true">
                    <path d="M12 2v20" />
                    <path d="m4.93 7 14.14 10" />
                    <path d="m19.07 7-14.14 10" />
                    <path d="m9 4 3 3 3-3" />
                    <path d="m9 20 3-3 3 3" />
                  </svg>
                  Download with Nix App Store
                </a>
                <a
                  href={NIX_APP_STORE_SITE_URL}
                  target="_blank"
                  rel="noopener noreferrer"
                  {...stylex.props(styles.nixSubtext)}
                >
                  Curious about the Nix App Store?
                </a>
              </div>
            </div>
          </section>

          <div {...stylex.props(styles.sections)}>
            {FEATURES.map((feature) => (
              <section key={feature.title} {...stylex.props(styles.sectionItem)}>
                <h2 {...stylex.props(styles.sectionTitle)}>{feature.title}</h2>
                <p {...stylex.props(styles.sectionBody)}>{feature.body}</p>
              </section>
            ))}
          </div>
        </div>
      </main>
      <footer {...stylex.props(styles.footer)}>
        <span>MacUp</span>
        <span {...stylex.props(styles.credit)}>
          made by{" "}
          <a
            {...stylex.props(styles.link, styles.authorPill)}
            href="https://x.com/osbyrneagain"
            target="_blank"
            rel="noopener noreferrer"
          >
            <img
              {...stylex.props(styles.authorAvatar)}
              src="/avatar.jpg"
              alt=""
              width={20}
              height={20}
            />
            @osbyrneagain
          </a>{" "}
          with care
        </span>
        <a
          {...stylex.props(styles.link, styles.navLink)}
          href="https://github.com/osbyrne/MacUp/releases"
        >
          Release notes ↗
        </a>
      </footer>
    </div>
  );
}
