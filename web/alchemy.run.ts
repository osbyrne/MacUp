import * as Alchemy from "alchemy";
import * as Cloudflare from "@alchemy.run/cloudflare";
import { Effect } from "effect";

const isCI = Boolean(
  (globalThis as { process?: { env?: Record<string, string | undefined> } }).process?.env?.CI,
);

export default Alchemy.Stack(
  "MacUp",
  {
    providers: Cloudflare.providers(),
    state: isCI ? Cloudflare.state() : Alchemy.localState(),
  },
  Effect.gen(function* () {
    const stage = yield* Alchemy.Stage;
    const worker = yield* Cloudflare.Workers.Worker("MacUp", {
      name: stage === "prod" ? "macup" : `macup-${stage}`,
      workersDev: stage !== "prod",
      routes:
        stage === "prod"
          ? [
              { pattern: "osbyrne.me/macup", zoneId: "0cb5a43c6c2deaef9350d35778c30df4" },
              { pattern: "osbyrne.me/macup/*", zoneId: "0cb5a43c6c2deaef9350d35778c30df4" },
            ]
          : [],
      main: "./worker/index.ts",
      assets: "./dist",
    });

    return {
      url: stage === "prod" ? "https://osbyrne.me/macup/" : worker.url,
    };
  }),
);
