import { spawnSync } from "node:child_process";
import { packageFailure } from "../cli-policy.mjs";

const identityPriority = [
  /^Developer ID Application:/u,
  /^Apple Development:/u,
  /^(?:Lico Local Signing|LicoUp Release)(?:$|[: ])/u,
];

function validIdentities() {
  const result = spawnSync("/usr/bin/security", ["find-identity", "-v", "-p", "codesigning"], {
    encoding: "utf8",
  });
  if (result.status !== 0) packageFailure("macos_signing_keychain_unavailable");
  return result.stdout;
}

export function resolveLocalSigningIdentity({
  signIdentity, environment = process.env, discover = validIdentities, warn = console.warn,
} = {}) {
  const requested = signIdentity?.trim() || environment.LICO_MACOS_SIGNING_IDENTITY?.trim();
  if (requested && requested !== "-") return requested;
  if (!requested) {
    // -v filters invalid certificates. Use the hash, not a potentially
    // ambiguous common name, and break ties independently of keychain order.
    const output = discover();
    const candidates = Array.from(output.matchAll(/^\s*\d+\)\s+([\da-f]{40})\s+"(.+)"\s*$/gimu));
    for (const pattern of identityPriority) {
      const hashes = candidates.filter(([, , label]) => pattern.test(label))
        .map(([, hash]) => hash.toUpperCase()).sort();
      if (hashes.length) return hashes[0];
    }
    if (candidates.length || !/^\s*0 valid identities found\s*$/mu.test(output)) {
      packageFailure("macos_signing_identity_selection_required");
    }
  }
  warn("Ad-hoc signing will not preserve macOS TCC permissions across rebuilds.");
  return "-";
}

export function verifyAnchoredRequirement(appPath, inspect = spawnSync) {
  const result = inspect("/usr/bin/codesign", ["-dr", "-", appPath], { encoding: "utf8" });
  const requirement = `${result.stdout}\n${result.stderr}`.split(/\r?\n/u)
    .find((line) => line.startsWith("designated =>"));
  if (result.status !== 0 || !requirement?.includes('identifier "land.lico.desktop"') ||
      !/\banchor\b/u.test(requirement) || /\bcdhash\b/iu.test(requirement)) {
    packageFailure("macos_signing_requirement_invalid");
  }
}
