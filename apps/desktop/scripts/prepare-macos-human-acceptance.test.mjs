import assert from "node:assert/strict";
import {
  existsSync,
  mkdirSync,
  mkdtempSync,
  readFileSync,
  rmSync,
  statSync,
  symlinkSync,
  writeFileSync,
} from "node:fs";
import os from "node:os";
import path from "node:path";
import test from "node:test";

import {
  DMG_LAYOUT,
  renderStarryDmgBackground,
} from "../../../tools/scripts/macos-release/dmg-layout.mjs";
import {
  archiveAndCleanClientState,
  isManagedCustodyCliSymlink,
  parseArguments,
  publicPath,
  resolvePinnedFlutterEnv,
  restoreAcceptanceBackup,
} from "./prepare-macos-human-acceptance.mjs";

function seedFakeEnvironment(root) {
  const homeDir = path.join(root, "home");
  const applicationsDir = path.join(root, "Applications");
  const usrLocalBinDir = path.join(root, "usr-local-bin");
  const tmpDir = path.join(root, "tmp");
  const backupRoot = path.join(homeDir, ".lico-acceptance-backups");

  mkdirSync(path.join(applicationsDir, "Lico.app", "Contents", "Helpers", "LicoCustody.app", "Contents", "MacOS"), {
    recursive: true,
  });
  writeFileSync(
    path.join(applicationsDir, "Lico.app", "Contents", "Helpers", "LicoCustody.app", "Contents", "MacOS", "lico"),
    "fake-lico-bin",
  );
  mkdirSync(path.join(homeDir, ".lico"), { recursive: true });
  writeFileSync(path.join(homeDir, ".lico", "config.json"), '{"theme":"starlit-gold"}');

  mkdirSync(path.join(homeDir, "Library", "Application Support", "Lico"), { recursive: true });
  writeFileSync(
    path.join(homeDir, "Library", "Application Support", "Lico", "state.sqlite3"),
    "sqlite-bytes",
  );
  mkdirSync(path.join(homeDir, "Library", "Application Support", "LicoRollback"), {
    recursive: true,
  });
  writeFileSync(
    path.join(homeDir, "Library", "Application Support", "LicoRollback", "prev.json"),
    "{}",
  );

  // Protected sibling authority directories that MUST NEVER be touched!
  for (const protectedDir of ["LicoUp Release", "LicoUp Developer", "Lico Development"]) {
    const dir = path.join(homeDir, "Library", "Application Support", protectedDir);
    mkdirSync(dir, { recursive: true });
    writeFileSync(path.join(dir, "sentinel.txt"), `keep:${protectedDir}`);
  }

  // Preferences, caches, logs, saved state.
  mkdirSync(path.join(homeDir, "Library", "Preferences"), { recursive: true });
  writeFileSync(
    path.join(homeDir, "Library", "Preferences", "land.lico.desktop.plist"),
    "plist-data",
  );
  mkdirSync(path.join(homeDir, "Library", "Caches", "land.lico.desktop"), { recursive: true });
  writeFileSync(path.join(homeDir, "Library", "Caches", "land.lico.desktop", "cache.bin"), "c");
  mkdirSync(path.join(homeDir, "Library", "Saved Application State", "land.lico.desktop.savedState"), {
    recursive: true,
  });

  // CLI symlinks: managed custody symlink MUST be removed; lico-dev & standalone binary MUST survive!
  mkdirSync(path.join(homeDir, ".local", "bin"), { recursive: true });
  symlinkSync(
    path.join(applicationsDir, "Lico.app", "Contents", "Helpers", "LicoCustody.app", "Contents", "MacOS", "lico"),
    path.join(homeDir, ".local", "bin", "lico"),
  );
  writeFileSync(path.join(homeDir, ".local", "bin", "lico-dev"), "#!/bin/sh\necho dev\n");
  mkdirSync(usrLocalBinDir, { recursive: true });
  writeFileSync(path.join(usrLocalBinDir, "lico"), "standalone-non-symlink-binary");

  // Temp conversation socket dir owned by current user.
  mkdirSync(path.join(tmpDir, "lico-conversation-abc"), { recursive: true });
  mkdirSync(path.join(tmpDir, "unrelated-temp-dir"), { recursive: true });

  return { homeDir, applicationsDir, usrLocalBinDir, tmpDir, backupRoot };
}

test("parseArguments applies safe defaults and validates flags", () => {
  const opts = parseArguments(
    ["--skip-cli-build", "--skip-flutter-build", "--dmg-only", "--dry-run", "--restore"],
    {
      homeDir: "/virtual/home",
    },
  );
  assert.equal(opts.skipCliBuild, true);
  assert.equal(opts.skipFlutterBuild, true);
  assert.equal(opts.dmgOnly, true);
  assert.equal(opts.dryRun, true);
  assert.equal(opts.restore, "latest");
  assert.equal(opts.outputDir, "/virtual/home/Downloads");
  assert.equal(opts.dmgName, "Lico-macos-arm64.dmg");
  assert.equal(opts.backupRoot, "/virtual/home/.lico-acceptance-backups");

  assert.throws(() => parseArguments(["--dmg-name", "../bad.dmg"]));
  assert.throws(() => parseArguments(["--unknown-flag"]));
});

test("renderStarryDmgBackground emits a Retina HiDPI TIFF matching DMG_LAYOUT", () => {
  assert.equal(DMG_LAYOUT.width, 660);
  assert.equal(DMG_LAYOUT.height, 420);
  assert.deepEqual(DMG_LAYOUT.appPosition, { x: 185, y: 190 });
  assert.deepEqual(DMG_LAYOUT.applicationsPosition, { x: 475, y: 190 });

  const root = mkdtempSync(path.join(os.tmpdir(), "lico-dmg-bg-test-"));
  try {
    const tiffPath = path.join(root, ".background", "background.tiff");
    renderStarryDmgBackground(tiffPath, root);
    const bytes = readFileSync(tiffPath);
    assert.ok(bytes.length > 20_000, "background.tiff should be a non-empty HiDPI TIFF");
    const magic = bytes.subarray(0, 2).toString("ascii");
    assert.ok(magic === "II" || magic === "MM", "background.tiff should have valid TIFF header");
  } finally {
    rmSync(root, { recursive: true, force: true });
  }
});

test("resolvePinnedFlutterEnv auto-detects build/toolchain/flutter-* and pub-cache", () => {
  const root = mkdtempSync(path.join(os.tmpdir(), "lico-flutter-env-test-"));
  try {
    const flutterBin = path.join(root, "build", "toolchain", "flutter-3.50.4", "bin");
    const pubCache = path.join(root, "build", "toolchain", "pub-cache");
    mkdirSync(flutterBin, { recursive: true });
    mkdirSync(pubCache, { recursive: true });
    writeFileSync(path.join(flutterBin, "flutter"), "#!/bin/sh\n");

    const resolved = resolvePinnedFlutterEnv(root, {
      PATH: "/usr/bin:/bin",
      LICO_CLIENT_SKIP_XCODE_SIDECAR_BUNDLE: "1",
    });
    assert.equal(resolved.FLUTTER_ROOT, path.join(root, "build", "toolchain", "flutter-3.50.4"));
    assert.equal(resolved.PUB_CACHE, pubCache);
    assert.equal(resolved.LICO_CLIENT_SKIP_XCODE_SIDECAR_BUNDLE, undefined);
    assert.ok(resolved.PATH.startsWith(`${flutterBin}${path.delimiter}`));
  } finally {
    rmSync(root, { recursive: true, force: true });
  }
});

test("dry-run inventories targets without mutating disk, then clean + restore preserves protected siblings", () => {
  const root = mkdtempSync(path.join(os.tmpdir(), "lico-acceptance-test-"));
  try {
    const { homeDir, applicationsDir, usrLocalBinDir, tmpDir, backupRoot } =
      seedFakeEnvironment(root);

    assert.equal(isManagedCustodyCliSymlink(path.join(homeDir, ".local", "bin", "lico")), true);
    assert.equal(isManagedCustodyCliSymlink(path.join(homeDir, ".local", "bin", "lico-dev")), false);
    assert.equal(isManagedCustodyCliSymlink(path.join(usrLocalBinDir, "lico")), false);

    // 1. Dry-run reports inventory cleanly and modifies nothing.
    const dryReport = archiveAndCleanClientState({
      homeDir,
      applicationsDir,
      usrLocalBinDir,
      backupRoot,
      tmpDirs: [tmpDir],
      dryRun: true,
    });
    assert.equal(dryReport.dryRun, true);
    assert.ok(dryReport.plannedBackupPaths.includes("~/.lico"));
    assert.ok(dryReport.plannedBackupPaths.includes("~/Library/Application Support/Lico"));
    assert.ok(dryReport.plannedRemovals.includes("~/.local/bin/lico"));
    assert.equal(existsSync(path.join(applicationsDir, "Lico.app")), true);
    assert.equal(existsSync(path.join(homeDir, ".lico")), true);

    // 2. Real clean archives state (0700), removes allowlist only, preserves protected siblings!
    const unregistered = [];
    const flushedDomains = [];
    const cleanReport = archiveAndCleanClientState({
      homeDir,
      applicationsDir,
      usrLocalBinDir,
      backupRoot,
      tmpDirs: [tmpDir],
      dryRun: false,
      now: new Date("2027-01-02T10:00:00.000Z"),
      stopProcesses: () => [99991],
      unregisterApps: (apps) => unregistered.push(...apps),
      flushPreferences: (domains) => flushedDomains.push(...domains),
    });

    assert.equal(cleanReport.ok, true);
    assert.equal(cleanReport.backupId, "20270102T100000Z");
    assert.equal(cleanReport.backupPath, "~/.lico-acceptance-backups/20270102T100000Z");
    assert.deepEqual(cleanReport.remaining, []);
    assert.ok(unregistered.includes(path.join(applicationsDir, "Lico.app")));
    assert.deepEqual(flushedDomains, [
      "land.lico.desktop",
      "land.lico.licoup",
      "dev.licoland.licoup",
    ]);

    // Backup root & snapshot are 0700.
    const backupDir = path.join(backupRoot, cleanReport.backupId);
    assert.equal(statSync(backupRoot).mode & 0o777, 0o700);
    assert.equal(statSync(backupDir).mode & 0o777, 0o700);

    // Active allowlist items are completely gone.
    assert.equal(existsSync(path.join(applicationsDir, "Lico.app")), false);
    assert.equal(existsSync(path.join(homeDir, ".lico")), false);
    assert.equal(existsSync(path.join(homeDir, "Library", "Application Support", "Lico")), false);
    assert.equal(
      existsSync(path.join(homeDir, "Library", "Application Support", "LicoRollback")),
      false,
    );
    assert.equal(
      existsSync(path.join(homeDir, "Library", "Preferences", "land.lico.desktop.plist")),
      false,
    );
    assert.equal(existsSync(path.join(homeDir, ".local", "bin", "lico")), false);
    assert.equal(existsSync(path.join(tmpDir, "lico-conversation-abc")), false);

    // Protected sibling authority dirs, lico-dev, standalone binary, and unrelated tmp survive 100%!
    for (const protectedDir of ["LicoUp Release", "LicoUp Developer", "Lico Development"]) {
      const sentinel = path.join(
        homeDir,
        "Library",
        "Application Support",
        protectedDir,
        "sentinel.txt",
      );
      assert.equal(readFileSync(sentinel, "utf8"), `keep:${protectedDir}`);
    }
    assert.equal(existsSync(path.join(homeDir, ".local", "bin", "lico-dev")), true);
    assert.equal(readFileSync(path.join(usrLocalBinDir, "lico"), "utf8"), "standalone-non-symlink-binary");
    assert.equal(existsSync(path.join(tmpDir, "unrelated-temp-dir")), true);

    // 3. Simulate user fresh-install test writing new config, then `--restore latest` restores original state!
    mkdirSync(path.join(homeDir, ".lico"), { recursive: true });
    writeFileSync(path.join(homeDir, ".lico", "config.json"), '{"theme":"fresh-test"}');

    const restoreReport = restoreAcceptanceBackup({
      homeDir,
      backupRoot,
      backupId: "latest",
      stopProcesses: () => [],
      flushPreferences: () => {},
    });
    assert.equal(restoreReport.ok, true);
    assert.equal(restoreReport.restoredBackupId, "20270102T100000Z");
    assert.equal(
      readFileSync(path.join(homeDir, ".lico", "config.json"), "utf8"),
      '{"theme":"starlit-gold"}',
    );
    assert.equal(
      readFileSync(path.join(homeDir, "Library", "Application Support", "Lico", "state.sqlite3"), "utf8"),
      "sqlite-bytes",
    );
    assert.equal(
      readFileSync(path.join(homeDir, "Library", "Preferences", "land.lico.desktop.plist"), "utf8"),
      "plist-data",
    );
    assert.equal(publicPath(path.join(homeDir, ".lico"), homeDir), "~/.lico");
  } finally {
    rmSync(root, { recursive: true, force: true });
  }
});
