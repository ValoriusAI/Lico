import assert from "node:assert/strict";
import { execFileSync } from "node:child_process";
import { existsSync, statSync, writeFileSync } from "node:fs";
import { dirname, join } from "node:path";
import test from "node:test";
import { fileURLToPath } from "node:url";
import { withDesktopTestEnvironment } from "./desktop-test-environment.mjs";

test("Flutter receives the test arguments and isolated environment", {
  skip: process.platform === "win32",
}, () => {
  withDesktopTestEnvironment({}, ({ HOME }) => {
    writeFileSync(join(HOME, "flutter"), `#!/bin/sh
set -eu
test "$1" = test && test "$3" = "fixture name" || exit 1
test "$2" = "--dart-define=LICO_TEST_DATA_HOME=$HOME/data"
test -d "$HOME/data" && test -d "$VIRTUAL_AGENT_HOME" || exit 1
test -z "\${LICO_PORTABLE_DIR+x}\${LICO_HOME+x}\${LICOUP_PORTABLE_DIR+x}\${LICOUP_HOME+x}\${LICO_CLIENT_PID+x}\${LICOUP_CLIENT_PID+x}"
printf '%s\\n' "$HOME" "$LICOUP_CLI_BIN" "$PUB_CACHE"
`, { mode: 0o700 });
    const runner = fileURLToPath(new URL("test-desktop.mjs", import.meta.url));
    const result = execFileSync(process.execPath, [runner, "fixture name"], {
      env: { PATH: HOME, HOME, TMPDIR: HOME, LICOUP_HOME: HOME,
        LICOUP_PORTABLE_DIR: HOME, LICOUP_CLI_BIN: "/tools/cli" },
      encoding: "utf8",
    });
    const [childHome, cli, cache] = result.trim().split("\n");
    assert.equal(dirname(childHome), HOME);
    assert.ok(!existsSync(childHome));
    assert.equal(cli, "/tools/cli");
    assert.equal(cache, join(HOME, ".pub-cache"));
  });
});

test("desktop tests replace conflicting homes and discard unrelated overrides", () => {
  const keys = [
    "HOME", "XDG_CONFIG_HOME", "XDG_DATA_HOME", "XDG_CACHE_HOME",
    "XDG_STATE_HOME", "VIRTUAL_AGENT_HOME",
  ];
  const tools = {
    PATH: "/tools/bin",
    PUB_CACHE: "/tools/pub",
    FLUTTER_ROOT: "/tools/flutter",
    LICO_CLI_BIN: "/tools/lico",
    LICOUP_CLI_BIN: "/tools/licoup",
  };
  const parent = Object.freeze({
    ...Object.fromEntries(keys.map((key) => [key, "/other"])),
    ...tools,
    LICO_HOME: "/other",
    LICO_PORTABLE_DIR: "/other",
    LICOUP_HOME: "/other",
    LICOUP_PORTABLE_DIR: "/other",
    LICO_CLIENT_PATH: "/other",
    LICO_CLIENT_PID: "0",
    LICOUP_CLIENT_PID: "0",
    NODE_OPTIONS: "unused",
  });
  const home = withDesktopTestEnvironment(parent, (env, dataHome) => {
    assert.equal(dirname(dataHome), env.HOME);
    if (process.platform !== "win32") assert.equal(statSync(dataHome).mode & 0o777, 0o700);
    for (const [key, value] of Object.entries(tools)) assert.equal(env[key], value);
    for (const key of ["LICO_HOME", "LICO_PORTABLE_DIR", "LICOUP_HOME", "LICOUP_PORTABLE_DIR", "LICO_CLIENT_PATH", "LICO_CLIENT_PID", "LICOUP_CLIENT_PID", "NODE_OPTIONS"]) {
      assert.equal(env[key], undefined);
    }
    assert.equal(new Set(keys.map((key) => env[key])).size, keys.length);
    for (const key of keys) {
      assert.notEqual(env[key], parent[key]);
      if (key !== "HOME") assert.equal(dirname(env[key]), env.HOME);
      const stat = statSync(env[key]);
      assert.ok(stat.isDirectory());
      if (process.platform !== "win32") assert.equal(stat.mode & 0o777, 0o700);
    }
    return env.HOME;
  });
  assert.ok(!existsSync(home));
  let next;
  assert.throws(() => withDesktopTestEnvironment(parent, (env) => {
    next = env.HOME;
    throw new Error("fixture failure");
  }), /fixture failure/);
  assert.notEqual(next, home);
  assert.ok(!existsSync(next));
});

test("the Flutter runner stops both private conversation hosts before cleanup", {
  skip: process.platform === "win32",
}, () => {
  withDesktopTestEnvironment({}, ({ HOME }) => {
    const flutter = join(HOME, "flutter");
    const cli = join(HOME, "lico");
    const runner = fileURLToPath(new URL("test-desktop.mjs", import.meta.url));
    writeFileSync(flutter, `#!/bin/sh
set -eu
for root in "$HOME/data" "$HOME/.lico"; do
  dir="$root/client-state/conversation-runtime"
  /bin/mkdir -p "$dir"
  : > "$dir/host-owner.lock"
done
`, { mode: 0o700 });
    writeFileSync(cli, `#!/bin/sh
set -eu
test "$1" = --data-home
test "$3" = --owner-pid
test "$4" = "$PPID"
test "$5 $6 $7" = 'rpc conversation-host --stop'
test -f "$2/client-state/conversation-runtime/host-owner.lock"
printf '%s\\n' "$2"
`, { mode: 0o700 });
    const stopped = execFileSync(process.execPath, [runner], {
      env: { PATH: HOME, HOME, TMPDIR: HOME, LICO_CLI_BIN: cli },
      encoding: "utf8",
    });
    const roots = stopped.trim().split("\n");
    const sandbox = dirname(roots[0]);
    assert.equal(dirname(sandbox), HOME);
    assert.deepEqual(roots, [join(sandbox, "data"), join(sandbox, ".lico")]);
    assert.ok(!existsSync(sandbox));
  });
});
