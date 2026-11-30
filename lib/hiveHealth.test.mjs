import test from "node:test";
import assert from "node:assert/strict";
import fs from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";
import {
  EXPECTED_ADDON_DIRS,
  EXPECTED_HIVE_MODULES,
  evaluateHiveHealth,
} from "./hiveHealth.mjs";

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const ROOT = path.resolve(__dirname, "..");
const CORE_DIR = path.join(ROOT, "PluribusCore");

function readTocEntries(addonName) {
  const tocPath = path.join(ROOT, addonName, `${addonName}.toc`);
  assert.equal(fs.existsSync(tocPath), true, `Missing TOC file: ${tocPath}`);
  const raw = fs.readFileSync(tocPath, "utf8");
  const files = raw
    .split(/\r?\n/)
    .map((l) => l.trim().replace(/\\/g, "/"))
    .filter((l) => l && !l.startsWith("#"));
  return { raw, files };
}

test("exactly the 11 clean modular Pluribus* addon directories exist (zero legacy duplicates)", () => {
  const dirs = fs
    .readdirSync(ROOT, { withFileTypes: true })
    .filter((d) => d.isDirectory() && d.name.startsWith("Pluribus"))
    .map((d) => d.name)
    .sort();
  assert.deepEqual(dirs, [...EXPECTED_ADDON_DIRS].sort());
});

test("every modular sub-addon declares Interface 16001, depends on PluribusCore, and all TOC files exist on disk", () => {
  for (const addonName of EXPECTED_ADDON_DIRS) {
    const { raw, files } = readTocEntries(addonName);
    assert.match(raw, /^##\s*Interface:\s*16001/m, `${addonName}.toc must target Interface 16001`);
    if (addonName !== "PluribusCore" && addonName !== "PluribusWowheadDB") {
      assert.match(
        raw,
        /^##\s*Dependencies:\s*PluribusCore/m,
        `${addonName}.toc must declare Dependencies: PluribusCore`
      );
    }
    for (const rel of files) {
      const full = path.join(ROOT, addonName, rel);
      assert.equal(fs.existsSync(full), true, `Missing file in ${addonName}.toc: ${rel}`);
    }
  }
});

test("all EXPECTED_HIVE_MODULES exist on disk and are registered in their owning addon .toc", () => {
  const tocSetsByAddon = new Map();
  for (const addonName of EXPECTED_ADDON_DIRS) {
    const { files } = readTocEntries(addonName);
    tocSetsByAddon.set(addonName, new Set(files));
  }

  const presentModules = EXPECTED_HIVE_MODULES.filter((suiteRel) =>
    fs.existsSync(path.join(ROOT, suiteRel))
  );
  const registeredModules = EXPECTED_HIVE_MODULES.filter((suiteRel) => {
    const [addonName, ...rest] = suiteRel.split("/");
    const innerRel = rest.join("/");
    const tocSet = tocSetsByAddon.get(addonName);
    return Boolean(tocSet && tocSet.has(innerRel));
  });

  assert.equal(presentModules.length, EXPECTED_HIVE_MODULES.length);
  assert.equal(registeredModules.length, EXPECTED_HIVE_MODULES.length);

  const report = evaluateHiveHealth({
    presentModules,
    registeredModules,
    cacheValid: fs.existsSync(path.join(CORE_DIR, "Data", "WowheadCache.lua")),
    revision: 2,
    counts: { items: 10, quests: 1, npcs: 1 },
    updatedAt: Math.floor(Date.now() / 1000),
    wowheadReachability: "connected",
  });

  assert.equal(report.status, "healthy");
  assert.equal(report.healthScore, 100);
  assert.deepEqual(report.connectivity.missingOnDisk, []);
  assert.deepEqual(report.connectivity.unregisteredInToc, []);
});
