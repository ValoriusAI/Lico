#!/usr/bin/env node
// Reusable pre-release macOS human acceptance packager & clean-slate resetter:
//
// Phase 1 (BEFORE touching the installed system):
//   - Resolves/builds the Release Lico-CLI sidecar, builds Release Lico.app
//     with the pinned Flutter toolchain, stamps & signs every bundle layer,
//     assembles a drag-install UDZO DMG (Lico.app + Applications + legal docs),
//     codesigns the DMG, mounts it read-only to verify codesign + stdio RPC
//     health on the bundled LicoCustody helper, and atomically delivers the
//     verified DMG into ~/Downloads (or --output-dir).
//
// Phase 2 (ONLY after Phase 1 succeeds):
//   - Stops running Lico/SkyLab/LicoCustody/gateway processes, unregisters
//     Lico app bundles from LaunchServices, archives existing user config/state
//     into a 0700 backup under ~/.lico-acceptance-backups/<timestamp>/, deletes
//     ONLY the strict exact-path allowlist (never touching LicoUp Release,
//     LicoUp Developer, Lico Development, or lico-dev), flushes cfprefsd, and
//     asserts zero remaining active client residue.
//
// Usage:
//   npm run client:acceptance:macos [-- --cli-repo <dir>] [--cli-bin <file>]
//     [--skip-cli-build] [--output-dir <dir>] [--dmg-name <name>]
//     [--backup-root <dir>] [--no-backup] [--sign-identity <id>]
//     [--dry-run] [--restore [latest|<backup-id>]]

import {
  chmodSync,
  copyFileSync,
  cpSync,
  existsSync,
  lstatSync,
  mkdirSync,
  mkdtempSync,
  readdirSync,
  readFileSync,
  readlinkSync,
  renameSync,
  rmSync,
  statSync,
  symlinkSync,
  unlinkSync,
  writeFileSync,
} from "node:fs";
import { spawn, spawnSync } from "node:child_process";
import os from "node:os";
import path from "node:path";
import process from "node:process";
import { fileURLToPath } from "node:url";

import { stableHashFileSnapshot } from "../../../tools/scripts/lib/client-release-artifact-digest.mjs";
import { buildStyledMacosDmg } from "../../../tools/scripts/macos-release/dmg-layout.mjs";
import { cliPrefix, createDesktopTestHomes } from "./desktop-test-environment.mjs";
import { resolveCliBinary } from "./install-macos-client.mjs";
import { resolveLocalSigningIdentity } from "./package-client/macos/local-signing-identity.mjs";
import { stampLocalMacosBundle } from "./package-client/macos/metadata.mjs";
import { signMacosRunnable } from "./package-client/macos/signing.mjs";

const desktopRoot = fileURLToPath(new URL("../", import.meta.url));
const repoRoot = path.resolve(desktopRoot, "../..");

const LSREGISTER_PATH =
  "/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister";

const PREFERENCE_DOMAINS = Object.freeze([
  "land.lico.desktop",
  "land.lico.licoup",
  "dev.licoland.licoup",
]);

const CUSTODY_SYMLINK_SUFFIXES = Object.freeze([
  "/Lico.app/Contents/Helpers/LicoCustody.app/Contents/MacOS/lico",
  "/LicoUp.app/Contents/Helpers/LicoUpCustody.app/Contents/MacOS/licoup",
]);

const BACKUP_HOME_RELATIVE_PATHS = Object.freeze([
  ".lico",
  ".lico-up",
  "Library/Application Support/Lico",
  "Library/Application Support/LicoUp",
  "Library/Application Support/LicoRollback",
  "Library/Preferences/land.lico.desktop.plist",
  "Library/Preferences/land.lico.licoup.plist",
  "Library/Preferences/dev.licoland.licoup.plist",
]);

const EPHEMERAL_HOME_RELATIVE_PATHS = Object.freeze([
  "Library/Caches/Lico",
  "Library/Caches/LicoUp",
  "Library/Caches/land.lico.desktop",
  "Library/Caches/land.lico.licoup",
  "Library/Caches/dev.licoland.licoup",
  "Library/Logs/Lico",
  "Library/Logs/LicoUp",
  "Library/Saved Application State/land.lico.desktop.savedState",
  "Library/Saved Application State/land.lico.licoup.savedState",
  "Library/Saved Application State/dev.licoland.licoup.savedState",
]);

const TEMP_SOCKET_DIR_PATTERN = /^lico(?:up)?-conversation-/u;

export function publicPath(targetPath, homeDir = os.homedir()) {
  if (!targetPath) return "";
  const normalizedHome = path.resolve(homeDir);
  const resolved = path.resolve(targetPath);
  if (resolved === normalizedHome) return "~";
  if (resolved.startsWith(`${normalizedHome}${path.sep}`)) {
    return `~${resolved.slice(normalizedHome.length)}`;
  }
  return resolved;
}

export function parseArguments(argv, { homeDir = os.homedir() } = {}) {
  const options = {
    cliRepo: "",
    cliBin: "",
    skipCliBuild: false,
    skipFlutterBuild: false,
    dmgOnly: false,
    outputDir: path.join(homeDir, "Downloads"),
    dmgName: "Lico-macos-arm64.dmg",
    backupRoot: path.join(homeDir, ".lico-acceptance-backups"),
    noBackup: false,
    signIdentity: undefined,
    dryRun: false,
    restore: null,
    help: false,
  };
  for (let i = 0; i < argv.length; i += 1) {
    const arg = argv[i];
    if (arg === "--help" || arg === "-h") {
      options.help = true;
    } else if (arg === "--cli-repo" && argv[i + 1]) {
      options.cliRepo = path.resolve(argv[++i]);
    } else if (arg === "--cli-bin" && argv[i + 1]) {
      options.cliBin = path.resolve(argv[++i]);
    } else if (arg === "--skip-cli-build") {
      options.skipCliBuild = true;
    } else if (arg === "--skip-flutter-build") {
      options.skipFlutterBuild = true;
    } else if (arg === "--dmg-only") {
      options.dmgOnly = true;
    } else if (arg === "--output-dir" && argv[i + 1]) {
      options.outputDir = path.resolve(argv[++i]);
    } else if (arg === "--dmg-name" && argv[i + 1]) {
      const name = argv[++i].trim();
      if (!name || name.includes("/") || name.includes("\\") || !name.endsWith(".dmg")) {
        throw new Error(`Invalid --dmg-name: ${name}`);
      }
      options.dmgName = name;
    } else if (arg === "--backup-root" && argv[i + 1]) {
      options.backupRoot = path.resolve(argv[++i]);
    } else if (arg === "--no-backup") {
      options.noBackup = true;
    } else if (arg === "--sign-identity" && argv[i + 1]) {
      options.signIdentity = argv[++i];
    } else if (arg === "--dry-run") {
      options.dryRun = true;
    } else if (arg === "--restore") {
      const next = argv[i + 1];
      if (next && !next.startsWith("-")) {
        options.restore = next.trim();
        i += 1;
      } else {
        options.restore = "latest";
      }
    } else {
      throw new Error(`Unknown argument: ${arg}`);
    }
  }
  return options;
}

export function resolvePinnedFlutterEnv(rootDir = repoRoot, baseEnv = process.env) {
  const env = { ...baseEnv };
  delete env.LICO_CLIENT_SKIP_XCODE_SIDECAR_BUNDLE;
  const toolchainDir = path.join(rootDir, "build", "toolchain");
  if (!String(env.FLUTTER_ROOT || "").trim() && existsSync(toolchainDir)) {
    const candidates = readdirSync(toolchainDir, { withFileTypes: true })
      .filter((entry) => entry.isDirectory() && entry.name.startsWith("flutter-"))
      .map((entry) => path.join(toolchainDir, entry.name))
      .filter((dir) => existsSync(path.join(dir, "bin", "flutter")))
      .sort()
      .reverse();
    if (candidates.length > 0) {
      env.FLUTTER_ROOT = candidates[0];
    }
  }
  const flutterRoot = String(env.FLUTTER_ROOT || "").trim();
  if (flutterRoot) {
    const flutterBin = path.join(flutterRoot, "bin");
    const currentPath = String(env.PATH || "");
    const parts = currentPath.split(path.delimiter).filter(Boolean);
    if (!parts.includes(flutterBin)) {
      env.PATH = [flutterBin, ...parts].join(path.delimiter);
    }
  }
  const pinnedPubCache = path.join(toolchainDir, "pub-cache");
  if (!String(env.PUB_CACHE || "").trim() && existsSync(pinnedPubCache)) {
    env.PUB_CACHE = pinnedPubCache;
  }
  return env;
}

function lstatSafe(targetPath) {
  try {
    return lstatSync(targetPath);
  } catch {
    return null;
  }
}

export function isManagedCustodyCliSymlink(linkPath) {
  const info = lstatSafe(linkPath);
  if (!info || !info.isSymbolicLink()) return false;
  let target;
  try {
    target = readlinkSync(linkPath);
  } catch {
    return false;
  }
  const resolved = path.isAbsolute(target)
    ? path.normalize(target)
    : path.resolve(path.dirname(linkPath), target);
  const normalizedTarget = resolved.split(path.sep).join("/");
  return CUSTODY_SYMLINK_SUFFIXES.some((suffix) => normalizedTarget.endsWith(suffix));
}

export function buildAcceptanceCleanupPlan({
  homeDir = os.homedir(),
  applicationsDir = "/Applications",
  usrLocalBinDir = "/usr/local/bin",
  tmpDirs = ["/private/tmp", os.tmpdir()],
  uid = typeof process.getuid === "function" ? process.getuid() : null,
} = {}) {
  const resolvedHome = path.resolve(homeDir);
  const resolvedApps = path.resolve(applicationsDir);
  const resolvedUsrLocalBin = path.resolve(usrLocalBinDir);

  const appCandidates = [
    path.join(resolvedApps, "Lico.app"),
    path.join(resolvedApps, "LicoUp.app"),
    path.join(resolvedApps, "package-metadata", "licoup"),
    path.join(resolvedHome, "Applications", "Lico.app"),
    path.join(resolvedHome, "Applications", "LicoUp.app"),
  ];

  const cliSymlinkCandidates = [
    path.join(resolvedHome, ".local", "bin", "lico"),
    path.join(resolvedHome, ".local", "bin", "licoup"),
    path.join(resolvedUsrLocalBin, "lico"),
    path.join(resolvedUsrLocalBin, "licoup"),
  ];

  const backupEntries = BACKUP_HOME_RELATIVE_PATHS.map((relPath) => ({
    homeRelativePath: relPath,
    absolutePath: path.join(resolvedHome, relPath),
  }));

  const ephemeralPaths = EPHEMERAL_HOME_RELATIVE_PATHS.map((relPath) =>
    path.join(resolvedHome, relPath),
  );

  const uniqueTmpDirs = [...new Set(tmpDirs.filter(Boolean).map((dir) => path.resolve(dir)))];
  const tempSocketDirs = [];
  for (const tmpDir of uniqueTmpDirs) {
    if (!existsSync(tmpDir)) continue;
    let entries = [];
    try {
      entries = readdirSync(tmpDir, { withFileTypes: true });
    } catch {
      continue;
    }
    for (const entry of entries) {
      if (!TEMP_SOCKET_DIR_PATTERN.test(entry.name)) continue;
      const fullPath = path.join(tmpDir, entry.name);
      const info = lstatSafe(fullPath);
      if (!info || !info.isDirectory()) continue;
      if (uid !== null && info.uid !== uid) continue;
      tempSocketDirs.push(fullPath);
    }
  }

  return {
    homeDir: resolvedHome,
    apps: appCandidates.filter((p) => lstatSafe(p) !== null),
    cliSymlinks: cliSymlinkCandidates.filter((p) => isManagedCustodyCliSymlink(p)),
    backupEntries: backupEntries.filter((entry) => lstatSafe(entry.absolutePath) !== null),
    ephemeralPaths: ephemeralPaths.filter((p) => lstatSafe(p) !== null),
    tempSocketDirs: [...new Set(tempSocketDirs)],
    preferenceDomains: [...PREFERENCE_DOMAINS],
    allCheckedAllowlistPaths: [
      ...appCandidates,
      ...backupEntries.map((entry) => entry.absolutePath),
      ...ephemeralPaths,
    ],
    allCheckedSymlinkCandidates: cliSymlinkCandidates,
  };
}

function runChecked(command, args, options = {}) {
  const result = spawnSync(command, args, { stdio: "inherit", ...options });
  if (result.error) throw result.error;
  if (result.status !== 0) {
    throw new Error(`${command} ${args.join(" ")} failed (exit ${result.status ?? result.signal})`);
  }
  return result;
}

function sleepMs(ms) {
  Atomics.wait(new Int32Array(new SharedArrayBuffer(4)), 0, 0, ms);
}

function pidExists(pid) {
  if (!Number.isInteger(pid) || pid <= 1 || pid === process.pid) return false;
  try {
    process.kill(pid, 0);
    return true;
  } catch {
    return false;
  }
}

export function stopRunningClientProcesses({ homeDir = os.homedir() } = {}) {
  const pids = new Set();
  const gatewayPidFile = path.join(homeDir, ".lico", "llm-gateway", "gateway.pid");
  if (existsSync(gatewayPidFile)) {
    try {
      const parsed = Number.parseInt(readFileSync(gatewayPidFile, "utf8").trim(), 10);
      if (pidExists(parsed)) pids.add(parsed);
    } catch {
      // Ignore unreadable pid file.
    }
  }

  const ps = spawnSync("/bin/ps", ["-ax", "-o", "pid=,command="], { encoding: "utf8" });
  if (ps.status === 0 && ps.stdout) {
    const matchers = [
      "/Applications/Lico.app/Contents/MacOS/",
      "/Applications/LicoUp.app/Contents/MacOS/",
      path.join(homeDir, "Applications", "Lico.app", "Contents", "MacOS") + "/",
      path.join(homeDir, "Applications", "LicoUp.app", "Contents", "MacOS") + "/",
      "Contents/MacOS/SkyLab",
      "LicoCustody.app/Contents/MacOS/lico",
      "LicoUpCustody.app/Contents/MacOS/licoup",
    ];
    for (const line of ps.stdout.split(/\r?\n/u)) {
      const match = /^\s*(\d+)\s+(.+)$/u.exec(line);
      if (!match) continue;
      const pid = Number.parseInt(match[1], 10);
      const command = match[2];
      if (!pidExists(pid)) continue;
      if (matchers.some((needle) => command.includes(needle))) {
        pids.add(pid);
      }
    }
  }

  const stopped = [];
  for (const pid of pids) {
    try {
      process.kill(pid, "SIGTERM");
      stopped.push(pid);
    } catch {
      // Process may have exited already.
    }
  }
  if (stopped.length > 0) {
    const deadline = Date.now() + 3000;
    while (Date.now() < deadline && stopped.some((pid) => pidExists(pid))) {
      sleepMs(100);
    }
    for (const pid of stopped) {
      if (pidExists(pid)) {
        try {
          process.kill(pid, "SIGKILL");
        } catch {
          // Process exited concurrently.
        }
      }
    }
    sleepMs(150);
  }
  return stopped;
}

function defaultUnregisterApps(appPaths) {
  if (!existsSync(LSREGISTER_PATH)) return;
  for (const appPath of appPaths) {
    if (!appPath.endsWith(".app") || !existsSync(appPath)) continue;
    spawnSync(LSREGISTER_PATH, ["-u", appPath], { stdio: "ignore" });
  }
}

function defaultFlushPreferences(domains) {
  for (const domain of domains) {
    spawnSync("/usr/bin/defaults", ["delete", domain], { stdio: "ignore" });
  }
  spawnSync("/usr/bin/killall", ["cfprefsd"], { stdio: "ignore" });
}

function utcTimestampId(now = new Date()) {
  const pad = (n, width = 2) => String(n).padStart(width, "0");
  return [
    now.getUTCFullYear(),
    pad(now.getUTCMonth() + 1),
    pad(now.getUTCDate()),
    "T",
    pad(now.getUTCHours()),
    pad(now.getUTCMinutes()),
    pad(now.getUTCSeconds()),
    "Z",
  ].join("");
}

function copyTree(sourcePath, destinationPath) {
  mkdirSync(path.dirname(destinationPath), { recursive: true });
  const info = lstatSync(sourcePath);
  if (info.isSymbolicLink()) {
    symlinkSync(readlinkSync(sourcePath), destinationPath);
    return;
  }
  if (info.isDirectory()) {
    cpSync(sourcePath, destinationPath, {
      recursive: true,
      verbatimSymlinks: true,
      preserveTimestamps: true,
    });
    return;
  }
  copyFileSync(sourcePath, destinationPath);
}

export function archiveAndCleanClientState({
  homeDir = os.homedir(),
  applicationsDir = "/Applications",
  usrLocalBinDir = "/usr/local/bin",
  backupRoot = path.join(homeDir, ".lico-acceptance-backups"),
  noBackup = false,
  dryRun = false,
  tmpDirs = ["/private/tmp", os.tmpdir()],
  uid = typeof process.getuid === "function" ? process.getuid() : null,
  now = new Date(),
  stopProcesses = () => stopRunningClientProcesses({ homeDir }),
  unregisterApps = defaultUnregisterApps,
  flushPreferences = defaultFlushPreferences,
} = {}) {
  const plan = buildAcceptanceCleanupPlan({
    homeDir,
    applicationsDir,
    usrLocalBinDir,
    tmpDirs,
    uid,
  });

  if (dryRun) {
    return {
      ok: true,
      dryRun: true,
      stoppedPids: [],
      backupId: null,
      backupPath: null,
      plannedBackupPaths: plan.backupEntries.map((entry) =>
        publicPath(entry.absolutePath, plan.homeDir),
      ),
      plannedRemovals: [
        ...plan.apps,
        ...plan.cliSymlinks,
        ...plan.backupEntries.map((entry) => entry.absolutePath),
        ...plan.ephemeralPaths,
      ].map((p) => publicPath(p, plan.homeDir)),
      plannedTempSocketDirCount: plan.tempSocketDirs.length,
      remaining: [],
    };
  }

  const stoppedPids = stopProcesses();
  unregisterApps(plan.apps);

  let backupId = null;
  let backupDir = null;
  const archivedItems = [];

  if (!noBackup && plan.backupEntries.length > 0) {
    mkdirSync(backupRoot, { recursive: true, mode: 0o700 });
    chmodSync(backupRoot, 0o700);
    const baseId = utcTimestampId(now);
    backupId = baseId;
    let suffix = 1;
    while (existsSync(path.join(backupRoot, backupId))) {
      backupId = `${baseId}-${suffix++}`;
    }
    backupDir = path.join(backupRoot, backupId);
    mkdirSync(backupDir, { recursive: true, mode: 0o700 });
    chmodSync(backupDir, 0o700);

    for (let index = 0; index < plan.backupEntries.length; index += 1) {
      const entry = plan.backupEntries[index];
      const info = lstatSafe(entry.absolutePath);
      if (!info) continue;
      const slot = `item-${String(index + 1).padStart(2, "0")}`;
      const slotDest = path.join(backupDir, slot);
      copyTree(entry.absolutePath, slotDest);
      archivedItems.push({
        slot,
        homeRelativePath: entry.homeRelativePath,
        kind: info.isDirectory() ? "directory" : info.isSymbolicLink() ? "symlink" : "file",
      });
    }

    const manifest = {
      schemaVersion: 1,
      backupId,
      createdAtUtc: now.toISOString(),
      items: archivedItems,
    };
    const manifestPath = path.join(backupDir, "manifest.json");
    writeFileSync(manifestPath, `${JSON.stringify(manifest, null, 2)}\n`, {
      encoding: "utf8",
      mode: 0o600,
    });
    chmodSync(manifestPath, 0o600);
  }

  const removed = [];
  for (const appPath of plan.apps) {
    if (lstatSafe(appPath) === null) continue;
    rmSync(appPath, { recursive: true, force: true });
    removed.push(appPath);
  }
  for (const symlinkPath of plan.cliSymlinks) {
    if (!isManagedCustodyCliSymlink(symlinkPath)) continue;
    unlinkSync(symlinkPath);
    removed.push(symlinkPath);
  }
  for (const entry of plan.backupEntries) {
    if (lstatSafe(entry.absolutePath) === null) continue;
    rmSync(entry.absolutePath, { recursive: true, force: true });
    removed.push(entry.absolutePath);
  }
  for (const ephemeralPath of plan.ephemeralPaths) {
    if (lstatSafe(ephemeralPath) === null) continue;
    rmSync(ephemeralPath, { recursive: true, force: true });
    removed.push(ephemeralPath);
  }
  for (const socketDir of plan.tempSocketDirs) {
    if (lstatSafe(socketDir) === null) continue;
    rmSync(socketDir, { recursive: true, force: true });
    removed.push(socketDir);
  }

  flushPreferences(plan.preferenceDomains);

  // Verify zero active allowlist paths remain after cleanup.
  const remaining = [];
  for (const checkedPath of plan.allCheckedAllowlistPaths) {
    if (lstatSafe(checkedPath) !== null) {
      remaining.push(publicPath(checkedPath, plan.homeDir));
    }
  }
  for (const symlinkPath of plan.allCheckedSymlinkCandidates) {
    if (isManagedCustodyCliSymlink(symlinkPath)) {
      remaining.push(publicPath(symlinkPath, plan.homeDir));
    }
  }
  if (remaining.length > 0) {
    throw new Error(`Cleanup incomplete; active residue remains: ${remaining.join(", ")}`);
  }

  return {
    ok: true,
    dryRun: false,
    stoppedPids,
    backupId,
    backupPath: backupDir ? publicPath(backupDir, plan.homeDir) : null,
    archivedCount: archivedItems.length,
    removedCount: removed.length,
    removedTempSocketDirCount: plan.tempSocketDirs.length,
    removedPaths: removed
      .filter((p) => !plan.tempSocketDirs.includes(p))
      .map((p) => publicPath(p, plan.homeDir)),
    remaining,
  };
}

export function restoreAcceptanceBackup({
  homeDir = os.homedir(),
  backupRoot = path.join(homeDir, ".lico-acceptance-backups"),
  backupId = "latest",
  dryRun = false,
  stopProcesses = () => stopRunningClientProcesses({ homeDir }),
  flushPreferences = defaultFlushPreferences,
} = {}) {
  const resolvedHome = path.resolve(homeDir);
  const resolvedBackupRoot = path.resolve(backupRoot);
  if (!existsSync(resolvedBackupRoot)) {
    throw new Error(`Backup root does not exist: ${publicPath(resolvedBackupRoot, resolvedHome)}`);
  }

  const snapshots = readdirSync(resolvedBackupRoot, { withFileTypes: true })
    .filter((entry) => entry.isDirectory())
    .map((entry) => entry.name)
    .filter((name) => existsSync(path.join(resolvedBackupRoot, name, "manifest.json")))
    .sort();

  if (snapshots.length === 0) {
    throw new Error(`No acceptance backups found in ${publicPath(resolvedBackupRoot, resolvedHome)}`);
  }

  const chosenId = backupId === "latest" ? snapshots[snapshots.length - 1] : backupId;
  if (!snapshots.includes(chosenId)) {
    throw new Error(`Acceptance backup not found: ${chosenId}`);
  }

  const snapshotDir = path.join(resolvedBackupRoot, chosenId);
  const manifest = JSON.parse(readFileSync(path.join(snapshotDir, "manifest.json"), "utf8"));
  if (!manifest || !Array.isArray(manifest.items)) {
    throw new Error(`Invalid backup manifest in ${chosenId}`);
  }

  const restoreEntries = [];
  for (const item of manifest.items) {
    const rel = String(item.homeRelativePath || "").trim();
    const slot = String(item.slot || "").trim();
    if (!rel || !slot || path.isAbsolute(rel)) {
      throw new Error(`Invalid backup manifest entry in ${chosenId}`);
    }
    const targetPath = path.resolve(resolvedHome, rel);
    if (!targetPath.startsWith(`${resolvedHome}${path.sep}`)) {
      throw new Error(`Backup entry escapes home directory: ${rel}`);
    }
    const sourcePath = path.resolve(snapshotDir, slot);
    if (!sourcePath.startsWith(`${snapshotDir}${path.sep}`) || lstatSafe(sourcePath) === null) {
      throw new Error(`Backup slot missing: ${slot}`);
    }
    restoreEntries.push({ sourcePath, targetPath, homeRelativePath: rel });
  }

  if (dryRun) {
    return {
      ok: true,
      dryRun: true,
      restoredBackupId: chosenId,
      restoredPaths: restoreEntries.map((entry) => publicPath(entry.targetPath, resolvedHome)),
    };
  }

  const stoppedPids = stopProcesses();
  for (const entry of restoreEntries) {
    if (lstatSafe(entry.targetPath) !== null) {
      rmSync(entry.targetPath, { recursive: true, force: true });
    }
    copyTree(entry.sourcePath, entry.targetPath);
  }
  flushPreferences([]);

  return {
    ok: true,
    dryRun: false,
    stoppedPids,
    restoredBackupId: chosenId,
    restoredPaths: restoreEntries.map((entry) => publicPath(entry.targetPath, resolvedHome)),
  };
}

function rpcLineReader(child) {
  let buffer = "";
  const pending = [];
  const lines = [];
  child.stdout.on("data", (chunk) => {
    buffer += chunk;
    for (;;) {
      const newline = buffer.indexOf("\n");
      if (newline < 0) break;
      const line = buffer.slice(0, newline).trim();
      buffer = buffer.slice(newline + 1);
      if (!line) continue;
      lines.push(line);
      const waiter = pending.shift();
      if (waiter) waiter(line);
    }
  });
  return () =>
    new Promise((resolve, reject) => {
      if (lines.length) {
        resolve(lines.shift());
        return;
      }
      const waiter = (line) => {
        clearTimeout(timer);
        resolve(line);
      };
      const timer = setTimeout(() => {
        const index = pending.indexOf(waiter);
        if (index >= 0) pending.splice(index, 1);
        reject(new Error("smoke rpc response timeout"));
      }, 20_000);
      timer.unref();
      pending.push(waiter);
    });
}

async function smokeCheckBundledCustodyHelper(helperBin) {
  const home = mkdtempSync(path.join(os.tmpdir(), "lico-dmg-smoke-"));
  chmodSync(home, 0o700);
  const { env, dataHome } = createDesktopTestHomes(home);
  env.PATH = process.env.PATH;
  const prefix = cliPrefix(dataHome);
  const host = spawn(helperBin, [...prefix, "conversation", "serve", "--stdio"], {
    env,
    stdio: ["pipe", "pipe", "ignore"],
  });
  try {
    const nextLine = rpcLineReader(host);
    const request = (id, method, params) => {
      host.stdin.write(`${JSON.stringify({ jsonrpc: "2.0", id, method, params })}\n`);
      return nextLine().then((line) => JSON.parse(line));
    };
    const ping = await request(1, "rpc.ping", {});
    if (ping?.result?.ok !== true) {
      throw new Error("DMG smoke rpc.ping rejected");
    }
    const list = await request(2, "client.conversation.execute", {
      action: "conversation.list",
    });
    if (list?.result?.ok !== true) {
      throw new Error("DMG smoke conversation.list rejected");
    }
    await request(3, "shutdown", { host: true });
    host.stdin.end();
  } finally {
    host.kill("SIGTERM");
    spawnSync(helperBin, [...prefix, "rpc", "conversation-host", "--stop"], { env });
    rmSync(home, { recursive: true, force: true });
  }
}

function stageCliSidecar(cliBin) {
  const stagingDir = path.join(repoRoot, "build", "native-artifacts", "macos-arm64");
  mkdirSync(stagingDir, { recursive: true });
  const staged = path.join(stagingDir, "lico");
  copyFileSync(cliBin, staged);
  chmodSync(staged, 0o755);
  return stagingDir;
}

async function buildAndVerifyReleaseDmg(options, env) {
  const cliEnv = { ...env };
  if (options.cliRepo) cliEnv.LICO_CLI_REPO = options.cliRepo;
  if (options.cliBin) cliEnv.LICO_CLI_BIN = options.cliBin;

  const flutterEnv = resolvePinnedFlutterEnv(repoRoot, cliEnv);
  const sourceApp = path.join(
    desktopRoot,
    "build",
    "macos",
    "Build",
    "Products",
    "Release",
    "Lico.app",
  );
  const reuseExistingReleaseApp =
    (options.skipFlutterBuild || options.dmgOnly) && existsSync(sourceApp);

  if (!reuseExistingReleaseApp) {
    const cliBin = resolveCliBinary({ skipCliBuild: options.skipCliBuild }, cliEnv);
    const cliStagingDir = stageCliSidecar(cliBin);
    const buildEnv = {
      ...flutterEnv,
      LICO_CLI_ARTIFACTS_DIR: cliStagingDir,
    };
    delete buildEnv.LICO_CLIENT_SKIP_XCODE_SIDECAR_BUNDLE;

    runChecked("flutter", ["build", "macos", "--release", "-t", "lib/main.dart"], {
      cwd: desktopRoot,
      env: buildEnv,
    });
  }

  if (!existsSync(sourceApp)) {
    throw new Error("Release flutter build did not produce Lico.app");
  }

  const signingIdentity = resolveLocalSigningIdentity({
    signIdentity: options.signIdentity,
    environment: flutterEnv,
  });
  if (!reuseExistingReleaseApp) {
    stampLocalMacosBundle(sourceApp);
    signMacosRunnable(
      { appPath: sourceApp },
      { platform: "macos", mode: "release", signIdentity: signingIdentity },
    );
  }

  const acceptanceRoot = path.join(repoRoot, "build", "macos-acceptance");
  mkdirSync(acceptanceRoot, { recursive: true });
  const stageRoot = mkdtempSync(path.join(acceptanceRoot, ".stage-"));
  const volumeDir = path.join(stageRoot, "volume");
  const mountDir = path.join(stageRoot, "mnt");
  const stagedDmg = path.join(stageRoot, options.dmgName);
  mkdirSync(volumeDir, { recursive: true });
  mkdirSync(mountDir, { recursive: true });

  try {
    runChecked("/usr/bin/ditto", [
      "--noextattr",
      "--norsrc",
      "--noqtn",
      sourceApp,
      path.join(volumeDir, "Lico.app"),
    ]);
    symlinkSync("/Applications", path.join(volumeDir, "Applications"));

    const legalMaterials = [
      [path.join(repoRoot, "LICENSE"), "LicoUp License.txt"],
      [path.join(repoRoot, "NOTICE"), "LicoUp Open Source Notice.txt"],
      [
        path.join(desktopRoot, "packaging", "macos", "LicoUp Privacy Policy.html"),
        "LicoUp Privacy Policy.html",
      ],
    ];
    const hiddenFileNames = [];
    for (const [src, destName] of legalMaterials) {
      if (existsSync(src)) {
        copyFileSync(src, path.join(volumeDir, destName));
        hiddenFileNames.push(destName);
      }
    }

    const layoutInfo = buildStyledMacosDmg({
      stageDir: volumeDir,
      outputDmg: stagedDmg,
      repoRoot,
      volumeName: "Lico",
      hiddenFileNames,
    });

    if (signingIdentity !== "-") {
      runChecked("/usr/bin/codesign", [
        "--force",
        "--sign",
        signingIdentity,
        "--timestamp=none",
        stagedDmg,
      ]);
    }

    // Mount read-only and verify codesign + stdio RPC smoke before touching the host!
    runChecked("/usr/bin/hdiutil", [
      "attach",
      "-readonly",
      "-nobrowse",
      "-mountpoint",
      mountDir,
      stagedDmg,
    ]);
    try {
      const mountedApp = path.join(mountDir, "Lico.app");
      runChecked("/usr/bin/codesign", ["--verify", "--deep", "--strict", mountedApp]);
      const mountedHelper = path.join(
        mountedApp,
        "Contents",
        "Helpers",
        "LicoCustody.app",
        "Contents",
        "MacOS",
        "lico",
      );
      if (!statSync(mountedHelper, { throwIfNoEntry: false })?.isFile()) {
        throw new Error("Mounted DMG Lico.app is missing bundled LicoCustody helper");
      }
      await smokeCheckBundledCustodyHelper(mountedHelper);
    } finally {
      spawnSync("/usr/bin/hdiutil", ["detach", mountDir, "-force"], { stdio: "ignore" });
    }

    const snapshot = stableHashFileSnapshot(stagedDmg);
    const shaHex = snapshot.digest.replace(/^sha256:/u, "");
    const shaFile = path.join(acceptanceRoot, `${options.dmgName}.sha256`);
    writeFileSync(shaFile, `${shaHex}  ${options.dmgName}\n`, "utf8");

    mkdirSync(options.outputDir, { recursive: true });
    const finalDmgPath = path.join(options.outputDir, options.dmgName);
    const atomicTmpDmg = path.join(
      options.outputDir,
      `.${options.dmgName}.tmp-${process.pid}-${Date.now()}`,
    );
    copyFileSync(stagedDmg, atomicTmpDmg);
    renameSync(atomicTmpDmg, finalDmgPath);

    return {
      dmgPath: publicPath(finalDmgPath),
      sha256Path: publicPath(shaFile),
      digest: snapshot.digest,
      sizeBytes: snapshot.size,
      signingIdentity: signingIdentity === "-" ? "ad-hoc" : "local-identity",
      layoutMode: layoutInfo.layoutMode,
      hasVolumeIcon: layoutInfo.hasVolumeIcon,
      windowBounds: layoutInfo.windowBounds,
      smoke: "codesign+rpc.ping+conversation.list",
    };
  } finally {
    rmSync(stageRoot, { recursive: true, force: true });
  }
}

function printUsage() {
  console.log(`Usage: npm run client:acceptance:macos -- [options]
  --cli-repo <dir>          Path to Lico-CLI checkout (sets LICO_CLI_REPO)
  --cli-bin <file>          Path to prebuilt Release lico binary (sets LICO_CLI_BIN)
  --skip-cli-build          Reuse existing Release lico binary
  --skip-flutter-build      Reuse existing signed Release Lico.app when present
  --dmg-only                Repackage & verify DMG only (skip Phase 2 uninstall)
  --output-dir <dir>        Destination folder for DMG (default: ~/Downloads)
  --dmg-name <name>         Output DMG filename (default: Lico-macos-arm64.dmg)
  --backup-root <dir>       Backup archive root (default: ~/.lico-acceptance-backups)
  --no-backup               Skip archiving existing user state before cleanup
  --sign-identity <id>      Override codesign identity
  --dry-run                 Inspect cleanup/restore plan without modifying files
  --restore [latest|<id>]   Restore previously archived client state`);
}

async function main() {
  if (process.platform !== "darwin" || process.arch !== "arm64") {
    throw new Error("client:acceptance:macos supports macOS arm64 only.");
  }
  const options = parseArguments(process.argv.slice(2));
  if (options.help) {
    printUsage();
    return;
  }

  if (options.restore !== null) {
    const result = restoreAcceptanceBackup({
      backupRoot: options.backupRoot,
      backupId: options.restore,
      dryRun: options.dryRun,
    });
    console.log(JSON.stringify(result, null, 2));
    return;
  }

  if (options.dryRun) {
    const cleanup = archiveAndCleanClientState({
      backupRoot: options.backupRoot,
      noBackup: options.noBackup,
      dryRun: true,
    });
    console.log(
      JSON.stringify(
        {
          ok: true,
          dryRun: true,
          plannedDmgPath: publicPath(path.join(options.outputDir, options.dmgName)),
          cleanup,
        },
        null,
        2,
      ),
    );
    return;
  }

  // Phase 1: Build, sign, mount-verify, and deliver DMG BEFORE touching installed Lico.app.
  const artifact = await buildAndVerifyReleaseDmg(options, process.env);

  if (options.dmgOnly) {
    console.log(
      JSON.stringify(
        {
          ok: true,
          dmgOnly: true,
          artifact,
        },
        null,
        2,
      ),
    );
    return;
  }

  // Phase 2: Uninstall installed Lico.app, archive user state (0700), and wipe residue.
  const cleanup = archiveAndCleanClientState({
    backupRoot: options.backupRoot,
    noBackup: options.noBackup,
    dryRun: false,
  });

  console.log(
    JSON.stringify(
      {
        ok: true,
        artifact,
        cleanup,
      },
      null,
      2,
    ),
  );
}

if (fileURLToPath(import.meta.url) === path.resolve(process.argv[1] || "")) {
  try {
    await main();
  } catch (error) {
    console.error(error instanceof Error ? error.message : error);
    process.exitCode = 1;
  }
}
