import test from "node:test";
import assert from "node:assert/strict";
import { sanitizeError } from "./lib/sanitize-error.mjs";
import {
  createClientGitHubReleaseCanonicalClosure as reduce,
  createClientGitHubReleaseClosure as project,
  loadClientReleaseTargetCatalog,
} from "./lib/client-release-targets.mjs";

test("redacts private keys before path fragments and handles Windows paths", () => {
  for (const label of ["PRIVATE KEY", "RSA PRIVATE KEY", "EC PRIVATE KEY"]) {
    const pem = "-----BEGIN " + label + "-----\nZ/home/abc\n-----END " + label + "-----";
    assert.equal(sanitizeError(new Error(pem)), "[pem-redacted]");
  }
  for (const path of ['"D:\\test folder\\sample.txt"', "D:/fake/sample.txt",
    "D:\\\\fake\\\\sample.txt", "\\\\fixture\\share\\sample.txt"]) {
    assert.doesNotMatch(sanitizeError(path), /sample|fake|fixture/);
  }
});

const targetId = "macos-direct-arm64";
const digest = "sha256:" + "a".repeat(64);
const other = "sha256:" + "b".repeat(64);
const ready = { targetId, platform: "macos", arch: "arm64", osFamily: "macos",
  githubReleaseReady: true, evidenceRefs: ["fixture"], artifactDigest: digest };
const request = { selectedTargetIds: [targetId], targetReadiness: [ready],
  artifacts: [{ targetId, sha256: digest }] };

test("optional blockers and equal aliases are allowed, conflicting evidence is not", () => {
  assert.equal(reduce(request).githubReleaseReady, true);
  for (const artifactDigest of [digest, other, false, null, [digest]]) {
    assert.equal(reduce({ ...request, artifacts: [{ targetId, sha256: digest, artifactDigest }] })
      .githubReleaseReady, artifactDigest === digest);
  }
});

test("rejects invalid evidence before projection and in the canonical reducer", () => {
  const catalog = loadClientReleaseTargetCatalog();
  const target = catalog.targets.find(row => row.id === targetId);
  const artifacts = [{ ...target, targetId, sha256: digest }];
  assert.equal(project({ ...request, catalog, artifacts }).githubReleaseReady, true);
  for (const bad of [{ blockers: false }, { blockers: [null] }, { blockers: "stop" },
    { evidenceRefs: [12] }, { evidenceRefs: ["ok", " "] }, { sha256: other }, { artifactDigest: other }]) {
    const targetReadiness = [{ ...ready, ...bad }];
    assert.equal(reduce({ ...request, targetReadiness }).githubReleaseReady, false);
    assert.throws(() => project({ ...request, targetReadiness, catalog, artifacts }));
  }
});
