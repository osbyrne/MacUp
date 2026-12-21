import { useState } from "react";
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
    filter: "drop-shadow(0 18px 36px rgba(15, 23, 42, 0.14))",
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
    color: "#0369a1",
    backgroundColor: "rgba(255, 255, 255, 0.72)",
    borderWidth: "1px",
    borderStyle: "solid",
    borderColor: "rgba(255, 255, 255, 0.9)",
    backdropFilter: "blur(16px)",
    boxShadow: "0 4px 16px rgba(15, 23, 42, 0.06)",
  },
  title: {
    fontSize: "clamp(2.5rem, 6vw, 3.75rem)",
    fontWeight: 700,
    letterSpacing: "-0.03em",
    lineHeight: 1.05,
    color: "#0f172a",
  },
  subtitle: {
    maxWidth: "560px",
    fontSize: "18px",
    lineHeight: 1.55,
    color: "#475569",
  },
  ctaRow: {
    display: "flex",
    flexWrap: "wrap",
    alignItems: "center",
    justifyContent: "center",
    gap: "14px",
  },
  downloadButton: {
    display: "inline-flex",
    alignItems: "center",
    gap: "10px",
    padding: "14px 24px",
    borderRadius: "999px",
    backgroundColor: "#007aff",
    color: "#ffffff",
    fontSize: "15px",
    fontWeight: 600,
    textDecoration: "none",
    boxShadow: "0 10px 26px rgba(0, 122, 255, 0.32), inset 0 1px 0 rgba(255, 255, 255, 0.35)",
    transition: "transform 160ms ease, box-shadow 160ms ease",
  },
  controlCard: {
    display: "inline-flex",
    alignItems: "center",
    gap: "16px",
    padding: "14px 20px",
    borderRadius: "999px",
    backgroundColor: "rgba(255, 255, 255, 0.78)",
    borderWidth: "1px",
    borderStyle: "solid",
    borderColor: "rgba(255, 255, 255, 0.95)",
    backdropFilter: "blur(24px)",
    boxShadow: "0 12px 32px rgba(15, 23, 42, 0.08), inset 0 1px 0 rgba(255, 255, 255, 0.9)",
    cursor: "pointer",
    transition: "transform 160ms ease, box-shadow 160ms ease",
  },
  controlOrb: {
    width: "44px",
    height: "44px",
    borderRadius: "999px",
    display: "grid",
    placeItems: "center",
    transition: "background-color 180ms ease, color 180ms ease",
  },
  controlOrbOff: {
    backgroundColor: "rgba(15, 23, 42, 0.08)",
    color: "#334155",
  },
  controlOrbOn: {
    backgroundColor: "#007aff",
    color: "#ffffff",
    boxShadow: "0 6px 18px rgba(0, 122, 255, 0.35)",
  },
  controlText: {
    textAlign: "left",
    display: "flex",
    flexDirection: "column",
    gap: "2px",
    paddingRight: "8px",
  },
  controlLabel: {
    fontSize: "15px",
    fontWeight: 600,
    color: "#0f172a",
  },
  controlState: {
    fontSize: "13px",
    color: "#64748b",
  },
  grid: {
    display: "grid",
    gridTemplateColumns: "repeat(auto-fit, minmax(240px, 1fr))",
    gap: "18px",
  },
  card: {
    padding: "24px",
    borderRadius: "24px",
    backgroundColor: "rgba(255, 255, 255, 0.72)",
    borderWidth: "1px",
    borderStyle: "solid",
    borderColor: "rgba(255, 255, 255, 0.9)",
    backdropFilter: "blur(20px)",
    boxShadow: "0 10px 30px rgba(15, 23, 42, 0.05), inset 0 1px 0 rgba(255, 255, 255, 0.85)",
    display: "flex",
    flexDirection: "column",
    gap: "10px",
  },
  cardTitle: {
    fontSize: "17px",
    fontWeight: 650,
    color: "#0f172a",
  },
  cardBody: {
    fontSize: "14px",
    lineHeight: 1.6,
    color: "#475569",
  },
  installCard: {
    padding: "28px",
    borderRadius: "28px",
    backgroundColor: "rgba(255, 255, 255, 0.78)",
    borderWidth: "1px",
    borderStyle: "solid",
    borderColor: "rgba(255, 255, 255, 0.95)",
    backdropFilter: "blur(24px)",
    boxShadow: "0 16px 40px rgba(15, 23, 42, 0.06)",
    display: "flex",
    flexDirection: "column",
    gap: "16px",
  },
  sectionHeader: {
    display: "flex",
    justifyContent: "space-between",
    alignItems: "center",
    flexWrap: "wrap",
    gap: "12px",
  },
  sectionTitle: {
    fontSize: "20px",
    fontWeight: 700,
    color: "#0f172a",
  },
  copyButton: {
    padding: "8px 14px",
    borderRadius: "999px",
    borderWidth: "1px",
    borderStyle: "solid",
    borderColor: "rgba(0, 122, 255, 0.25)",
    backgroundColor: "rgba(0, 122, 255, 0.08)",
    color: "#007aff",
    fontSize: "13px",
    fontWeight: 600,
    cursor: "pointer",
  },
  codeBlock: {
    padding: "16px 18px",
    borderRadius: "16px",
    backgroundColor: "#0f172a",
    color: "#e2e8f0",
    fontFamily: "ui-monospace, SFMono-Regular, Menlo, Monaco, Consolas, monospace",
    fontSize: "13px",
    lineHeight: 1.7,
    overflowX: "auto",
  },
  footer: {
    textAlign: "center",
    fontSize: "13px",
    color: "#64748b",
  },
});

const DOWNLOAD_URL =
  "https://github.com/osbyrne/wake-mac/releases/latest/download/MacUp-macOS.zip";
const INSTALL_CMD = `make test && make app && make install && ./control start`;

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

const copyToClipboardEffect = (text: string) =>
  Effect.tryPromise({
    try: () => navigator.clipboard.writeText(text),
    catch: (error) => new Error(`Clipboard write failed: ${String(error)}`),
  });

export function App() {
  const [awake, setAwake] = useState(true);
  const [copied, setCopied] = useState(false);

  const handleCopy = () => {
    void Effect.runPromise(
      copyToClipboardEffect(INSTALL_CMD).pipe(
        Effect.tap(() =>
          Effect.sync(() => {
            setCopied(true);
            setTimeout(() => setCopied(false), 1800);
          }),
        ),
        Effect.catch(() => Effect.void),
      ),
    );
  };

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
            <a href={DOWNLOAD_URL} {...stylex.props(styles.downloadButton)}>
              <svg width="18" height="18" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2.2" strokeLinecap="round" strokeLinejoin="round" aria-hidden="true">
                <path d="M12 3v12" />
                <path d="m7 10 5 5 5-5" />
                <path d="M5 21h14" />
              </svg>
              Download for macOS
            </a>

            <button
              type="button"
              onClick={() => setAwake((prev) => !prev)}
              aria-pressed={awake}
              {...stylex.props(styles.controlCard)}
            >
              <span {...stylex.props(styles.controlOrb, awake ? styles.controlOrbOn : styles.controlOrbOff)}>
                <svg width="22" height="22" viewBox="0 0 24 24" fill="currentColor" aria-hidden="true">
                  <path d="M4 6h12a1 1 0 0 1 1 1v1h1.5a3.5 3.5 0 0 1 0 7H16.8A6 6 0 0 1 11 19H9a6 6 0 0 1-6-6V7a1 1 0 0 1 1-1Zm13 4v3h1.5a1.5 1.5 0 0 0 0-3H17ZM3 20.5a1 1 0 0 1 1-1h14a1 1 0 1 1 0 2H4a1 1 0 0 1-1-1Z" />
                </svg>
              </span>
              <span {...stylex.props(styles.controlText)}>
                <span {...stylex.props(styles.controlLabel)}>Keep awake</span>
                <span {...stylex.props(styles.controlState)}>
                  {awake ? "On; stays awake with lid closed" : "Off; normal macOS sleep"}
                </span>
              </span>
            </button>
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

        <section {...stylex.props(styles.installCard)}>
          <div {...stylex.props(styles.sectionHeader)}>
            <h2 {...stylex.props(styles.sectionTitle)}>Build &amp; Install</h2>
            <button type="button" onClick={handleCopy} {...stylex.props(styles.copyButton)}>
              {copied ? "Copied" : "Copy command"}
            </button>
          </div>
          <pre {...stylex.props(styles.codeBlock)}>
            <code>{INSTALL_CMD}</code>
          </pre>
          <p {...stylex.props(styles.cardBody)}>
            Requires macOS 26+, Xcode, and an Apple Development signing identity. After installing, open Control Center,
            choose Edit Controls, search for Wake Mac, and add Keep awake.
          </p>
        </section>

        <footer {...stylex.props(styles.footer)}>
          Built for macOS 26 with Swift, IOKit, and Control Center. Deployed on Cloudflare Workers with Alchemy.
        </footer>
      </div>
    </main>
  );
}
