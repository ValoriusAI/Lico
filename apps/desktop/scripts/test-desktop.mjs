import { existsSync } from "node:fs";
import path from "node:path";

import { cliPrefix, withDesktopTestEnvironment } from "./desktop-test-environment.mjs";
import { ensureWindowsPluginJunctions } from "./ensure-windows-plugin-junctions.mjs";
import { packageClientRuntime } from "./package-client/cli-policy.mjs";
import { runFlutterProcess, runPackageProcess } from "./package-client/process-runner.mjs";

withDesktopTestEnvironment(process.env, (env, dataHome) => {
  const options = { env, stdio: "inherit", stage: "desktop-tests" };
  const args = process.argv.slice(2);
  if (args[0] === "--node-tests") {
    return runPackageProcess(process.execPath, ["--test", ...args.slice(1)], options);
  }
  const depsFile = path.join(
    packageClientRuntime.flutterClientRoot,
    ".flutter-plugins-dependencies",
  );
  if (process.platform === "win32" && existsSync(depsFile)) {
    ensureWindowsPluginJunctions(packageClientRuntime.flutterClientRoot);
  }
  try {
    runFlutterProcess(["test", `--dart-define=LICO_TEST_DATA_HOME=${dataHome}`, ...args], {
      ...options,
      cwd: packageClientRuntime.flutterClientRoot,
    });
  } finally {
    // Flutter uses the explicit data root. A standalone CLI process may
    // instead start its host under the private HOME inherited from this run.
    const cli = env.LICO_CLI_BIN || env.LICOUP_CLI_BIN;
    if (cli) {
      for (const root of [dataHome, path.join(env.HOME, ".lico")]) {
        const lock = path.join(root, "client-state", "conversation-runtime", "host-owner.lock");
        if (existsSync(lock)) {
          runPackageProcess(cli, [...cliPrefix(root), "rpc", "conversation-host", "--stop"], options);
        }
      }
    }
  }
});
