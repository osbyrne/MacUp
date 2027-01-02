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
      ...(stage === "prod"
        ? {
            domain: {
              name: "macup.osbyrne.me",
              zoneId: "0cb5a43c6c2deaef9350d35778c30df4",
            },
          }
        : {}),
      routes: [],
      main: "./worker/index.ts",
      assets: "./dist",
    });

    return {
      url: worker.url,
    };
  }),
);
