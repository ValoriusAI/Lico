#!/usr/bin/env node

import { spawnSync } from "node:child_process";
import { createHash } from "node:crypto";
import {
  closeSync,
  copyFileSync,
  cpSync,
  existsSync,
  mkdirSync,
  openSync,
  readFileSync,
  rmSync,
  statSync,
  writeFileSync,
  writeSync,
} from "node:fs";
import path from "node:path";
import process from "node:process";
import { fileURLToPath, pathToFileURL } from "node:url";

import { inspectWindowsPeFile } from "../../../../tools/scripts/lib/windows-pe-facts.mjs";
import { packageClientRuntime, packageFailure } from "./cli-policy.mjs";
import { packageClient } from "./orchestrator.mjs";
import { clientProductIdentity } from "./product-identity.mjs";

const TRAILER_MAGIC = Buffer.from("LICOSETP", "ascii");

function parseArgs(argv = process.argv.slice(2)) {
  let outputDir = path.join(
    packageClientRuntime.workspaceRoot,
    "build",
    "apps",
    "desktop",
    "native-release",
    "windows-direct-x64",
  );
  for (let i = 0; i < argv.length; i += 1) {
    const arg = argv[i];
    if (arg === "--output-dir" && argv[i + 1]) {
      outputDir = path.resolve(packageClientRuntime.workspaceRoot, argv[++i]);
    } else if (arg.startsWith("--output-dir=")) {
      outputDir = path.resolve(
        packageClientRuntime.workspaceRoot,
        arg.slice("--output-dir=".length),
      );
    } else {
      packageFailure("windows_release_option_invalid");
    }
  }
  return Object.freeze({ outputDir });
}

function systemTarExecutable() {
  const systemRoot = process.env.SystemRoot || "C:\\Windows";
  const tarExe = path.join(systemRoot, "System32", "tar.exe");
  if (!existsSync(tarExe)) {
    packageFailure("windows_system_tar_missing");
  }
  return tarExe;
}

function runChecked(program, args, { cwd = packageClientRuntime.workspaceRoot, env = process.env, code } = {}) {
  const result = spawnSync(program, args, {
    cwd,
    env,
    encoding: "utf8",
    shell: false,
    stdio: "inherit",
    timeout: 2 * 60 * 60 * 1000,
  });
  if (result.error || result.status !== 0) {
    packageFailure(code || "windows_release_command_failed");
  }
}

function runCapturedJson(program, args, { cwd = packageClientRuntime.workspaceRoot, code } = {}) {
  const result = spawnSync(program, args, {
    cwd,
    env: process.env,
    encoding: "utf8",
    shell: false,
    stdio: ["ignore", "pipe", "pipe"],
    timeout: 120_000,
  });
  if (result.error || result.status !== 0) {
    packageFailure(code || "windows_release_verify_failed");
  }
  try {
    return JSON.parse(String(result.stdout || "").trim());
  } catch {
    packageFailure(code || "windows_release_verify_json_invalid");
  }
}

function stageOptionalMeshrixSidecar(helpersDir) {
  const exePath = String(process.env.LICO_ATTESTED_MESHRIX_ENTRY_EXE || "").trim();
  const expectedSha = String(process.env.LICO_ATTESTED_MESHRIX_ENTRY_SHA256 || "")
    .trim()
    .toLowerCase();
  if (!exePath && !expectedSha) return;
  if (!exePath || !/^[a-f0-9]{64}$/u.test(expectedSha) || !existsSync(exePath)) {
    packageFailure("windows_meshrix_sidecar_attestation_invalid");
  }
  const raw = readFileSync(exePath);
  const actualSha = createHash("sha256").update(raw).digest("hex");
  if (actualSha !== expectedSha) {
    packageFailure("windows_meshrix_sidecar_digest_mismatch");
  }
  const pe = inspectWindowsPeFile(exePath);
  if (pe.architecture !== "x64" || pe.format !== "PE32+") {
    packageFailure("windows_meshrix_sidecar_pe_invalid");
  }
  copyFileSync(exePath, path.join(helpersDir, "meshrix-entry.exe"));
}

function createZipArchive(tarExe, sourceDir, memberArgs, destinationZip) {
  rmSync(destinationZip, { force: true });
  runChecked(
    tarExe,
    ["-a", "-cf", destinationZip, "-C", sourceDir, ...memberArgs],
    { code: "windows_zip_archive_failed" },
  );
  if (!existsSync(destinationZip) || statSync(destinationZip).size <= 22) {
    packageFailure("windows_zip_archive_empty");
  }
}

function buildInstallerStub() {
  const workspaceRoot = packageClientRuntime.workspaceRoot;
  const manifestPath = path.join(
    workspaceRoot,
    "apps",
    "desktop",
    "packaging",
    "windows",
    "installer",
    "Cargo.toml",
  );
  const targetDir = path.join(
    workspaceRoot,
    "build",
    "apps",
    "desktop",
    "windows-installer-target",
  );
  runChecked(
    "cargo",
    [
      "build",
      "--manifest-path",
      manifestPath,
      "--release",
      "--locked",
      "--target-dir",
      targetDir,
    ],
    { code: "windows_installer_stub_compile_failed" },
  );
  const stubExe = path.join(targetDir, "release", "lico-windows-setup.exe");
  if (!existsSync(stubExe)) {
    packageFailure("windows_installer_stub_missing");
  }
  const pe = inspectWindowsPeFile(stubExe);
  if (pe.architecture !== "x64" || pe.format !== "PE32+") {
    packageFailure("windows_installer_stub_pe_invalid");
  }
  return stubExe;
}

function assembleSetupExecutable({
  stubExe,
  portableZipPath,
  setupExePath,
  productVersion,
}) {
  const stubBytes = readFileSync(stubExe);
  const zipBytes = readFileSync(portableZipPath);
  const zipSha256Raw = createHash("sha256").update(zipBytes).digest();
  const zipSha256Hex = zipSha256Raw.toString("hex");
  const metaBytes = Buffer.from(
    JSON.stringify({
      productName: "Lico",
      productVersion,
      publisher: "Valorius",
      targetId: "windows-direct-x64",
    }),
    "utf8",
  );
  const footer = Buffer.alloc(4 + 32 + 8 + 8);
  footer.writeUInt32LE(metaBytes.length, 0);
  zipSha256Raw.copy(footer, 4);
  footer.writeBigUInt64LE(BigInt(zipBytes.length), 36);
  TRAILER_MAGIC.copy(footer, 44);

  rmSync(setupExePath, { force: true });
  const fd = openSync(setupExePath, "w", 0o755);
  try {
    writeSync(fd, stubBytes);
    writeSync(fd, zipBytes);
    writeSync(fd, metaBytes);
    writeSync(fd, footer);
  } finally {
    closeSync(fd);
  }

  const verified = runCapturedJson(
    setupExePath,
    ["--verify-payload", "--json"],
    { code: "windows_setup_self_verify_failed" },
  );
  if (
    verified?.ok !== true ||
    verified.productVersion !== productVersion ||
    verified.payloadSha256 !== zipSha256Hex ||
    verified.payloadBytes !== zipBytes.length
  ) {
    packageFailure("windows_setup_self_verify_mismatch");
  }
  return { zipSha256Hex, payloadBytes: zipBytes.length };
}

export async function buildWindowsReleaseArtifacts(argv = process.argv.slice(2)) {
  if (process.platform !== "win32" || process.arch !== "x64") {
    packageFailure("windows_x64_host_required");
  }
  const { outputDir } = parseArgs(argv);
  const workspaceRoot = packageClientRuntime.workspaceRoot;
  const identity = clientProductIdentity({ mode: "release" });
  const tarExe = systemTarExecutable();

  await packageClient(["--platform", "windows", "--mode", "release", "--target", "windows-x64"]);
  runChecked(
    process.execPath,
    [path.join(workspaceRoot, "apps", "desktop", "scripts", "verify-windows-client-bundle.mjs")],
    { code: "windows_bundle_verification_failed" },
  );

  const bundleSource = path.join(
    workspaceRoot,
    "build",
    "apps",
    "desktop",
    "bundles",
    "windows",
    "release",
    "bundle",
  );
  mkdirSync(outputDir, { recursive: true });
  const stageRoot = path.join(outputDir, `.stage-${process.pid}`);
  rmSync(stageRoot, { recursive: true, force: true });

  const portableRoot = path.join(stageRoot, "portable");
  const portableLicoDir = path.join(portableRoot, "Lico");
  const updateRoot = path.join(stageRoot, "update");

  try {
    mkdirSync(portableRoot, { recursive: true });
    cpSync(bundleSource, portableLicoDir, { recursive: true });
    stageOptionalMeshrixSidecar(path.join(portableLicoDir, "helpers"));

    for (const legalFile of ["LICENSE", "NOTICE"]) {
      const src = path.join(workspaceRoot, legalFile);
      if (existsSync(src)) {
        copyFileSync(src, path.join(portableLicoDir, legalFile));
      }
    }
    writeFileSync(
      path.join(portableLicoDir, "Lico-Portable.cmd"),
      "@echo off\r\nstart \"\" \"%~dp0lico.exe\" --data-home \"%~dp0portable-data\" %*\r\n",
      "utf8",
    );
    mkdirSync(path.join(portableLicoDir, "portable-data"), { recursive: true });
    writeFileSync(
      path.join(portableLicoDir, "portable-data", "README.txt"),
      "Lico portable runtime data directory (used when launched via Lico-Portable.cmd or --data-home).\r\n",
      "utf8",
    );

    cpSync(portableLicoDir, updateRoot, { recursive: true });
    rmSync(path.join(updateRoot, "portable-data"), { recursive: true, force: true });
    rmSync(path.join(updateRoot, "Lico-Portable.cmd"), { force: true });

    const portableZipPath = path.join(outputDir, "Lico-windows-x64-portable.zip");
    const updateZipPath = path.join(outputDir, "Lico-windows-x64-update.zip");
    const setupExePath = path.join(outputDir, "Lico-windows-x64-setup.exe");

    createZipArchive(tarExe, portableRoot, ["Lico"], portableZipPath);
    createZipArchive(tarExe, updateRoot, ["."], updateZipPath);

    const stubExe = buildInstallerStub();
    assembleSetupExecutable({
      stubExe,
      portableZipPath,
      setupExePath,
      productVersion: identity.productVersion,
    });

    return {
      ok: true,
      productVersion: identity.productVersion,
      setupExePath,
      portableZipPath,
      updateZipPath,
    };
  } finally {
    rmSync(stageRoot, { recursive: true, force: true });
  }
}

if (process.argv[1] && import.meta.url === pathToFileURL(path.resolve(process.argv[1])).href) {
  try {
    await buildWindowsReleaseArtifacts();
  } catch (error) {
    console.error(
      "[windows-release]",
      error?.code || error?.message || String(error),
      error?.details ? JSON.stringify(error.details) : "",
    );
    process.exit(1);
  }
}
