import test from "node:test";
import assert from "node:assert/strict";
import fs from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";
import { EXPECTED_HIVE_MODULES, evaluateHiveHealth } from "./hiveHealth.mjs";

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const ROOT = path.resolve(__dirname, "..");
const CORE_DIR = path.join(ROOT, "PluribusCore");

test("only PluribusCore and PluribusWowheadDB addon directories exist (zero legacy addons)", () => {
  const dirs = fs
    .readdirSync(ROOT, { withFileTypes: true })
    .filter((d) => d.isDirectory() && d.name.startsWith("Pluribus"))
    .map((d) => d.name)
    .sort();
  assert.deepEqual(dirs, ["PluribusCore", "PluribusWowheadDB"]);
});

test("all EXPECTED_HIVE_MODULES exist on disk and are registered in PluribusCore.toc", () => {
  const tocLines = fs
    .readFileSync(path.join(CORE_DIR, "PluribusCore.toc"), "utf8")
    .split(/\r?\n/)
    .map((l) => l.trim().replace(/\\/g, "/"))
    .filter((l) => l && !l.startsWith("#"));
  const tocSet = new Set(tocLines);

  // Every file declared in PluribusCore.toc must exist on disk
  for (const rel of tocLines) {
    assert.equal(fs.existsSync(path.join(CORE_DIR, rel)), true, `Missing TOC file: ${rel}`);
  }

  const presentModules = EXPECTED_HIVE_MODULES.filter((rel) =>
    fs.existsSync(path.join(CORE_DIR, rel))
  );
  const registeredModules = EXPECTED_HIVE_MODULES.filter((rel) => tocSet.has(rel));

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
