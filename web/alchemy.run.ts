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
    const worker = yield* Cloudflare.Workers.Worker("MacUp", {
      name: "macup",
      main: "./worker/index.ts",
      assets: "./dist",
      workersDev: true,
    });

    return {
      url: worker.url,
    };
  }),
);
