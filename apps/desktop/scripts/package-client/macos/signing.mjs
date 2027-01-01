import {
  existsSync,
  copyFileSync,
  chmodSync,
  mkdirSync,
  readFileSync,
  readdirSync,
  readlinkSync,
  rmSync,
  statSync,
  symlinkSync,
  writeFileSync,
} from "node:fs";
import os from "node:os";
import path from "node:path";
import process from "node:process";
import { pathToFileURL } from "node:url";
import { createHash } from "node:crypto";

import {
  packageClientRuntime,
  packageFailure,
} from "../cli-policy.mjs";
import { capturePackageProcess, runPackageProcess } from "../process-runner.mjs";
import { resolveLocalSigningIdentity, verifyAnchoredRequirement } from "./local-signing-identity.mjs";
import { macosAppDirFromBundle, macosCustodyHelper, macosCustodyHelperPaths } from "./metadata.mjs";

export function assertMacosSigningPreflight(options, dependencies = {}) {
  if (options.platform !== "macos") return;
  const templatePath = macosEntitlementsPath(options);
  if (!existsSync(templatePath)) packageFailure("macos_entitlements_missing");
  if (options.macosCustodySigning) {
    macosCustodySigningConfiguration(dependencies);
  } else {
    options.localSigningIdentity = localIdentity(options, dependencies);
  }
}

function localIdentity(options, dependencies) {
  if (options.productionEntitlements) packageFailure("macos_production_profiles_required");
  return options.localSigningIdentity ?? resolveLocalSigningIdentity({ ...dependencies, signIdentity: options.signIdentity });
}

export function packageSigningPolicyRecord(options) {
  if (options.platform !== "macos") {
    return Object.freeze({
      platform: options.platform,
      signingKind: "platform-default",
      entitlementsFile: "",
      entitlementProfile: "",
      productionEntitlementsRequested: false,
    });
  }
  const identity = options.localSigningIdentity ?? options.signIdentity;
  return Object.freeze({
    platform: "macos",
    signingKind: options.macosCustodySigning
      ? "local-provisioned-developer-id-codesign"
      : identity === "-" ? "local-ad-hoc-codesign"
      : identity ? "local-identity-codesign" : "local-auto-codesign",
    custodyHelper: macosCustodyHelper.relativeExecutablePath,
    custodyProvisioningRequested: options.macosCustodySigning === true,
    entitlementsFile: path.relative(
      packageClientRuntime.workspaceRoot,
      macosEntitlementsPath(options),
    ),
    entitlementProfile: macosEntitlementsProfile(options),
    productionEntitlementsRequested:
      options.productionEntitlements === true,
    nonDryRunRequiresAppIdentifierPrefix:
      options.productionEntitlements === true,
  });
}

function assertNoBuildPaths(appDir, stagedRoot) {
  const roots = [os.homedir(), packageClientRuntime.workspaceRoot, process.env.CARGO_HOME, process.env.RUSTUP_HOME, stagedRoot];
  const needles = [...new Set(roots.filter((root) => root && path.isAbsolute(root) && root !== path.parse(root).root))]
    .flatMap((root) => [Buffer.from(root), Buffer.from(pathToFileURL(root).href)]);
  function inspect(dir) {
    for (const item of readdirSync(dir, { withFileTypes: true })) {
      const file = path.join(dir, item.name);
      if (item.isDirectory()) {
        inspect(file);
        continue;
      }
      if (!item.isFile() && !item.isSymbolicLink()) packageFailure("macos_bundle_entry_invalid");
      const bytes = item.isSymbolicLink() ? readlinkSync(file, { encoding: "buffer" }) : readFileSync(file);
      if (needles.some((needle) => bytes.includes(needle))) packageFailure("macos_bundle_contains_build_path");
    }
  }
  inspect(appDir);
}

export function signMacosBundle(bundle, copiedArtifacts, options, dependencies = {}) {
  if (options.platform !== "macos") return;
  const appDir = macosAppDirFromBundle(bundle);
  if (options.mode === "release") assertNoBuildPaths(appDir, options.flutterBuildProjectRoot);
  signApplication(appDir, copiedArtifacts, options, dependencies);
}

export function signMacosRunnable(runnable, options, dependencies = {}) {
  if (options.platform === "macos") signApplication(runnable.appPath, [], options, dependencies);
}

function signApplication(appDir, copiedArtifacts, options, dependencies) {
  const signing = options.macosCustodySigning
    ? macosCustodySigningConfiguration(dependencies) : null;
  const identity = signing?.identity ?? localIdentity(options, dependencies);
  const helper = macosCustodyHelperPaths(appDir);
  prepareMacosProfiles(appDir, signing);
  const entitlements = macosEntitlementsPathForSigning(options, signing?.prefix, dependencies.signingRoot);
  const run = dependencies.runProcess ?? runPackageProcess;
  const sign = (artifact, rights) => {
    const args = ["--force", "--sign", identity, "--timestamp=none"];
    if (signing) args.push("--options", "runtime");
    if (rights) args.push("--entitlements", rights);
    run("codesign", [...args, artifact], { failureCode: "macos_codesign_failed", stage: "macos-signing" });
    if (signing && artifact !== appDir) {
      run("codesign", ["--verify", "--strict", artifact], {
        failureCode: "macos_codesign_verification_failed", stage: "macos-signing",
      });
    }
  };
  for (const framework of repairMacosFrameworkSymlinks(appDir)) sign(framework);
  for (const artifact of copiedArtifacts) {
    if (path.resolve(artifact) !== helper.executablePath && statSync(artifact, { throwIfNoEntry: false })?.isFile()) {
      sign(artifact);
    }
  }
  sign(helper.appPath, signing
    ? custodyEntitlementsPathForSigning(signing.prefix, dependencies.signingRoot) : entitlements);
  sign(appDir, entitlements);
  run("codesign", ["--verify", "--deep", "--strict", appDir], {
    failureCode: "macos_codesign_verification_failed", stage: "macos-signing",
  });
  if (identity !== "-") verifyAnchoredRequirement(appDir, dependencies.inspect);
}

export function validateMacosCustodyProfile(profile, { bundleId, prefix, identity }, now = Date.now()) {
  const entitlements = profile?.Entitlements || {};
  const allows = (value, requested) => typeof value === "string" &&
    (value === requested || (value.endsWith(".*") && requested.startsWith(value.slice(0, -1))));
  const applicationId = entitlements["com.apple.application-identifier"];
  const group = `${prefix}${packageClientRuntime.bundleId}`;
  if (profile?.ProvisionsAllDevices !== true ||
      !(Date.parse(profile?.ExpirationDate) > now) ||
      !allows(applicationId, `${prefix}${bundleId}`) ||
      !Array.isArray(entitlements["keychain-access-groups"]) ||
      !entitlements["keychain-access-groups"].some((value) => allows(value, group))) {
    packageFailure("macos_custody_profile_scope_invalid");
  }
  const certificates = profile?.DeveloperCertificates;
  if (!Array.isArray(certificates) || !certificates.some((certificate) =>
    typeof certificate === "string" && createHash("sha1")
      .update(Buffer.from(certificate, "base64")).digest("hex").toUpperCase() === identity)) {
    packageFailure("macos_custody_profile_certificate_mismatch");
  }
}

export function macosCustodySigningConfiguration({
  environment = process.env, readProfile = readMacosProvisioningProfile,
} = {}) {
  const identity = String(environment.LICO_MACOS_SIGNING_IDENTITY || "").trim().toUpperCase();
  if (!/^[A-F0-9]{40}$/u.test(identity)) packageFailure("macos_custody_signing_identity_invalid");
  const prefix = macosAppIdentifierPrefix(environment);
  const appProfile = String(environment.LICO_MACOS_APP_PROVISIONING_PROFILE || "").trim();
  const helperProfile = String(environment.LICO_MACOS_CUSTODY_PROVISIONING_PROFILE || "").trim();
  for (const [profilePath, bundleId] of [[appProfile, packageClientRuntime.bundleId],
    [helperProfile, macosCustodyHelper.bundleId]]) {
    if (!profilePath || !existsSync(profilePath)) packageFailure("macos_custody_profile_missing");
    validateMacosCustodyProfile(readProfile(profilePath), { bundleId, prefix, identity });
  }
  return { identity, prefix, appProfile, helperProfile };
}

export function readMacosProvisioningProfile(profilePath, capture = capturePackageProcess) {
  const options = { failureCode: "macos_custody_profile_decode_failed", stage: "macos-signing" };
  const plist = capture("/usr/bin/security", ["cms", "-D", "-i", profilePath], options);
  // A full profile contains plist dates and data, which are not JSON types.
  // Let Apple's parser extract only the metadata needed by this signing mode.
  const extract = (key, format = "raw") => capture("/usr/bin/plutil",
    ["-extract", key, format, "-o", "-", "-"],
    { ...options, input: plist, stdio: ["pipe", "pipe", "pipe"] }).trim();
  try {
    const certificateCount = Number(extract("DeveloperCertificates"));
    if (!Number.isSafeInteger(certificateCount) || certificateCount < 1) {
      packageFailure("macos_custody_profile_decode_failed");
    }
    return {
      Entitlements: JSON.parse(extract("Entitlements", "json")),
      ProvisionsAllDevices: extract("ProvisionsAllDevices") === "true",
      ExpirationDate: extract("ExpirationDate"),
      DeveloperCertificates: Array.from({ length: certificateCount }, (_, index) =>
        extract(`DeveloperCertificates.${index}`)),
    };
  } catch { packageFailure("macos_custody_profile_decode_failed"); }
}

function prepareMacosProfiles(appDir, signing) {
  const helper = macosCustodyHelperPaths(appDir);
  if (!existsSync(helper.executablePath)) packageFailure("macos_custody_helper_missing");
  const appProfilePath = path.join(appDir, "Contents", "embedded.provisionprofile");
  if (signing) {
    copyFileSync(signing.appProfile, appProfilePath);
    copyFileSync(signing.helperProfile, helper.profilePath);
  } else {
    // A reused staging directory must not advertise a previous signed build's profile.
    rmSync(appProfilePath, { force: true });
    rmSync(helper.profilePath, { force: true });
  }
}

function custodyEntitlementsPathForSigning(prefix, signingRoot = defaultMacosSigningRoot()) {
  const template = path.join(packageClientRuntime.flutterClientRoot, "macos", "CustodyHelper", "ProductionRelease.entitlements");
  const target = path.join(signingRoot, "release", "CustodyRelease.resolved.entitlements");
  mkdirSync(path.dirname(target), { recursive: true });
  writeFileSync(target, readFileSync(template, "utf8").replaceAll("$(AppIdentifierPrefix)", prefix), { mode: 0o600 });
  chmodSync(target, 0o600);
  return target;
}

function macosEntitlementsProfile(options) {
  if (options.mode === "release" && options.productionEntitlements) {
    return "production-release";
  }
  return options.mode === "release" ? "release" : "debug-profile";
}

function macosEntitlementsPath(options) {
  const fileName =
    macosEntitlementsProfile(options) === "production-release"
      ? "ProductionRelease.entitlements"
      : options.mode === "release"
        ? "Release.entitlements"
        : "DebugProfile.entitlements";
  return path.join(
    packageClientRuntime.flutterClientRoot,
    "macos",
    "Runner",
    fileName,
  );
}

function macosAppIdentifierPrefix(environment = process.env) {
  const configured = String(
    environment.LICO_MACOS_APP_IDENTIFIER_PREFIX || "",
  ).trim();
  if (!configured) packageFailure("macos_app_identifier_prefix_missing");
  const normalized = configured.endsWith(".")
    ? configured
    : `${configured}.`;
  if (!/^[A-Z0-9]{10}\.$/u.test(normalized)) {
    packageFailure("macos_app_identifier_prefix_invalid");
  }
  return normalized;
}

function defaultMacosSigningRoot() {
  return path.join(packageClientRuntime.clientBuildRoot, "signing", "macos");
}

function macosEntitlementsPathForSigning(options, prefix, signingRoot = defaultMacosSigningRoot()) {
  const templatePath = macosEntitlementsPath(options);
  if (!existsSync(templatePath)) packageFailure("macos_entitlements_missing");
  if (!options.productionEntitlements) return templatePath;
  const resolved = readFileSync(templatePath, "utf8")
    .replaceAll("$(AppIdentifierPrefix)", prefix || macosAppIdentifierPrefix())
    .replaceAll("$(PRODUCT_BUNDLE_IDENTIFIER)", packageClientRuntime.bundleId);
  if (resolved.includes("$(")) {
    packageFailure("macos_entitlements_placeholder_unresolved");
  }
  const target = path.join(
    signingRoot,
    options.mode,
    "ProductionRelease.resolved.entitlements",
  );
  mkdirSync(path.dirname(target), { recursive: true });
  writeFileSync(target, resolved, { mode: 0o600 });
  chmodSync(target, 0o600);
  return target;
}

function repairMacosFrameworkSymlinks(appDir) {
  const frameworksDir = path.join(appDir, "Contents", "Frameworks");
  if (!existsSync(frameworksDir)) return [];
  const repaired = [];
  for (const entry of readdirSync(frameworksDir)) {
    if (!entry.endsWith(".framework")) continue;
    const frameworkPath = path.join(frameworksDir, entry);
    const frameworkName = path.basename(entry, ".framework");
    const versionsDir = path.join(frameworkPath, "Versions");
    const versionRoot = path.join(versionsDir, "A");
    repaired.push(frameworkPath);
    if (!existsSync(versionRoot)) continue;
    rmSync(path.join(versionsDir, "Current"), { force: true });
    symlinkSync("A", path.join(versionsDir, "Current"));
    const binary = path.join(versionRoot, frameworkName);
    if (existsSync(binary)) {
      rmSync(path.join(frameworkPath, frameworkName), { force: true });
      symlinkSync(
        path.join("Versions", "Current", frameworkName),
        path.join(frameworkPath, frameworkName),
      );
    }
    const resources = path.join(versionRoot, "Resources");
    if (existsSync(resources)) {
      rmSync(path.join(frameworkPath, "Resources"), { force: true });
      symlinkSync(
        path.join("Versions", "Current", "Resources"),
        path.join(frameworkPath, "Resources"),
      );
    }
  }
  return repaired;
}
