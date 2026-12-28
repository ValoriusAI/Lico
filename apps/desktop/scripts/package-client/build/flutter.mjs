import {
  chmodSync,
  copyFileSync,
  cpSync,
  existsSync,
  mkdirSync,
  rmSync,
  writeFileSync,
} from "node:fs";
import path from "node:path";
import process from "node:process";

import {
  canCreateSymlink,
  canCreateWindowsJunction,
  createDesktopPluginJunctions,
} from "../../ensure-windows-plugin-junctions.mjs";

import { withClientToolchainEnv } from "../../../../../tools/scripts/client-toolchain-env.mjs";
import {
  modeDirectoryName,
  packageClientRuntime,
  packageFailure,
} from "../cli-policy.mjs";
import { readPackageJson } from "../config-codec.mjs";
import { prepareStagedPubCache } from "../pub-cache.mjs";
import {
  runFlutterProcess,
  runPackageProcess,
} from "../process-runner.mjs";
import {
  buildSymbolsRoot,
  prepareStagedFlutterSource,
} from "../source-staging.mjs";

export function assertFlutterBuildPrereqs(options) {
  if (options.skipFlutterBuild || options.dryRun) return;
  runFlutterProcess(["--version"], {
    stdio: "ignore",
    failureCode: "flutter_toolchain_unavailable",
    stage: "flutter-preflight",
  });
  if (
    options.platform === "windows" &&
    !canCreateSymlink() &&
    !canUseWindowsJunctionPluginFallback(options)
  ) {
    packageFailure("windows_flutter_symlink_support_unavailable");
  }
}

export function buildFlutterApp(options) {
  if (options.skipFlutterBuild || options.dryRun) return false;
  const stagedRoot = prepareStagedFlutterSource();
  const pubCacheRoot = prepareStagedPubCache();
  options.flutterBuildProjectRoot = stagedRoot;
  cleanStaleFlutterBuildArtifacts(options);
  const flutterEnv = withClientToolchainEnv(process.env, {
    pubCache: pubCacheRoot,
  });
  runFlutterPubGet(stagedRoot, flutterEnv, options);
  if (
    options.platform === "windows" &&
    !canCreateSymlink() &&
    canUseWindowsJunctionPluginFallback(options)
  ) {
    try {
      createDesktopPluginJunctions(stagedRoot, { platforms: ["windows"] });
    } catch (junctionError) {
      packageFailure(junctionError?.code || "flutter_plugin_junction_failed");
    }
  }
  if (options.platform === "macos" && options.mode === "release") {
    // Let Flutter resolve the generated registrant as a package URI, not a staging file URL.
    const file = path.join(stagedRoot, ".dart_tool", "package_config.json");
    const config = readPackageJson(file);
    const name = "licoup_generated_registrant";
    if (config.packages.some((pkg) => pkg.name === name)) packageFailure("flutter_registrant_package_conflict");
    config.packages.push({ name, rootUri: "flutter_build/", packageUri: "" });
    writeFileSync(file, JSON.stringify(config));
  }
  const args = ["build", options.platform, `--${options.mode}`, "--no-pub"];
  if (options.mode === "release") {
    const symbolsDir = path.join(buildSymbolsRoot(options), "dart");
    mkdirSync(symbolsDir, { recursive: true });
    args.push(`--split-debug-info=${symbolsDir}`);
  }
  let flutterBuildEnv =
    options.platform === "macos"
      ? {
          ...flutterEnv,
          ARCHS: "arm64",
          EXCLUDED_ARCHS: "x86_64",
          ONLY_ACTIVE_ARCH: "YES",
          LICO_CLIENT_SKIP_XCODE_SIDECAR_BUNDLE: "1",
        }
      : flutterEnv;
  if (options.platform === "macos") {
    flutterBuildEnv = seedMacosCocoaPodsForStagedBuild(
      stagedRoot,
      flutterBuildEnv,
    );
  }
  runFlutterProcess(args, {
    cwd: stagedRoot,
    env: flutterBuildEnv,
    failureCode: "flutter_app_build_failed",
    stage: "flutter-build",
  });
  return true;
}

/**
 * Clean staging excludes macos/Pods so Flutter re-resolves CocoaPods from CDN.
 * When CDN/TLS is unavailable but the workspace already has a resolved Pods tree,
 * seed that lock+checkout into the staged macOS project and force `pod install
 * --deployment` so packaging does not depend on a live CocoaPods CDN.
 */
function seedMacosCocoaPodsForStagedBuild(stagedRoot, flutterEnv) {
  const workspaceMacos = path.join(
    packageClientRuntime.flutterClientRoot,
    "macos",
  );
  const stagedMacos = path.join(stagedRoot, "macos");
  const workspacePods = path.join(workspaceMacos, "Pods");
  const workspaceLock = path.join(workspaceMacos, "Podfile.lock");
  if (!existsSync(workspacePods) || !existsSync(workspaceLock)) {
    return flutterEnv;
  }
  rmSync(path.join(stagedMacos, "Pods"), { recursive: true, force: true });
  cpSync(workspacePods, path.join(stagedMacos, "Pods"), { recursive: true });
  copyFileSync(workspaceLock, path.join(stagedMacos, "Podfile.lock"));
  const wrapperDir = path.join(stagedRoot, ".licoup-packaging", "bin");
  mkdirSync(wrapperDir, { recursive: true });
  const wrapperPath = path.join(wrapperDir, "pod");
  writeFileSync(
    wrapperPath,
    `#!/bin/sh
set -eu
wrapper_dir="$(CDPATH= cd -- "$(dirname "$0")" && pwd)"
path_without_wrapper="$(printf '%s' "\${PATH:-}" | tr ':' '\\n' | grep -v "^\${wrapper_dir}$" | paste -sd ':' -)"
real_pod="$(PATH="$path_without_wrapper" command -v pod 2>/dev/null || true)"
if [ -z "\${real_pod:-}" ]; then
  for candidate in /opt/homebrew/bin/pod /usr/local/bin/pod; do
    if [ -x "$candidate" ]; then
      real_pod="$candidate"
      break
    fi
  done
fi
if [ -z "\${real_pod:-}" ]; then
  echo "pod executable not found" >&2
  exit 127
fi
if [ "\${1:-}" = "install" ]; then
  shift
  exec "$real_pod" install --deployment "$@"
fi
exec "$real_pod" "$@"
`,
    { encoding: "utf8" },
  );
  chmodSync(wrapperPath, 0o755);
  return {
    ...flutterEnv,
    PATH: `${wrapperDir}${path.delimiter}${flutterEnv.PATH || process.env.PATH || ""}`,
  };
}

export function generateMacosAppIcons(options) {
  if (options.platform !== "macos" || options.skipFlutterBuild) return;
  runPackageProcess(
    process.execPath,
    [
      path.join(
        packageClientRuntime.flutterClientRoot,
        "scripts",
        "generate-macos-app-icon.mjs",
      ),
      "--verify",
    ],
    {
      failureCode: "macos_app_icon_verification_failed",
      stage: "macos-icon-preflight",
    },
  );
}

export function flutterBuildProjectRoot(options) {
  return options.flutterBuildProjectRoot || packageClientRuntime.flutterClientRoot;
}

export function rawFlutterBuildRootForOptions(options) {
  return path.join(flutterBuildProjectRoot(options), "build");
}

export function packagedBundleRoot(options) {
  return path.join(
    packageClientRuntime.clientBuildRoot,
    "bundles",
    options.platform,
    options.mode,
    "bundle",
  );
}

export function runnableClientRoot(options) {
  return path.join(
    packageClientRuntime.clientBuildRoot,
    "runnable",
    options.platform,
    options.mode,
  );
}

function cleanStaleFlutterBuildArtifacts(options) {
  if (options.platform !== "macos") return;
  const productsDir = path.join(
    flutterBuildProjectRoot(options),
    "build",
    "macos",
    "Build",
    "Products",
    modeDirectoryName(options.mode),
  );
  for (const appName of [packageClientRuntime.appName, "LicoUp.app", "licoup.app"]) {
    rmSync(path.join(productsDir, appName), { recursive: true, force: true });
  }
}

function runFlutterPubGet(projectRoot, flutterEnv, options) {
  const args = ["pub", "get", "--offline"];
  try {
    runFlutterProcess(args, {
      cwd: projectRoot,
      env: flutterEnv,
      failureCode: "flutter_pub_get_failed",
      stage: "flutter-pub-get",
    });
  } catch (error) {
    if (!canUseWindowsJunctionPluginFallback(options)) throw error;
    try {
      createDesktopPluginJunctions(projectRoot);
    } catch (junctionError) {
      packageFailure(junctionError?.code || "flutter_plugin_junction_failed");
    }
    runFlutterProcess(args, {
      cwd: projectRoot,
      env: flutterEnv,
      failureCode: "flutter_pub_get_failed",
      stage: "flutter-pub-get-retry",
    });
  }
}

function canUseWindowsJunctionPluginFallback(options) {
  return (
    process.platform === "win32" &&
    options.platform === "windows" &&
    canCreateWindowsJunction()
  );
}
