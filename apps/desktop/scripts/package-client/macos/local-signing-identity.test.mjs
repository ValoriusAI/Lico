import assert from "node:assert/strict";
import { mkdirSync, mkdtempSync, rmSync, writeFileSync } from "node:fs";
import os from "node:os";
import path from "node:path";
import test from "node:test";
import { resolveLocalSigningIdentity, verifyAnchoredRequirement } from "./local-signing-identity.mjs";
import { signMacosRunnable } from "./signing.mjs";
import { macosCustodyHelperPaths } from "./metadata.mjs";

const fixture = (identities) => ({
  environment: {},
  discover: () => identities.map(([digit, label], index) =>
    `  ${index + 1}) ${digit.repeat(40)} "${label}"`).join("\n"),
});

test("local identity selection is stable across keychain ordering and honors overrides", () => {
  const options = fixture([
    ["D", "Lico Local Signing"], ["B", "Apple Development: fixture"],
    ["C", "Developer ID Application: fixture"], ["A", "Developer ID Application: fixture"],
  ]);
  assert.equal(resolveLocalSigningIdentity(options), "A".repeat(40));
  assert.equal(resolveLocalSigningIdentity(fixture([["F", "LicoUp Release"], ["B", "Apple Development: fixture"]])), "B".repeat(40));
  assert.equal(resolveLocalSigningIdentity(fixture([["D", "Lico Local Signing"]])), "D".repeat(40));
  const environment = { LICO_MACOS_SIGNING_IDENTITY: "configured" };
  assert.equal(resolveLocalSigningIdentity({ environment }), "configured");
  assert.equal(resolveLocalSigningIdentity({ environment, signIdentity: "override" }), "override");
});

test("keychains without an applicable app-signing certificate fall back to ad-hoc signing with a warning", () => {
  const warnings = [];
  const options = { environment: {}, warn: message => warnings.push(message) };
  assert.equal(resolveLocalSigningIdentity({ ...options, discover: () => "  0 valid identities found" }), "-");
  assert.match(warnings[0], /TCC/);
  assert.equal(
    resolveLocalSigningIdentity({
      ...options,
      discover: () => '  1) EEEEEEEEEEEEEEEEEEEEEEEEEEEEEEEEEEEEEEEE "3rd Party Mac Developer Installer: fixture"\n     1 valid identities found',
    }),
    "-",
  );
  assert.throws(() => resolveLocalSigningIdentity({ ...options, discover: () => "" }));
});

test("local signing verifies the outer requirement and signs frameworks without entitlements", t => {
  const appPath = mkdtempSync(path.join(os.tmpdir(), "signing-"));
  t.after(() => rmSync(appPath, { recursive: true, force: true }));
  const helper = macosCustodyHelperPaths(appPath);
  mkdirSync(path.dirname(helper.executablePath), { recursive: true });
  writeFileSync(helper.executablePath, "fixture");
  const framework = path.join(appPath, "Contents", "Frameworks", "Fixture.framework");
  mkdirSync(framework, { recursive: true });
  const calls = [];
  const options = { platform: "macos", mode: "debug", signIdentity: "fixture" };
  const dependencies = {
    runProcess: (_, args) => calls.push(args),
    inspect: () => ({ status: 0, stdout: 'designated => identifier "land.lico.desktop" and anchor apple generic' }),
  };
  signMacosRunnable({ appPath }, options, dependencies);
  assert.deepEqual(calls.slice(0, 3).map(args => args.at(-1)), [framework, helper.appPath, appPath]);
  assert.ok(calls.slice(0, 3).every(args => args.includes("--timestamp=none")));
  assert.ok(!calls[0].includes("--entitlements"));
  assert.ok(calls[1].at(-2).endsWith("DebugProfile.entitlements"));
  assert.deepEqual(calls[3], ["--verify", "--deep", "--strict", appPath]);
  assert.throws(() => signMacosRunnable({ appPath }, { ...options, productionEntitlements: true }, dependencies));
  for (const invalid of ['cdhash H"00"', 'identifier "fixture" and anchor apple', 'identifier "land.lico.desktop"']) {
    assert.throws(() => verifyAnchoredRequirement(appPath, () => ({ status: 0, stdout: "designated => " + invalid })));
  }
});
