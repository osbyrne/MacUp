import { useEffect, useState, type CSSProperties } from "react";
import * as stylex from "@stylexjs/stylex";
import { Effect } from "effect";

const mobile = "@media (max-width: 680px)";

const styles = stylex.create({
  shell: {
    position: "relative",
    minHeight: "100vh",
    display: "flex",
    flexDirection: "column",
  },
  page: {
    position: "relative",
    zIndex: 1,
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
      default: "#c4c9eb",
      ":hover": "#ffffff",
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
      ":hover": "rgba(25, 44, 82, 0.85)",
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
  nixIcon: {
    width: "22px",
    height: "22px",
    display: "block",
    flexShrink: 0,
  },
  sections: {
    width: "100%",
    maxWidth: "760px",
    marginInline: "auto",
    display: "flex",
    flexDirection: "column",
    gap: "48px",
    paddingBlock: "16px",
  },
  screenshots: {
    width: "100%",
    display: "flex",
    flexDirection: "column",
    alignItems: "center",
    gap: "20px",
  },
  screenshotItem: {
    margin: 0,
    display: "flex",
    flexDirection: "column",
    alignItems: "center",
    gap: "10px",
    width: "100%",
  },
  appScreenshot: {
    display: "block",
    width: "min(100%, 460px)",
    height: "auto",
    borderRadius: "18px",
    borderWidth: "1px",
    borderStyle: "solid",
    borderColor: "var(--surface-border)",
    boxShadow: "0 24px 70px rgba(0, 0, 0, 0.35)",
  },
  controlScreenshot: {
    display: "block",
    width: "min(100%, 530px)",
    height: "auto",
    borderRadius: "14px",
    borderWidth: "1px",
    borderStyle: "solid",
    borderColor: "var(--surface-border)",
    boxShadow: "0 16px 45px rgba(0, 0, 0, 0.3)",
  },
  screenshotCaption: {
    fontSize: "14px",
    lineHeight: 1.5,
    color: "var(--text-secondary)",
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
    position: "relative",
    zIndex: 1,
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
    color: "#a6abcb",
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
    color: "#f6f7ff",
    backgroundColor: {
      default: "#1b1e33",
      ":hover": "#262a45",
    },
    borderWidth: 1,
    borderStyle: "solid",
    borderColor: "#ffffff18",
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

const DOWNLOAD_URL = "https://github.com/osbyrne/MacUp/releases/latest/download/MacUp.dmg";
const NIX_APP_STORE_URL = "nix-app-store://install?flake=github%3Aosbyrne%2FMacUp&name=MacUp";
const NIX_APP_STORE_SITE_URL = "https://nixappstore.osbyrne.workers.dev/";
const LATEST_RELEASE_API = "https://api.github.com/repos/osbyrne/MacUp/releases/latest";

interface Star {
  left: string;
  top: string;
  size: number;
  duration: number;
  delay: number;
  minOpacity: number;
  maxOpacity: number;
  glow?: boolean;
}

const STARS: Star[] = [
  { left: "7%", top: "6%", size: 2, duration: 4.2, delay: -1.1, minOpacity: 0.2, maxOpacity: 0.85 },
  {
    left: "14%",
    top: "14%",
    size: 3.5,
    duration: 5.4,
    delay: -2.6,
    minOpacity: 0.45,
    maxOpacity: 1,
    glow: true,
  },
  {
    left: "21%",
    top: "4%",
    size: 1.5,
    duration: 3.8,
    delay: -0.4,
    minOpacity: 0.15,
    maxOpacity: 0.7,
  },
  {
    left: "28%",
    top: "19%",
    size: 2,
    duration: 6.1,
    delay: -3.2,
    minOpacity: 0.2,
    maxOpacity: 0.8,
  },
  {
    left: "35%",
    top: "8%",
    size: 1.5,
    duration: 4.9,
    delay: -1.7,
    minOpacity: 0.2,
    maxOpacity: 0.75,
  },
  {
    left: "43%",
    top: "3%",
    size: 2.5,
    duration: 5.8,
    delay: -4.1,
    minOpacity: 0.25,
    maxOpacity: 0.9,
  },
  {
    left: "58%",
    top: "5%",
    size: 2,
    duration: 4.4,
    delay: -2.0,
    minOpacity: 0.2,
    maxOpacity: 0.85,
  },
  {
    left: "66%",
    top: "11%",
    size: 3.5,
    duration: 6.2,
    delay: -0.9,
    minOpacity: 0.45,
    maxOpacity: 1,
    glow: true,
  },
  {
    left: "74%",
    top: "4%",
    size: 1.5,
    duration: 3.9,
    delay: -2.9,
    minOpacity: 0.15,
    maxOpacity: 0.75,
  },
  {
    left: "82%",
    top: "15%",
    size: 2.5,
    duration: 5.1,
    delay: -1.5,
    minOpacity: 0.25,
    maxOpacity: 0.9,
  },
  {
    left: "91%",
    top: "7%",
    size: 3,
    duration: 5.6,
    delay: -3.8,
    minOpacity: 0.4,
    maxOpacity: 1,
    glow: true,
  },
  {
    left: "95%",
    top: "21%",
    size: 1.5,
    duration: 4.7,
    delay: -0.6,
    minOpacity: 0.15,
    maxOpacity: 0.7,
  },
  {
    left: "5%",
    top: "27%",
    size: 1.5,
    duration: 5.3,
    delay: -2.3,
    minOpacity: 0.15,
    maxOpacity: 0.65,
  },
  {
    left: "11%",
    top: "35%",
    size: 2,
    duration: 6.4,
    delay: -4.5,
    minOpacity: 0.18,
    maxOpacity: 0.75,
  },
  {
    left: "19%",
    top: "29%",
    size: 1.5,
    duration: 4.1,
    delay: -1.2,
    minOpacity: 0.15,
    maxOpacity: 0.65,
  },
  {
    left: "79%",
    top: "26%",
    size: 2,
    duration: 5.9,
    delay: -3.0,
    minOpacity: 0.2,
    maxOpacity: 0.8,
  },
  {
    left: "87%",
    top: "33%",
    size: 3.5,
    duration: 6.6,
    delay: -1.8,
    minOpacity: 0.4,
    maxOpacity: 0.95,
    glow: true,
  },
  {
    left: "93%",
    top: "41%",
    size: 1.5,
    duration: 4.6,
    delay: -2.7,
    minOpacity: 0.15,
    maxOpacity: 0.65,
  },
  {
    left: "8%",
    top: "48%",
    size: 3,
    duration: 5.8,
    delay: -0.8,
    minOpacity: 0.35,
    maxOpacity: 0.9,
    glow: true,
  },
  {
    left: "16%",
    top: "56%",
    size: 1.5,
    duration: 5.2,
    delay: -3.4,
    minOpacity: 0.12,
    maxOpacity: 0.6,
  },
  {
    left: "84%",
    top: "49%",
    size: 2,
    duration: 4.8,
    delay: -1.9,
    minOpacity: 0.15,
    maxOpacity: 0.7,
  },
  {
    left: "90%",
    top: "58%",
    size: 1.5,
    duration: 6.0,
    delay: -4.2,
    minOpacity: 0.12,
    maxOpacity: 0.55,
  },
  {
    left: "6%",
    top: "67%",
    size: 1.5,
    duration: 5.5,
    delay: -2.1,
    minOpacity: 0.1,
    maxOpacity: 0.5,
  },
  {
    left: "88%",
    top: "70%",
    size: 2,
    duration: 6.3,
    delay: -1.3,
    minOpacity: 0.1,
    maxOpacity: 0.5,
  },
];

const FEATURES = [
  {
    title: "Native Control Center Toggles",
    body: "Lives directly in macOS 26 Control Center via WidgetKit and App Intents with dedicated Keep awake and Keep unlocked controls.",
  },
  {
    title: "Lock or Stay Unlocked with the Lid Closed",
    body: "Keep your Mac running and reachable with the lid shut while locking on close by default, or toggle the lock control to stay unlocked even when the lid is closed.",
  },
  {
    title: "10% Battery Safety Cutoff",
    body: "Automatically restores normal sleep and locking at 10% battery or below and stays off until you turn it back on.",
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
      <div className="night-sky" aria-hidden="true">
        {STARS.map((star, index) => (
          <span
            key={index}
            className={star.glow ? "night-star night-star--glow" : "night-star"}
            style={
              {
                left: star.left,
                top: star.top,
                width: `${star.size}px`,
                height: `${star.size}px`,
                "--star-duration": `${star.duration}s`,
                "--star-delay": `${star.delay}s`,
                "--star-min-opacity": star.minOpacity,
                "--star-max-opacity": star.maxOpacity,
              } as CSSProperties
            }
          />
        ))}
      </div>
      <main {...stylex.props(styles.page)}>
        <div {...stylex.props(styles.container)}>
          <section {...stylex.props(styles.hero)}>
            <div {...stylex.props(styles.iconWrap)}>
              <img
                src="/app-icon.png"
                alt="MacUp Liquid Glass app icon"
                {...stylex.props(styles.iconImg)}
              />
            </div>
            <span {...stylex.props(styles.badge)}>macOS 26 Control Center Utility</span>
            <h1 {...stylex.props(styles.title)}>MacUp</h1>
            <p {...stylex.props(styles.subtitle)}>let your agents work with the lid closed</p>

            <div {...stylex.props(styles.ctaRow)}>
              <a href={release.downloadUrl} {...stylex.props(styles.downloadButton)}>
                <svg
                  width="18"
                  height="18"
                  viewBox="0 0 24 24"
                  fill="none"
                  stroke="currentColor"
                  strokeWidth="2.2"
                  strokeLinecap="round"
                  strokeLinejoin="round"
                  aria-hidden="true"
                >
                  <path d="M12 3v12" />
                  <path d="m7 10 5 5 5-5" />
                  <path d="M5 21h14" />
                </svg>
                {release.tagName
                  ? `Download MacUp ${release.tagName} (.dmg)`
                  : "Download Latest (.dmg)"}
              </a>
              <div {...stylex.props(styles.nixGroup)}>
                <a href={NIX_APP_STORE_URL} {...stylex.props(styles.nixButton)}>
                  <img
                    src="/nix-app-store-icon.png"
                    alt=""
                    width={22}
                    height={22}
                    {...stylex.props(styles.nixIcon)}
                  />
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

          <section {...stylex.props(styles.screenshots)} aria-label="MacUp screenshots">
            <figure {...stylex.props(styles.screenshotItem)}>
              <img
                src="/screenshots/macup-app.png"
                alt="MacUp window showing the Keep awake and Keep unlocked toggles"
                width={460}
                height={792}
                loading="lazy"
                {...stylex.props(styles.appScreenshot)}
              />
              <figcaption {...stylex.props(styles.screenshotCaption)}>The MacUp window.</figcaption>
            </figure>
            <figure {...stylex.props(styles.screenshotItem)}>
              <img
                src="/screenshots/macup-control-center.png"
                alt="MacUp Keep awake and Keep unlocked controls in macOS Control Center"
                width={370}
                height={220}
                loading="lazy"
                {...stylex.props(styles.controlScreenshot)}
              />
              <figcaption {...stylex.props(styles.screenshotCaption)}>
                Both controls in macOS Control Center.
              </figcaption>
            </figure>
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
