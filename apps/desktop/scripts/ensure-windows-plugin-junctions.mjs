#!/usr/bin/env node
// Creates NTFS directory junctions for Flutter desktop `.plugin_symlinks`
// without requiring Windows Developer Mode or administrator rights.
import {
  existsSync,
  lstatSync,
  mkdirSync,
  readFileSync,
  readlinkSync,
  rmdirSync,
  rmSync,
  statSync,
  symlinkSync,
  unlinkSync,
  writeFileSync,
} from "node:fs";
import os from "node:os";
import path from "node:path";
import process from "node:process";
import { fileURLToPath } from "node:url";

const defaultProjectRoot = path.resolve(
  fileURLToPath(new URL("..", import.meta.url)),
);

export function createDesktopPluginJunctions(
  projectRoot,
  { platforms = ["windows", "linux"] } = {},
) {
  const dependenciesPath = path.join(
    projectRoot,
    ".flutter-plugins-dependencies",
  );
  if (!existsSync(dependenciesPath)) {
    const error = new Error("flutter_plugin_metadata_missing");
    error.code = "flutter_plugin_metadata_missing";
    throw error;
  }
  const dependencies = JSON.parse(readFileSync(dependenciesPath, "utf8"));
  const created = [];
  const reused = [];
  for (const platform of platforms) {
    const platformRoot = path.join(projectRoot, platform);
    const plugins = dependencies.plugins?.[platform] || [];
    if (!existsSync(platformRoot) || plugins.length === 0) continue;
    const linkRoot = path.join(
      projectRoot,
      platform,
      "flutter",
      "ephemeral",
      ".plugin_symlinks",
    );
    mkdirSync(linkRoot, { recursive: true });
    for (const plugin of plugins) {
      if (!plugin?.name || !plugin?.path) continue;
      if (
        plugin.name === "." ||
        plugin.name === ".." ||
        path.basename(plugin.name) !== plugin.name ||
        /[\\/]/u.test(plugin.name)
      ) {
        const error = new Error("flutter_plugin_name_invalid");
        error.code = "flutter_plugin_name_invalid";
        throw error;
      }
      const target = path.resolve(plugin.path);
      if (!existsSync(target) || !statSync(target).isDirectory()) {
        const error = new Error("flutter_plugin_source_missing");
        error.code = "flutter_plugin_source_missing";
        throw error;
      }
      const link = path.join(linkRoot, plugin.name);
      const existing = lstatSync(link, { throwIfNoEntry: false });
      if (existing) {
        if (!existing.isSymbolicLink()) {
          const error = new Error("flutter_plugin_link_path_occupied");
          error.code = "flutter_plugin_link_path_occupied";
          throw error;
        }
        const currentTarget = path.resolve(
          path.dirname(link),
          readlinkSync(link),
        );
        if (samePath(currentTarget, target) && existsSync(link)) {
          reused.push({ platform, name: plugin.name, path: link });
          continue;
        }
        removeLinkOrJunction(link);
      }
      symlinkSync(target, link, "junction");
      created.push({ platform, name: plugin.name, path: link, target });
    }
  }
  return { created, reused };
}

export function ensureWindowsPluginJunctions(
  projectRoot = defaultProjectRoot,
  { force = false, platforms = ["windows"] } = {},
) {
  if (process.platform !== "win32") {
    return { ok: true, skipped: true, reason: "non_windows" };
  }
  if (!force && canCreateSymlink()) {
    return { ok: true, skipped: true, reason: "symlinks_supported" };
  }
  if (!canCreateWindowsJunction()) {
    const error = new Error("windows_flutter_junction_support_unavailable");
    error.code = "windows_flutter_junction_support_unavailable";
    throw error;
  }
  const result = createDesktopPluginJunctions(projectRoot, { platforms });
  return { ok: true, skipped: false, ...result };
}

export function canCreateSymlink() {
  return probeLink("file");
}

export function canCreateWindowsJunction() {
  return process.platform === "win32" && probeLink("junction");
}

function samePath(left, right) {
  if (process.platform === "win32") {
    return left.toLowerCase() === right.toLowerCase();
  }
  return left === right;
}

function removeLinkOrJunction(linkPath) {
  try {
    unlinkSync(linkPath);
  } catch (error) {
    if (error?.code === "EISDIR" || error?.code === "EPERM") {
      rmdirSync(linkPath);
      return;
    }
    throw error;
  }
}

function probeLink(kind) {
  const root = path.join(
    os.tmpdir(),
    `licoup-link-probe-${process.pid}-${Date.now()}-${Math.random().toString(16).slice(2)}`,
  );
  const target = path.join(root, kind === "junction" ? "target" : "target.txt");
  const link = path.join(root, kind === "junction" ? "link" : "link.txt");
  try {
    mkdirSync(root, { recursive: true });
    if (kind === "junction") mkdirSync(target, { recursive: true });
    else writeFileSync(target, "ok\n", "utf8");
    symlinkSync(target, link, kind === "junction" ? "junction" : undefined);
    return true;
  } catch {
    return false;
  } finally {
    rmSync(root, { recursive: true, force: true });
  }
}

function parseCliArgs(argv) {
  let projectRoot = defaultProjectRoot;
  let force = false;
  let platforms = ["windows"];
  for (let index = 0; index < argv.length; index += 1) {
    const arg = argv[index];
    if (arg === "--project-root" && argv[index + 1]) {
      projectRoot = path.resolve(argv[++index]);
    } else if (arg === "--force") {
      force = true;
    } else if (arg === "--platforms" && argv[index + 1]) {
      platforms = argv[++index]
        .split(",")
        .map((item) => item.trim())
        .filter(Boolean);
    } else if (!arg.startsWith("-")) {
      projectRoot = path.resolve(arg);
    } else {
      throw new Error(`unknown argument: ${arg}`);
    }
  }
  return { projectRoot, force, platforms };
}

if (fileURLToPath(import.meta.url) === path.resolve(process.argv[1] || "")) {
  try {
    const options = parseCliArgs(process.argv.slice(2));
    const result = ensureWindowsPluginJunctions(options.projectRoot, {
      force: options.force,
      platforms: options.platforms,
    });
    console.log(JSON.stringify(result));
  } catch (error) {
    console.error(
      JSON.stringify({
        ok: false,
        error: error?.code || (error instanceof Error ? error.message : String(error)),
      }),
    );
    process.exitCode = 1;
  }
}
