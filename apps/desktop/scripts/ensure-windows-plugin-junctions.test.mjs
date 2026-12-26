import assert from "node:assert/strict";
import { execFileSync } from "node:child_process";
import {
  existsSync,
  mkdirSync,
  mkdtempSync,
  readlinkSync,
  rmSync,
  symlinkSync,
  writeFileSync,
} from "node:fs";
import os from "node:os";
import path from "node:path";
import test from "node:test";
import { fileURLToPath } from "node:url";

import { createDesktopPluginJunctions } from "./ensure-windows-plugin-junctions.mjs";

const scriptPath = fileURLToPath(
  new URL("./ensure-windows-plugin-junctions.mjs", import.meta.url),
);

test("creates, reuses, and repairs .plugin_symlinks entries without deleting targets", (t) => {
  const root = mkdtempSync(path.join(os.tmpdir(), "lico-win-junctions-"));
  t.after(() => rmSync(root, { recursive: true, force: true }));

  const projectRoot = path.join(root, "desktop");
  const pluginA = path.join(root, "pub", "desktop_drop");
  const pluginOld = path.join(root, "pub", "file_selector_old");
  const pluginNew = path.join(root, "pub", "file_selector_new");
  mkdirSync(path.join(projectRoot, "windows"), { recursive: true });
  mkdirSync(pluginA, { recursive: true });
  mkdirSync(pluginOld, { recursive: true });
  mkdirSync(pluginNew, { recursive: true });
  writeFileSync(path.join(pluginOld, "keep.txt"), "keep\n", "utf8");

  const depsPath = path.join(projectRoot, ".flutter-plugins-dependencies");
  writeFileSync(
    depsPath,
    JSON.stringify({
      plugins: {
        windows: [
          { name: "desktop_drop", path: pluginA },
          { name: "file_selector_windows", path: pluginNew },
        ],
      },
    }),
    "utf8",
  );

  // Seed a stale link pointing at pluginOld.
  const linkRoot = path.join(
    projectRoot,
    "windows",
    "flutter",
    "ephemeral",
    ".plugin_symlinks",
  );
  mkdirSync(linkRoot, { recursive: true });
  const staleLink = path.join(linkRoot, "file_selector_windows");
  symlinkSync(pluginOld, staleLink, "junction");

  const first = createDesktopPluginJunctions(projectRoot, {
    platforms: ["windows"],
  });
  assert.equal(first.created.length, 2);
  assert.equal(first.reused.length, 0);
  assert.equal(
    path.resolve(readlinkSync(path.join(linkRoot, "desktop_drop"))),
    path.resolve(pluginA),
  );
  assert.equal(
    path.resolve(readlinkSync(staleLink)),
    path.resolve(pluginNew),
  );
  assert.equal(existsSync(path.join(pluginOld, "keep.txt")), true);

  const second = createDesktopPluginJunctions(projectRoot, {
    platforms: ["windows"],
  });
  assert.equal(second.created.length, 0);
  assert.equal(second.reused.length, 2);
});

test("rejects missing metadata, traversal plugin names, and occupied directories", (t) => {
  const root = mkdtempSync(path.join(os.tmpdir(), "lico-win-junctions-err-"));
  t.after(() => rmSync(root, { recursive: true, force: true }));

  const projectRoot = path.join(root, "desktop");
  const pluginDir = path.join(root, "plugin");
  mkdirSync(path.join(projectRoot, "windows"), { recursive: true });
  mkdirSync(pluginDir, { recursive: true });

  assert.throws(
    () => createDesktopPluginJunctions(projectRoot, { platforms: ["windows"] }),
    /flutter_plugin_metadata_missing/,
  );

  const depsPath = path.join(projectRoot, ".flutter-plugins-dependencies");
  writeFileSync(
    depsPath,
    JSON.stringify({
      plugins: { windows: [{ name: "../escape", path: pluginDir }] },
    }),
    "utf8",
  );
  assert.throws(
    () => createDesktopPluginJunctions(projectRoot, { platforms: ["windows"] }),
    /flutter_plugin_name_invalid/,
  );

  writeFileSync(
    depsPath,
    JSON.stringify({
      plugins: { windows: [{ name: "desktop_drop", path: pluginDir }] },
    }),
    "utf8",
  );
  const occupied = path.join(
    projectRoot,
    "windows",
    "flutter",
    "ephemeral",
    ".plugin_symlinks",
    "desktop_drop",
  );
  mkdirSync(occupied, { recursive: true });
  assert.throws(
    () => createDesktopPluginJunctions(projectRoot, { platforms: ["windows"] }),
    /flutter_plugin_link_path_occupied/,
  );
});

test("CLI skips cleanly on non-Windows hosts", { skip: process.platform === "win32" }, () => {
  const output = execFileSync(process.execPath, [scriptPath], {
    encoding: "utf8",
  });
  const parsed = JSON.parse(output.trim());
  assert.deepEqual(parsed, {
    ok: true,
    skipped: true,
    reason: "non_windows",
  });
});
