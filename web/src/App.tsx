import { useEffect, useState } from "react";
import * as stylex from "@stylexjs/stylex";
import { Effect } from "effect";

const styles = stylex.create({
  page: {
    minHeight: "100vh",
    display: "flex",
    flexDirection: "column",
    alignItems: "center",
    padding: "48px 20px 80px",
  },
  container: {
    width: "100%",
    maxWidth: "880px",
    display: "flex",
    flexDirection: "column",
    gap: "48px",
  },
  hero: {
    display: "flex",
    flexDirection: "column",
    alignItems: "center",
    textAlign: "center",
    gap: "20px",
    paddingTop: "16px",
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
    alignItems: "center",
    justifyContent: "center",
    gap: "14px",
    paddingTop: "4px",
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
  grid: {
    display: "grid",
    gridTemplateColumns: "repeat(auto-fit, minmax(240px, 1fr))",
    gap: "18px",
  },
  card: {
    padding: "24px",
    borderRadius: "24px",
    backgroundColor: "var(--surface-glass)",
    borderWidth: "1px",
    borderStyle: "solid",
    borderColor: "var(--surface-border)",
    backdropFilter: "blur(20px)",
    boxShadow: "var(--surface-shadow)",
    display: "flex",
    flexDirection: "column",
    gap: "10px",
  },
  cardTitle: {
    fontSize: "17px",
    fontWeight: 650,
    color: "var(--text-primary)",
  },
  cardBody: {
    fontSize: "14px",
    lineHeight: 1.6,
    color: "var(--text-secondary)",
  },
  footer: {
    textAlign: "center",
    fontSize: "13px",
    color: "var(--text-muted)",
  },
});

const DOWNLOAD_URL =
  "https://github.com/osbyrne/MacUp/releases/latest/download/MacUp.dmg";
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
    <main {...stylex.props(styles.page)}>
      <div {...stylex.props(styles.container)}>
        <section {...stylex.props(styles.hero)}>
          <div {...stylex.props(styles.iconWrap)}>
            <img src="/app-icon.png" alt="MacUp Liquid Glass app icon" {...stylex.props(styles.iconImg)} />
          </div>
          <span {...stylex.props(styles.badge)}>macOS 26 Control Center Utility</span>
          <h1 {...stylex.props(styles.title)}>MacUp</h1>
          <p {...stylex.props(styles.subtitle)}>
            Keep your Mac awake with the lid closed. One native Control Center toggle, automatic lid-close lock, and a
            10% battery cutoff.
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
          </div>
        </section>

        <section {...stylex.props(styles.grid)}>
          {FEATURES.map((feature) => (
            <article key={feature.title} {...stylex.props(styles.card)}>
              <h2 {...stylex.props(styles.cardTitle)}>{feature.title}</h2>
              <p {...stylex.props(styles.cardBody)}>{feature.body}</p>
            </article>
          ))}
        </section>

        <footer {...stylex.props(styles.footer)}>
          Built for macOS 26 with Swift, IOKit, and Control Center. Deployed on Cloudflare Workers with Alchemy.
        </footer>
      </div>
    </main>
  );
}
