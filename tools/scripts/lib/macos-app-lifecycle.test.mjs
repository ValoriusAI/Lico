import assert from "node:assert/strict";
import path from "node:path";
import test from "node:test";
import { installMacosApplication, uninstallMacosApplication, MACOS_BUNDLE_ID } from "./macos-app-lifecycle.mjs";

const installDir = path.resolve("fixture", "Applications");
const sourceApp = path.resolve("fixture", "build", "Lico.app");

function fixture(events) {
  return {
    canonicalPath: path.resolve.bind(path, "."),
    installationRoots: () => [],
    registeredApps: () => [],
    indexedApps: () => [],
    buildApps: () => [],
    directoryEntries: () => ["Lico.app"],
    bundleInfo: () => ({ CFBundleIdentifier: MACOS_BUNDLE_ID, CFBundleName: "Lico" }),
    exists: () => true,
    isSymlink: () => false,
    mkdir() {},
    makeTempDirectory: () => path.join(installDir, ".stage"),
    copyTree: () => events.push("stage"),
    quitRunning: () => events.push("quit-ui"),
    stopConversationHosts: () => events.push("stop-host"),
    unregister: () => true,
    remove: () => events.push("remove"),
    move: () => events.push("move"),
    register: () => true,
    removeEphemeral() {},
  };
}

test("replacement preserves the conversation host unless explicitly disabled", () => {
  for (const preserveConversationHost of [undefined, true, false]) {
    const events = [];
    installMacosApplication({ sourceApp, installDir, preserveConversationHost }, fixture(events));
    assert.deepEqual(events, [
      "stage", "quit-ui", ...(preserveConversationHost === false ? ["stop-host"] : []),
      "remove", "move", "remove",
    ]);
  }
});

test("uninstall retires the conversation host before removing its helper", () => {
  const events = [];
  uninstallMacosApplication({ installDir }, fixture(events));
  assert.deepEqual(events.slice(0, 3), ["quit-ui", "stop-host", "remove"]);
});
