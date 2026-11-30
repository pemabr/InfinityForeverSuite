#!/usr/bin/env python3
"""
Pluribus Warcraft Forever (1.60.1) Database Fetcher & Addon Builder (v2.1.0)
============================================================================
Builds a standalone, zero-dependency Warcraft Forever (1.60.1 / TOC 16001)
database addon (`PluribusWowheadDB`) inside `tools/PluribusWowheadDB/`.

STRICT WARCRAFT FOREVER PROTECTION (Default):
  - NEVER silently downloads WoW Classic Era (1.15.x), Season of Discovery (SoD),
    TBC (2.5.x), or WotLK datasets by accident!
  - First checks for authentic Warcraft Forever `1.60.*` DB2 data (via local
    `--forever-db2-dir` CSV exports or a `1.60.*` build on `wago.tools`).
  - Strips out Season of Discovery runes/incursions/Chronoboon, Hardcore-only
    entries, TBC/Outland/WotLK/Retail items/quests/spells/zones, and GM/DNT stubs.
  - Legacy Classic 1-60 baseline mirrors (`pfQuest` / `wow-classic-items`) and
    Wowhead Classic tooltips are DISABLED by default and only used if you
    explicitly opt in via `--allow-classic-base` (still strictly filtered!).

Usage:
  python tools/fetch_wowhead_db.py
      Strict Warcraft Forever (1.60.1) build: checks Wago 1.60.* / Forever seed
      without touching Classic Era or Season of Discovery data.

  python tools/fetch_wowhead_db.py --forever-db2-dir ./forever_db2_csv
      Compiles 100% pure Warcraft Forever 1.60.1 data from exported DB2 CSVs
      (ItemSparse.csv, SpellName.csv, QuestV2.csv, Creature.csv, GameObjects.csv).

  python tools/fetch_wowhead_db.py --allow-classic-base --locale deDE
      Opt-in: merges shared 1-60 baseline tables with strict SoD/TBC/Classic-Era
      exclusion filtering (removes SoD runes, Chronoboon, TBC/Outland, etc.).

  python tools/fetch_wowhead_db.py --seed-only
      Instant offline build (<1s) using only the curated Warcraft Forever seed.

  python tools/fetch_wowhead_db.py --self-test
      Verifies that Classic-Era / SoD / TBC / WotLK entries are strictly blocked.
"""

from __future__ import annotations

import argparse
import csv
import datetime
import html
import io
import json
import os
import re
import shutil
import socket
import sys
import time
import urllib.error
import urllib.request
from pathlib import Path
from typing import Any, Callable, Dict, Iterable, List, Optional, Sequence, Tuple

SCRIPT_VERSION = "2.1.0"
FOREVER_INTERFACE_TOC = "16001"
FOREVER_VERSION_PREFIX = "1.60."
SCRIPT_DIR = Path(__file__).resolve().parent
REPO_ROOT = SCRIPT_DIR.parent
DEFAULT_OUT_DIR = SCRIPT_DIR / "PluribusWowheadDB"
DEFAULT_CACHE_DIR = SCRIPT_DIR / ".wowhead_cache"

USER_AGENT = (
    "Mozilla/5.0 (Windows NT 10.0; Win64; x64) "
    "AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36"
)

# Optional live tooltip endpoint (ONLY used when --wowhead-enrich + --allow-classic-base are set)
WOWHEAD_TOOLTIP_URL = "https://nether.wowhead.com/classic/tooltip/{kind}/{entity_id}?dataEnv=4&locale={locale_id}"
WOWHEAD_PAGE_URL = "https://www.wowhead.com/classic/{kind}={entity_id}"
WOWHEAD_LOCALE_IDS = {"enUS": 0, "deDE": 3}

# Legacy 1-60 baseline mirrors (ONLY downloaded when user explicitly passes --allow-classic-base)
PFQUEST_BASE = "https://raw.githubusercontent.com/shagu/pfQuest/master/db"
BULK_URLS = {
    "zones_enUS": f"{PFQUEST_BASE}/enUS/zones.lua",
    "zones_deDE": f"{PFQUEST_BASE}/deDE/zones.lua",
    "items_enUS": f"{PFQUEST_BASE}/enUS/items.lua",
    "items_deDE": f"{PFQUEST_BASE}/deDE/items.lua",
    "quests_enUS": f"{PFQUEST_BASE}/enUS/quests.lua",
    "quests_deDE": f"{PFQUEST_BASE}/deDE/quests.lua",
    "quests_data": f"{PFQUEST_BASE}/quests.lua",
    "units_enUS": f"{PFQUEST_BASE}/enUS/units.lua",
    "units_deDE": f"{PFQUEST_BASE}/deDE/units.lua",
    "units_data": f"{PFQUEST_BASE}/units.lua",
    "objects_enUS": f"{PFQUEST_BASE}/enUS/objects.lua",
    "objects_deDE": f"{PFQUEST_BASE}/deDE/objects.lua",
    "objects_data": f"{PFQUEST_BASE}/objects.lua",
    "classic_items_json": "https://raw.githubusercontent.com/nexus-devs/wow-classic-items/master/data/json/data.json",
    "classic_talents_json": "https://raw.githubusercontent.com/nexus-devs/wow-classic-items/master/data/json/talents.json",
    "wago_builds": "https://wago.tools/api/builds",
}

# Strict non-Forever exclusion patterns (Season of Discovery, Hardcore/Era-only, TBC, WotLK, Retail, GM stubs)
NON_FOREVER_NAME_KEYWORDS: Tuple[str, ...] = (
    # Season of Discovery (SoD) & Classic-Era-only mechanics
    "engrave ",
    "rune of ",
    "waylaid supplies",
    "nightmare incursion",
    "emerald warden",
    "blood moon",
    "stranglethorn blood",
    "tarnished undermine real",
    "scarlet enclave",
    "demon fall canyon",
    "chronoboon",
    "supercharged chronoboon",
    "boon of blackfathom",
    "spark of inspiration",
    "fervor of the temple explorer",
    "might of stormwind",
    "soul of iron",
    "mak'gora",
    "self-found",
    "season of discovery",
    "season of mastery",
    "supply officer",
    "wild offering",
    "reals vendor",
    "world buff displacer",
    # TBC / Outland / WotLK / Retail leaks
    "outland",
    "hellfire peninsula",
    "zangarmarsh",
    "terokkar forest",
    "nagrand",
    "blade's edge",
    "netherstorm",
    "shadowmoon valley",
    "shattrath",
    "eversong woods",
    "ghostlands",
    "silvermoon city",
    "azuremyst",
    "bloodmyst",
    "exodar",
    "isle of quel'danas",
    "karazhan",
    "gruul's lair",
    "magtheridon",
    "serpentshrine",
    "tempest keep",
    "black temple",
    "sunwell plateau",
    "zul'aman",
    "northrend",
    "borean tundra",
    "howling fjord",
    "dragonblight",
    "grizzly hills",
    "zul'drak",
    "sholazar basin",
    "storm peaks",
    "icecrown",
    "ulduar",
    "death knight",
    "draenei",
    "blood elf",
    "jewelcrafting",
    "inscription",
    "fel iron",
    "adamantite",
    "khorium",
    "cobalt ore",
    "saronite",
    "titanium vein",
    "felweed",
    "dreaming glory",
    "terocone",
    "mana thistle",
    "netherbloom",
    "ragveil",
    "ancient lichen",
    "nightmare vine",
    "netherweave",
    "frostweave",
    # GM / Placeholder / Test stubs
    "(only gm",
    "[dnt]",
    "[ph]",
    "<unused>",
    "deprecated",
    "new test again",
    "doodad_",
    "(old)",
    "(test)",
    "(dnd)",
)

NON_FOREVER_ZONES: Tuple[str, ...] = (
    "outland",
    "hellfire",
    "zangarmarsh",
    "terokkar",
    "nagrand",
    "blade's edge",
    "netherstorm",
    "shadowmoon valley",
    "shattrath",
    "eversong",
    "ghostlands",
    "silvermoon",
    "azuremyst",
    "bloodmyst",
    "exodar",
    "quel'danas",
    "karazhan",
    "gruul",
    "magtheridon",
    "serpentshrine",
    "tempest keep",
    "black temple",
    "sunwell",
    "zul'aman",
    "northrend",
    "borean",
    "howling fjord",
    "dragonblight",
    "grizzly hills",
    "zul'drak",
    "sholazar",
    "storm peaks",
    "icecrown",
    "ulduar",
    "scherbenwelt",
    "höllenfeuer",
    "zangarmarschen",
    "wälder von terokkar",
    "schergrat",
    "nethersturm",
    "schattenmondtal",
    "immensangwald",
    "geisterlande",
    "silbermond",
    "azurmythos",
    "blutmythos",
    "nordend",
    "eiskrone",
)


def is_excluded_non_forever_entry(
    kind: str,
    entity_id: int,
    name: str,
    *,
    zone: str = "",
    zones: Optional[Sequence[str]] = None,
    level: Optional[int] = None,
    from_classic_fallback: bool = False,
) -> bool:
    """Return True if an entry belongs to Classic Era/SoD, TBC, WotLK, Retail, or GM/test stubs."""
    low = (name or "").strip().lower()
    if not low:
        return True
    if low.startswith("zzold") or low.startswith("ph ") or low.startswith("test "):
        return True
    for kw in NON_FOREVER_NAME_KEYWORDS:
        if kw in low:
            return True

    # Zone checks (block Outland / Northrend / TBC / WotLK zones)
    zone_checks: List[str] = []
    if zone:
        zone_checks.append(zone.lower())
    if zones:
        zone_checks.extend(str(z).lower() for z in zones if z)
    for zlow in zone_checks:
        for bad_z in NON_FOREVER_ZONES:
            if bad_z in zlow:
                return True

    # Level checks (Warcraft Forever max character level is 60; raid bosses are 63)
    if level is not None and level > 63:
        return True

    # Strict ID ceiling when reading legacy Classic-Era / SoD / TBC fallback sources
    if from_classic_fallback:
        if kind == "item" and entity_id > 24500:
            return True
        if kind == "quest" and entity_id >= 9700:
            return True
        if kind == "spell" and entity_id >= 35000:
            return True
        if kind == "npc" and entity_id >= 19000:
            return True
        if kind == "object" and entity_id >= 183000:
            return True

    return False

QUALITY_NAME_TO_INT = {
    "poor": 0,
    "common": 1,
    "uncommon": 2,
    "rare": 3,
    "epic": 4,
    "legendary": 5,
    "artifact": 6,
}

# Known Classic Era gathering node keywords -> (profession, required skill)
GATHERING_HINTS: List[Tuple[str, str, int]] = [
    ("black lotus", "Herbalism", 300),
    ("icecap", "Herbalism", 290),
    ("plaguebloom", "Herbalism", 285),
    ("mountain silversage", "Herbalism", 280),
    ("dreamfoil", "Herbalism", 270),
    ("golden sansam", "Herbalism", 260),
    ("gromsblood", "Herbalism", 250),
    ("ghost mushroom", "Herbalism", 245),
    ("blindweed", "Herbalism", 235),
    ("sungrass", "Herbalism", 230),
    ("arthas' tears", "Herbalism", 220),
    ("purple lotus", "Herbalism", 210),
    ("firebloom", "Herbalism", 205),
    ("khadgar's whisker", "Herbalism", 185),
    ("goldthorn", "Herbalism", 170),
    ("fadeleaf", "Herbalism", 160),
    ("wintersbite", "Herbalism", 195),
    ("liferoot", "Herbalism", 150),
    ("kingsblood", "Herbalism", 125),
    ("wild steelbloom", "Herbalism", 115),
    ("grave moss", "Herbalism", 120),
    ("bruiseweed", "Herbalism", 100),
    ("stranglekelp", "Herbalism", 85),
    ("briarthorn", "Herbalism", 70),
    ("mageroyal", "Herbalism", 50),
    ("earthroot", "Herbalism", 15),
    ("silverleaf", "Herbalism", 1),
    ("peacebloom", "Herbalism", 1),
    ("rich thorium", "Mining", 275),
    ("small thorium", "Mining", 245),
    ("thorium vein", "Mining", 245),
    ("ooze covered rich thorium", "Mining", 275),
    ("ooze covered thorium", "Mining", 245),
    ("dark iron deposit", "Mining", 230),
    ("truesilver deposit", "Mining", 230),
    ("mithril deposit", "Mining", 175),
    ("gold vein", "Mining", 155),
    ("iron deposit", "Mining", 125),
    ("silver vein", "Mining", 75),
    ("tin vein", "Mining", 65),
    ("copper vein", "Mining", 1),
    ("incendicite mineral vein", "Mining", 65),
    ("floating wreckage", "Fishing", 205),
    ("school of", "Fishing", 100),
    ("patch of elemental water", "Fishing", 205),
    ("oil spill", "Fishing", 150),
    ("solid chest", "Treasure", 0),
    ("battered chest", "Treasure", 0),
    ("large iron bound chest", "Treasure", 0),
    ("large mithril bound chest", "Treasure", 0),
    ("large solid chest", "Treasure", 0),
    ("footlocker", "Treasure", 0),
]

# ---------------------------------------------------------------------------
# Curated Classic Era Seed Dataset
# Ensures iconic raid items, attunements, bosses, nodes, and world buffs
# always have hand-verified Classic metadata (and powers --seed-only mode).
# ---------------------------------------------------------------------------

SEED_ITEMS: Dict[int, Dict[str, Any]] = {
    19019: {"name": "Thunderfury, Blessed Blade of the Windseeker", "q": 5, "ilvl": 80, "slot": "One-Hand", "class": "Sword", "src": "Molten Core / Quest"},
    17182: {"name": "Sulfuras, Hand of Ragnaros", "q": 5, "ilvl": 80, "slot": "Two-Hand", "class": "Mace", "src": "Molten Core / Blacksmithing"},
    22589: {"name": "Atiesh, Greatstaff of the Guardian", "q": 5, "ilvl": 90, "slot": "Two-Hand", "class": "Staff", "src": "Naxxramas / Quest"},
    19364: {"name": "Ashkandi, Greatsword of the Brotherhood", "q": 4, "ilvl": 81, "slot": "Two-Hand", "class": "Sword", "src": "Blackwing Lair - Nefarian"},
    19379: {"name": "Neltharion's Tear", "q": 4, "ilvl": 83, "slot": "Trinket", "class": "Trinket", "src": "Blackwing Lair - Nefarian"},
    19370: {"name": "Chromatically Tempered Sword", "q": 4, "ilvl": 77, "slot": "One-Hand", "class": "Sword", "src": "Blackwing Lair - Chromaggus"},
    19349: {"name": "Elementium Reinforced Bulwark", "q": 4, "ilvl": 77, "slot": "Off-Hand", "class": "Shield", "src": "Blackwing Lair - Chromaggus"},
    19344: {"name": "Natural Alignment Crystal", "q": 4, "ilvl": 77, "slot": "Trinket", "class": "Trinket", "src": "Blackwing Lair - Chromaggus"},
    18821: {"name": "Quick Strike Ring", "q": 4, "ilvl": 67, "slot": "Finger", "class": "Ring", "src": "Molten Core"},
    18820: {"name": "Talisman of Ephemeral Power", "q": 4, "ilvl": 66, "slot": "Trinket", "class": "Trinket", "src": "Molten Core"},
    18803: {"name": "Finkle's Lava Dredger", "q": 4, "ilvl": 70, "slot": "Two-Hand", "class": "Mace", "src": "Molten Core - Majordomo"},
    17076: {"name": "Bonereaver's Edge", "q": 4, "ilvl": 77, "slot": "Two-Hand", "class": "Sword", "src": "Molten Core - Ragnaros"},
    18423: {"name": "Head of Onyxia", "q": 4, "ilvl": 60, "slot": "Quest", "class": "Quest", "src": "Onyxia's Lair"},
    18404: {"name": "Onyxia Tooth Pendant", "q": 4, "ilvl": 74, "slot": "Neck", "class": "Neck", "src": "Quest: Victory for the Alliance / For All To See"},
    11815: {"name": "Hand of Justice", "q": 3, "ilvl": 58, "slot": "Trinket", "class": "Trinket", "src": "Blackrock Depths - Emperor Dagran Thaurissan"},
    11726: {"name": "Savage Gladiator Chain", "q": 4, "ilvl": 57, "slot": "Chest", "class": "Mail", "src": "Blackrock Depths - Gorosh the Dervish"},
    13965: {"name": "Blackhand's Breadth", "q": 3, "ilvl": 63, "slot": "Trinket", "class": "Trinket", "src": "Quest: General Drakkisath's Demise"},
    12940: {"name": "Dal'Rend's Sacred Charge", "q": 3, "ilvl": 63, "slot": "Main Hand", "class": "Sword", "src": "UBRS - Warchief Rend Blackhand"},
    12939: {"name": "Dal'Rend's Tribal Guardian", "q": 3, "ilvl": 63, "slot": "Off Hand", "class": "Sword", "src": "UBRS - Warchief Rend Blackhand"},
    13353: {"name": "Baron Rivendare's Runeblade", "q": 4, "ilvl": 63, "slot": "Two-Hand", "class": "Sword", "src": "Stratholme - Baron Rivendare"},
    12640: {"name": "Lionheart Helm", "q": 4, "ilvl": 61, "slot": "Head", "class": "Plate", "src": "Blacksmithing (300)"},
    14551: {"name": "Edgemaster's Handguards", "q": 4, "ilvl": 49, "slot": "Hands", "class": "Mail", "src": "World Drop (BoE)"},
    21221: {"name": "Eye of C'Thun", "q": 4, "ilvl": 88, "slot": "Quest", "class": "Quest", "src": "Temple of Ahn'Qiraj - C'Thun"},
    21670: {"name": "Badge of the Swarmguard", "q": 4, "ilvl": 76, "slot": "Trinket", "class": "Trinket", "src": "Temple of Ahn'Qiraj - Battleguard Sartura"},
    22691: {"name": "Corrupted Ashbringer", "q": 4, "ilvl": 86, "slot": "Two-Hand", "class": "Sword", "src": "Naxxramas - Four Horsemen"},
    23054: {"name": "Gressil, Dawn of Ruin", "q": 4, "ilvl": 89, "slot": "One-Hand", "class": "Sword", "src": "Naxxramas - Kel'Thuzad"},
    16309: {"name": "Drakefire Amulet", "q": 3, "ilvl": 60, "slot": "Neck", "class": "Key", "src": "Onyxia Attunement Quest"},
    12344: {"name": "Seal of Ascension", "q": 3, "ilvl": 60, "slot": "Finger", "class": "Key", "src": "UBRS Attunement Quest"},
    11000: {"name": "Shadowforge Key", "q": 2, "ilvl": 52, "slot": "Key", "class": "Key", "src": "Blackrock Depths - Franclorn Forgewright"},
    13704: {"name": "Skeleton Key", "q": 2, "ilvl": 58, "slot": "Key", "class": "Key", "src": "Scholomance Attunement"},
    12382: {"name": "Key to the City", "q": 2, "ilvl": 58, "slot": "Key", "class": "Key", "src": "Stratholme - Magistrate Barthilas"},
    9240:  {"name": "Mallet of Zul'Farrak", "q": 2, "ilvl": 45, "slot": "Main Hand", "class": "Key", "src": "The Hinterlands - Altar of Zul"},
    17191: {"name": "Scepter of Celebras", "q": 2, "ilvl": 49, "slot": "Key", "class": "Key", "src": "Maraudon Quest"},
    13510: {"name": "Flask of the Titans", "q": 1, "ilvl": 60, "slot": "Consumable", "class": "Flask", "src": "Alchemy (300)"},
    13512: {"name": "Flask of Supreme Power", "q": 1, "ilvl": 60, "slot": "Consumable", "class": "Flask", "src": "Alchemy (300)"},
    13511: {"name": "Flask of Distilled Wisdom", "q": 1, "ilvl": 60, "slot": "Consumable", "class": "Flask", "src": "Alchemy (300)"},
    13442: {"name": "Mighty Rage Potion", "q": 1, "ilvl": 51, "slot": "Consumable", "class": "Potion", "src": "Alchemy (255)"},
    13444: {"name": "Major Mana Potion", "q": 1, "ilvl": 55, "slot": "Consumable", "class": "Potion", "src": "Alchemy (295)"},
    13446: {"name": "Major Healing Potion", "q": 1, "ilvl": 55, "slot": "Consumable", "class": "Potion", "src": "Alchemy (275)"},
    13457: {"name": "Greater Fire Protection Potion", "q": 1, "ilvl": 58, "slot": "Consumable", "class": "Potion", "src": "Alchemy (290)"},
    13458: {"name": "Greater Nature Protection Potion", "q": 1, "ilvl": 58, "slot": "Consumable", "class": "Potion", "src": "Alchemy (290)"},
    13459: {"name": "Greater Shadow Protection Potion", "q": 1, "ilvl": 58, "slot": "Consumable", "class": "Potion", "src": "Alchemy (290)"},
    13462: {"name": "Purification Potion", "q": 1, "ilvl": 57, "slot": "Consumable", "class": "Potion", "src": "Alchemy (285)"},
    9187:  {"name": "Elixir of Greater Agility", "q": 1, "ilvl": 48, "slot": "Consumable", "class": "Elixir", "src": "Alchemy (240)"},
    13452: {"name": "Elixir of the Mongoose", "q": 1, "ilvl": 56, "slot": "Consumable", "class": "Elixir", "src": "Alchemy (280)"},
    13468: {"name": "Black Lotus", "q": 2, "ilvl": 60, "slot": "Reagent", "class": "Herb", "src": "Herbalism (300) - EPL/Winterspring/Silithus/BS"},
    13465: {"name": "Mountain Silversage", "q": 1, "ilvl": 56, "slot": "Reagent", "class": "Herb", "src": "Herbalism (280)"},
    13466: {"name": "Plaguebloom", "q": 1, "ilvl": 57, "slot": "Reagent", "class": "Herb", "src": "Herbalism (285)"},
    13467: {"name": "Icecap", "q": 1, "ilvl": 58, "slot": "Reagent", "class": "Herb", "src": "Herbalism (290)"},
    13463: {"name": "Dreamfoil", "q": 1, "ilvl": 54, "slot": "Reagent", "class": "Herb", "src": "Herbalism (270)"},
    12363: {"name": "Arcane Crystal", "q": 2, "ilvl": 55, "slot": "Reagent", "class": "Ore", "src": "Rich Thorium Vein (Mining 275)"},
    10620: {"name": "Thorium Ore", "q": 1, "ilvl": 50, "slot": "Reagent", "class": "Ore", "src": "Thorium Vein (Mining 245)"},
    3858:  {"name": "Mithril Ore", "q": 1, "ilvl": 35, "slot": "Reagent", "class": "Ore", "src": "Mithril Deposit (Mining 175)"},
    12360: {"name": "Arcanite Bar", "q": 2, "ilvl": 58, "slot": "Reagent", "class": "Metal", "src": "Alchemy Transmute (275)"},
    20725: {"name": "Nexus Crystal", "q": 4, "ilvl": 60, "slot": "Reagent", "class": "Enchanting", "src": "Disenchanting Epics"},
    14344: {"name": "Large Brilliant Shard", "q": 3, "ilvl": 55, "slot": "Reagent", "class": "Enchanting", "src": "Disenchanting 51-60 Rares"},
    12808: {"name": "Essence of Undeath", "q": 2, "ilvl": 55, "slot": "Reagent", "class": "Elemental", "src": "Stratholme / Scholomance / EPL"},
    7078:  {"name": "Essence of Fire", "q": 2, "ilvl": 55, "slot": "Reagent", "class": "Elemental", "src": "Molten Core / Burning Steppes"},
    7080:  {"name": "Essence of Water", "q": 2, "ilvl": 55, "slot": "Reagent", "class": "Elemental", "src": "Felwood / EPL / Azshara"},
    12803: {"name": "Living Essence", "q": 2, "ilvl": 55, "slot": "Reagent", "class": "Elemental", "src": "Un'Goro / Felwood / Dire Maul"},
    14047: {"name": "Runecloth", "q": 1, "ilvl": 50, "slot": "Reagent", "class": "Cloth", "src": "Level 50-60 Humanoids"},
}

SEED_QUESTS: Dict[int, Dict[str, Any]] = {
    7848: {"name": "Attunement to the Core", "lvl": 60, "min": 55, "zone": "Blackrock Mountain", "side": "Both", "giver": "Lothos Riftwaker", "x": 38, "y": 54},
    7761: {"name": "Blackhand's Command", "lvl": 60, "min": 55, "zone": "Blackrock Mountain", "side": "Both", "giver": "Quartermaster Zigris / Scarshield Quartermaster", "x": 45, "y": 63},
    6502: {"name": "Drakefire Amulet", "lvl": 60, "min": 50, "zone": "Dustwallow Marsh", "side": "Alliance", "giver": "Haleh", "x": 54, "y": 51},
    6602: {"name": "Blood of the Black Dragon Champion", "lvl": 60, "min": 55, "zone": "Desolace", "side": "Horde", "giver": "Rexxar", "x": 52, "y": 46},
    9121: {"name": "The Dread Citadel - Naxxramas", "lvl": 60, "min": 60, "zone": "Eastern Plaguelands", "side": "Both", "giver": "Archmage Angela Dosantos", "x": 81, "y": 58},
    9122: {"name": "The Dread Citadel - Naxxramas (Revered)", "lvl": 60, "min": 60, "zone": "Eastern Plaguelands", "side": "Both", "giver": "Archmage Angela Dosantos", "x": 81, "y": 58},
    9123: {"name": "The Dread Citadel - Naxxramas (Exalted)", "lvl": 60, "min": 60, "zone": "Eastern Plaguelands", "side": "Both", "giver": "Archmage Angela Dosantos", "x": 81, "y": 58},
    4182: {"name": "Dragonkin Menace", "lvl": 54, "min": 48, "zone": "Burning Steppes", "side": "Alliance", "giver": "Helendis Riverhorn", "x": 85, "y": 69},
    4322: {"name": "Jail Break!", "lvl": 58, "min": 50, "zone": "Blackrock Depths", "side": "Alliance", "giver": "Marshal Windsor", "x": 42, "y": 50},
    6402: {"name": "Stormwind Rendezvous", "lvl": 60, "min": 50, "zone": "Stormwind City", "side": "Alliance", "giver": "Squire Rowe", "x": 65, "y": 76},
    4903: {"name": "Warlord's Command", "lvl": 60, "min": 55, "zone": "Badlands", "side": "Horde", "giver": "Warlord Goretooth", "x": 5, "y": 47},
    5102: {"name": "General Drakkisath's Demise", "lvl": 60, "min": 55, "zone": "Burning Steppes", "side": "Alliance", "giver": "Marshal Maxwell", "x": 84, "y": 69},
    3801: {"name": "Dark Iron Legacy", "lvl": 52, "min": 48, "zone": "Blackrock Mountain", "side": "Both", "giver": "Franclorn Forgewright", "x": 51, "y": 40},
    5538: {"name": "Araj's Scarab", "lvl": 60, "min": 55, "zone": "Western Plaguelands", "side": "Both", "giver": "Alchemist Arbington", "x": 42, "y": 84},
    7046: {"name": "The Scepter of Celebras", "lvl": 49, "min": 41, "zone": "Maraudon", "side": "Both", "giver": "Celebras the Redeemed", "x": 50, "y": 50},
    1053: {"name": "In the Name of the Light", "lvl": 40, "min": 34, "zone": "Southshore", "side": "Alliance", "giver": "Raleigh the Devout", "x": 51, "y": 58},
    1048: {"name": "Into The Scarlet Monastery", "lvl": 42, "min": 33, "zone": "Undercity", "side": "Horde", "giver": "Varimathras", "x": 56, "y": 92},
    2768: {"name": "Divino-matic Rod", "lvl": 47, "min": 40, "zone": "Tanaris", "side": "Both", "giver": "Chief Engineer Bilgewhizzle", "x": 52, "y": 28},
    2846: {"name": "Tiara of the Deep", "lvl": 46, "min": 40, "zone": "Dustwallow Marsh", "side": "Both", "giver": "Tabetha", "x": 46, "y": 57},
    5214: {"name": "The Great Fras Siabi", "lvl": 60, "min": 55, "zone": "Eastern Plaguelands", "side": "Both", "giver": "Smokey LaRue", "x": 81, "y": 58},
    7488: {"name": "Lethtendris's Web", "lvl": 57, "min": 54, "zone": "Feralas", "side": "Horde", "giver": "Latronicus Moonspear", "x": 75, "y": 44},
    7489: {"name": "Lethtendris's Web", "lvl": 57, "min": 54, "zone": "Feralas", "side": "Alliance", "giver": "Latronicus Moonspear", "x": 30, "y": 43},
    8286: {"name": "What Tomorrow Brings", "lvl": 60, "min": 60, "zone": "Tanaris", "side": "Both", "giver": "Anachronos", "x": 65, "y": 50},
    7785: {"name": "Examine the Vessel", "lvl": 60, "min": 60, "zone": "Silithus", "side": "Both", "giver": "Highlord Demitrian", "x": 21, "y": 9},
    7496: {"name": "Celebrating Good Times", "lvl": 60, "min": 60, "zone": "Stormwind City", "side": "Alliance", "giver": "Major Mattingly", "x": 65, "y": 76},
    7491: {"name": "For All To See", "lvl": 60, "min": 60, "zone": "Orgrimmar", "side": "Horde", "giver": "Overlord Runthak", "x": 51, "y": 83},
}

SEED_NPCS: Dict[int, Dict[str, Any]] = {
    11502: {"name": "Ragnaros", "lvl": 63, "type": "Elemental", "zone": "Molten Core", "boss": True},
    10184: {"name": "Onyxia", "lvl": 63, "type": "Dragonkin", "zone": "Onyxia's Lair", "boss": True},
    11583: {"name": "Nefarian", "lvl": 63, "type": "Dragonkin", "zone": "Blackwing Lair", "boss": True},
    14020: {"name": "Chromaggus", "lvl": 63, "type": "Dragonkin", "zone": "Blackwing Lair", "boss": True},
    13020: {"name": "Vaelastrasz the Corrupt", "lvl": 63, "type": "Dragonkin", "zone": "Blackwing Lair", "boss": True},
    14834: {"name": "Hakkar the Soulflayer", "lvl": 63, "type": "Dragonkin", "zone": "Zul'Gurub", "boss": True},
    15727: {"name": "C'Thun", "lvl": 63, "type": "Aberration", "zone": "Temple of Ahn'Qiraj", "boss": True},
    15990: {"name": "Kel'Thuzad", "lvl": 63, "type": "Undead", "zone": "Naxxramas", "boss": True},
    15989: {"name": "Sapphiron", "lvl": 63, "type": "Undead", "zone": "Naxxramas", "boss": True},
    16028: {"name": "Patchwerk", "lvl": 63, "type": "Undead", "zone": "Naxxramas", "boss": True},
    9019:  {"name": "Emperor Dagran Thaurissan", "lvl": 59, "type": "Humanoid", "zone": "Blackrock Depths", "boss": True},
    10363: {"name": "General Drakkisath", "lvl": 62, "type": "Dragonkin", "zone": "Upper Blackrock Spire", "boss": True},
    10440: {"name": "Baron Rivendare", "lvl": 62, "type": "Undead", "zone": "Stratholme", "boss": True},
    1853:  {"name": "Darkmaster Gandling", "lvl": 61, "type": "Humanoid", "zone": "Scholomance", "boss": True},
    639:   {"name": "Edwin VanCleef", "lvl": 21, "type": "Humanoid", "zone": "The Deadmines", "boss": True},
    3977:  {"name": "High Inquisitor Whitemane", "lvl": 42, "type": "Humanoid", "zone": "Scarlet Monastery", "boss": True},
    7267:  {"name": "Chief Ukorz Sandscalp", "lvl": 48, "type": "Humanoid", "zone": "Zul'Farrak", "boss": True},
    14387: {"name": "Lothos Riftwaker", "lvl": 60, "type": "Humanoid", "zone": "Blackrock Mountain", "boss": False},
    16116: {"name": "Archmage Angela Dosantos", "lvl": 60, "type": "Humanoid", "zone": "Eastern Plaguelands", "boss": False},
    10920: {"name": "Marshal Windsor", "lvl": 55, "type": "Humanoid", "zone": "Blackrock Depths", "boss": False},
    10929: {"name": "Haleh", "lvl": 60, "type": "Dragonkin", "zone": "Winterspring", "boss": False},
    10182: {"name": "Rexxar", "lvl": 60, "type": "Humanoid", "zone": "Desolace", "boss": False},
}

SEED_OBJECTS: Dict[int, Dict[str, Any]] = {
    176589: {"name": "Black Lotus", "prof": "Herbalism", "skill": 300, "zones": ["Eastern Plaguelands", "Winterspring", "Silithus", "Burning Steppes"]},
    176586: {"name": "Mountain Silversage", "prof": "Herbalism", "skill": 280, "zones": ["Winterspring", "Eastern Plaguelands", "Un'Goro Crater", "Azshara"]},
    176587: {"name": "Plaguebloom", "prof": "Herbalism", "skill": 285, "zones": ["Eastern Plaguelands", "Western Plaguelands", "Felwood"]},
    176588: {"name": "Icecap", "prof": "Herbalism", "skill": 290, "zones": ["Winterspring"]},
    176584: {"name": "Dreamfoil", "prof": "Herbalism", "skill": 270, "zones": ["Un'Goro Crater", "Azshara", "Eastern Plaguelands", "Burning Steppes"]},
    176583: {"name": "Golden Sansam", "prof": "Herbalism", "skill": 260, "zones": ["Azshara", "Un'Goro Crater", "Feralas", "The Hinterlands"]},
    142145: {"name": "Gromsblood", "prof": "Herbalism", "skill": 250, "zones": ["Felwood", "Blasted Lands", "Desolace", "Ashenvale"]},
    142144: {"name": "Ghost Mushroom", "prof": "Herbalism", "skill": 245, "zones": ["The Hinterlands", "Maraudon", "Dire Maul"]},
    142141: {"name": "Arthas' Tears", "prof": "Herbalism", "skill": 220, "zones": ["Western Plaguelands", "Eastern Plaguelands", "Felwood"]},
    142140: {"name": "Purple Lotus", "prof": "Herbalism", "skill": 210, "zones": ["Azshara", "Feralas", "The Hinterlands", "Tanaris"]},
    2041:   {"name": "Liferoot", "prof": "Herbalism", "skill": 150, "zones": ["Stranglethorn Vale", "Wetlands", "Hillsbrad Foothills"]},
    1620:   {"name": "Mageroyal", "prof": "Herbalism", "skill": 50, "zones": ["Westfall", "The Barrens", "Loch Modan", "Silverpine Forest"]},
    1618:   {"name": "Peacebloom", "prof": "Herbalism", "skill": 1, "zones": ["Elwynn Forest", "Durotar", "Dun Morogh", "Teldrassil"]},
    175404: {"name": "Rich Thorium Vein", "prof": "Mining", "skill": 275, "zones": ["Eastern Plaguelands", "Winterspring", "Un'Goro Crater", "Silithus", "Burning Steppes"]},
    324:    {"name": "Small Thorium Vein", "prof": "Mining", "skill": 245, "zones": ["Un'Goro Crater", "Felwood", "Azshara", "Western Plaguelands"]},
    165658: {"name": "Dark Iron Deposit", "prof": "Mining", "skill": 230, "zones": ["Burning Steppes", "Searing Gorge", "Blackrock Depths"]},
    2047:   {"name": "Truesilver Deposit", "prof": "Mining", "skill": 230, "zones": ["The Hinterlands", "Tanaris", "Feralas", "Azshara"]},
    2040:   {"name": "Mithril Deposit", "prof": "Mining", "skill": 175, "zones": ["Badlands", "The Hinterlands", "Tanaris", "Feralas"]},
    1735:   {"name": "Iron Deposit", "prof": "Mining", "skill": 125, "zones": ["Arathi Highlands", "Thousand Needles", "Alterac Mountains"]},
    1732:   {"name": "Tin Vein", "prof": "Mining", "skill": 65, "zones": ["Redridge Mountains", "The Barrens", "Hillsbrad Foothills"]},
    1731:   {"name": "Copper Vein", "prof": "Mining", "skill": 1, "zones": ["Elwynn Forest", "Durotar", "Dun Morogh", "Darkshore"]},
    2844:   {"name": "Solid Chest", "prof": "Treasure", "skill": 0, "zones": ["Eastern Plaguelands", "Winterspring", "Western Plaguelands", "Burning Steppes"]},
    180685: {"name": "Floating Wreckage", "prof": "Fishing", "skill": 205, "zones": ["Azshara", "Tanaris", "Stranglethorn Vale", "Feralas"]},
}

SEED_SPELLS: Dict[int, Dict[str, Any]] = {
    22888: {"name": "Rallying Cry of the Dragonslayer", "school": "World Buff", "desc": "+140 AP, +5% Melee Crit, +10% Spell Crit (2h)"},
    24425: {"name": "Spirit of Zandalar", "school": "World Buff", "desc": "+15% All Stats, +10% Movement Speed (2h)"},
    16609: {"name": "Warchief's Blessing", "school": "World Buff", "desc": "+300 HP, +15% Melee Haste, +10 MP5 (1h)"},
    15366: {"name": "Songflower Serenade", "school": "World Buff", "desc": "+5% Crit, +15 All Stats (1h)"},
    22817: {"name": "Fengus' Ferocity", "school": "World Buff", "desc": "+200 Attack Power (2h, DMT)"},
    22818: {"name": "Mol'dar's Moxie", "school": "World Buff", "desc": "+15% Stamina (2h, DMT)"},
    22820: {"name": "Slip'kik's Savvy", "school": "World Buff", "desc": "+3% Spell Crit (2h, DMT)"},
    17626: {"name": "Flask of the Titans", "school": "Flask", "desc": "+1200 Max Health (2h, persists through death)"},
    17628: {"name": "Supreme Power", "school": "Flask", "desc": "+150 Spell Damage (2h, persists through death)"},
    17627: {"name": "Distilled Wisdom", "school": "Flask", "desc": "+2000 Max Mana (2h, persists through death)"},
    23028: {"name": "Arcane Brilliance", "school": "Raid Buff", "desc": "+31 Intellect to party/raid"},
    21564: {"name": "Prayer of Fortitude", "school": "Raid Buff", "desc": "+54 Stamina to party/raid"},
    21850: {"name": "Gift of the Wild", "school": "Raid Buff", "desc": "+12 All Stats, +285 Armor, +20 All Resist"},
    25898: {"name": "Greater Blessing of Kings", "school": "Raid Buff", "desc": "+10% All Stats"},
    25899: {"name": "Greater Blessing of Sanctuary", "school": "Raid Buff", "desc": "Reduces damage taken by up to 24"},
    25916: {"name": "Greater Blessing of Might", "school": "Raid Buff", "desc": "+185 Attack Power"},
    25918: {"name": "Greater Blessing of Wisdom", "school": "Raid Buff", "desc": "+33 Mana per 5 sec"},
    20475: {"name": "Living Bomb", "school": "Boss Mechanic", "desc": "Baron Geddon - run out of raid before 8s detonation!"},
    18173: {"name": "Burning Adrenaline", "school": "Boss Mechanic", "desc": "Vaelastrasz - instant casts, explodes on death!"},
    23170: {"name": "Brood Affliction: Bronze", "school": "Boss Mechanic", "desc": "Chromaggus - use Hourglass Sand immediately!"},
    28089: {"name": "Polarity Shift", "school": "Boss Mechanic", "desc": "Thaddius - stack with matching +/- polarity!"},
    29204: {"name": "Fungal Creep", "school": "Boss Mechanic", "desc": "Loatheb - +50% Crit, zero threat for 90s"},
}


# ---------------------------------------------------------------------------
# Console Progress Reporting (ASCII-safe for Windows PowerShell & POSIX)
# ---------------------------------------------------------------------------

def format_duration(seconds: float) -> str:
    if seconds < 0:
        seconds = 0.0
    if seconds < 10.0:
        return f"{seconds:.1f}s"
    total_secs = int(round(seconds))
    if total_secs < 60:
        return f"{total_secs}s"
    mins, secs = divmod(total_secs, 60)
    if mins < 60:
        return f"{mins}m {secs:02d}s"
    hrs, mins = divmod(mins, 60)
    return f"{hrs}h {mins:02d}m {secs:02d}s"


def format_bytes(num_bytes: float) -> str:
    if num_bytes < 1024:
        return f"{int(num_bytes)} B"
    if num_bytes < 1024 * 1024:
        return f"{num_bytes / 1024:.1f} KB"
    return f"{num_bytes / (1024 * 1024):.1f} MB"


def render_progress_bar(current: float, total: float, width: int = 16) -> str:
    if total <= 0:
        return "[" + ("#" * width) + "]"
    ratio = max(0.0, min(1.0, current / total))
    filled = int(round(ratio * width))
    return "[" + ("#" * filled) + ("-" * (width - filled)) + "]"


class ProgressReporter:
    """Zero-dependency, PowerShell-safe terminal progress reporter."""

    def __init__(self, verbose: bool = False, quiet: bool = False) -> None:
        self.verbose = verbose
        self.quiet = quiet
        self.is_tty = bool(getattr(sys.stdout, "isatty", lambda: False)())
        self._last_line_len = 0
        self._inline_active = False

    def _term_width(self) -> int:
        try:
            cols = shutil.get_terminal_size(fallback=(100, 24)).columns
            return max(60, min(cols, 180))
        except Exception:
            return 100

    def _clear_inline(self) -> None:
        if self._inline_active:
            sys.stdout.write("\r" + (" " * self._last_line_len) + "\r")
            sys.stdout.flush()
            self._inline_active = False
            self._last_line_len = 0

    def log(self, message: str) -> None:
        if self.quiet:
            return
        self._clear_inline()
        sys.stdout.write(message + "\n")
        sys.stdout.flush()

    def warn(self, message: str) -> None:
        self._clear_inline()
        sys.stderr.write(message + "\n")
        sys.stderr.flush()

    def write_inline(self, line: str, emit_line: bool = False) -> None:
        if self.quiet:
            return
        if self.verbose or not self.is_tty:
            if self.verbose or emit_line:
                sys.stdout.write(line + "\n")
                sys.stdout.flush()
            return

        max_len = self._term_width() - 1
        if len(line) > max_len:
            line = line[: max_len - 3] + "..."
        pad = max(0, self._last_line_len - len(line))
        sys.stdout.write("\r" + line + (" " * pad))
        sys.stdout.flush()
        self._last_line_len = len(line)
        self._inline_active = True

    def update(
        self,
        *,
        step_label: str,
        current: int,
        total: int,
        live_count: int,
        cache_count: int,
        miss_count: int,
        eta_seconds: Optional[float],
        detail: str,
        emit_line: bool = False,
    ) -> None:
        pct = (100.0 * current / total) if total > 0 else 100.0
        bar = render_progress_bar(current, total, width=16)
        eta_txt = format_duration(eta_seconds) if eta_seconds is not None else "--"
        stats = f"L:{live_count} C:{cache_count} M:{miss_count}"
        line = f"{step_label} {bar} {pct:5.1f}% ({current}/{total}) {stats} ETA {eta_txt} | {detail}"
        self.write_inline(line, emit_line=emit_line)

    def finish_inline(self, summary: str) -> None:
        if self.quiet:
            return
        self._clear_inline()
        sys.stdout.write(summary + "\n")
        sys.stdout.flush()


# ---------------------------------------------------------------------------
# Networking Helpers, Streaming Bulk Downloader & Wowhead Tooltip Client
# ---------------------------------------------------------------------------

_ORIG_GETADDRINFO = socket.getaddrinfo


def configure_console() -> None:
    """Ensure unbuffered, encoding-safe stdout/stderr on Windows PowerShell."""
    for stream in (sys.stdout, sys.stderr):
        reconfigure = getattr(stream, "reconfigure", None)
        if callable(reconfigure):
            try:
                reconfigure(line_buffering=True, errors="replace")
            except Exception:
                pass


def enable_ipv4_only() -> None:
    """Restrict DNS lookups to IPv4 (fixes broken IPv6/DS-Lite stalls on Windows)."""
    def _ipv4_getaddrinfo(host, port, family=0, type=0, proto=0, flags=0):
        return _ORIG_GETADDRINFO(host, port, socket.AF_INET, type, proto, flags)
    socket.getaddrinfo = _ipv4_getaddrinfo


def build_url_opener(no_proxy: bool = False) -> urllib.request.OpenerDirector:
    if no_proxy:
        return urllib.request.build_opener(urllib.request.ProxyHandler({}))
    return urllib.request.build_opener()


def _make_request(url: str, referer: Optional[str] = None) -> urllib.request.Request:
    headers = {
        "User-Agent": USER_AGENT,
        "Accept": "application/json, text/plain, */*",
    }
    if referer:
        headers["Referer"] = referer
    return urllib.request.Request(url, headers=headers)


def download_bulk_cached(
    url: str,
    cache_path: Path,
    label: str,
    reporter: ProgressReporter,
    timeout: float = 20.0,
    opener: Optional[urllib.request.OpenerDirector] = None,
    force_refresh: bool = False,
) -> Optional[str]:
    """Download a bulk dataset file with streaming MB progress bar & atomic disk cache."""
    cache_path.parent.mkdir(parents=True, exist_ok=True)
    if cache_path.exists() and cache_path.stat().st_size > 0 and not force_refresh:
        size_txt = format_bytes(cache_path.stat().st_size)
        reporter.log(f"  [cache] {label} ({size_txt})")
        return cache_path.read_text(encoding="utf-8", errors="replace")

    req = _make_request(url)
    open_fn = opener.open if opener is not None else urllib.request.urlopen
    t0 = time.monotonic()
    tmp_path = cache_path.with_suffix(cache_path.suffix + ".part")

    try:
        with open_fn(req, timeout=timeout) as resp:
            cl_hdr = resp.headers.get("Content-Length")
            total_bytes = int(cl_hdr) if (cl_hdr and cl_hdr.isdigit()) else 0
            downloaded = 0
            last_ui = 0.0
            chunks: List[bytes] = []

            while True:
                block = resp.read(65536)
                if not block:
                    break
                chunks.append(block)
                downloaded += len(block)
                now = time.monotonic()
                if now - last_ui >= 0.12:
                    elapsed = max(0.01, now - t0)
                    speed = format_bytes(downloaded / elapsed) + "/s"
                    if total_bytes > 0:
                        pct = min(100.0, 100.0 * downloaded / total_bytes)
                        bar = render_progress_bar(downloaded, total_bytes, width=16)
                        line = (
                            f"  [fetch] {label} {bar} {pct:5.1f}% "
                            f"({format_bytes(downloaded)}/{format_bytes(total_bytes)}) {speed}"
                        )
                    else:
                        line = f"  [fetch] {label} {format_bytes(downloaded)} ({speed})"
                    reporter.write_inline(line, emit_line=False)
                    last_ui = now

            raw = b"".join(chunks)
            tmp_path.write_bytes(raw)
            tmp_path.replace(cache_path)
            elapsed = time.monotonic() - t0
            reporter.finish_inline(
                f"  [fetch] {label} -- {format_bytes(len(raw))} in {format_duration(elapsed)}"
            )
            return raw.decode("utf-8", errors="replace")
    except Exception as exc:
        if tmp_path.exists():
            try:
                tmp_path.unlink()
            except Exception:
                pass
        reporter.warn(f"  [warn] Failed to download {label} ({type(exc).__name__}: {exc})")
        return None


def resolve_forever_build(
    cache_dir: Path,
    reporter: ProgressReporter,
    timeout: float = 10.0,
    opener: Optional[urllib.request.OpenerDirector] = None,
    force_refresh: bool = False,
) -> Optional[str]:
    """Query wago.tools ONLY for Warcraft Forever (1.60.*) builds — NEVER Classic Era (1.15.*)."""
    txt = download_bulk_cached(
        BULK_URLS["wago_builds"],
        cache_dir / "wago_builds.json",
        "Warcraft Forever 1.60.* build manifest (wago.tools)",
        reporter,
        timeout=timeout,
        opener=opener,
        force_refresh=force_refresh,
    )
    if not txt:
        return None
    try:
        data = json.loads(txt)
        if not isinstance(data, dict):
            return None
        # 1) Prefer explicit Forever product keys if present
        for product_key, builds in data.items():
            if "forever" in str(product_key).lower() and isinstance(builds, list):
                for entry in builds:
                    ver = str(entry.get("version") or "") if isinstance(entry, dict) else ""
                    if ver.startswith(FOREVER_VERSION_PREFIX):
                        return ver
        # 2) Otherwise accept ANY product entry whose version strictly matches 1.60.*
        for _, builds in data.items():
            if not isinstance(builds, list):
                continue
            for entry in builds:
                ver = str(entry.get("version") or "") if isinstance(entry, dict) else ""
                if ver.startswith(FOREVER_VERSION_PREFIX):
                    return ver
    except Exception:
        return None
    return None


def _parse_csv_rows(csv_text: str) -> Iterable[Dict[str, str]]:
    reader = csv.DictReader(io.StringIO(csv_text))
    for row in reader:
        if row:
            yield row


def _first_nonempty(row: Dict[str, str], keys: Sequence[str]) -> str:
    for k in keys:
        val = row.get(k)
        if val is not None and str(val).strip() != "":
            return str(val).strip()
    return ""


def parse_forever_db2_tables(
    tables: Dict[str, Optional[str]],
    reporter: ProgressReporter,
) -> Tuple[
    Dict[int, Dict[str, Any]],
    Dict[int, Dict[str, Any]],
    Dict[int, Dict[str, Any]],
    Dict[int, Dict[str, Any]],
    Dict[int, Dict[str, Any]],
    int,
]:
    """Parse authentic Warcraft Forever 1.60.* DB2 CSV tables (ItemSparse, QuestV2, Creature, GameObjects, SpellName)."""
    items: Dict[int, Dict[str, Any]] = {}
    quests: Dict[int, Dict[str, Any]] = {}
    npcs: Dict[int, Dict[str, Any]] = {}
    objects: Dict[int, Dict[str, Any]] = {}
    spells: Dict[int, Dict[str, Any]] = {}
    skipped = 0

    item_csv = tables.get("ItemSparse")
    if item_csv:
        for row in _parse_csv_rows(item_csv):
            raw_id = _first_nonempty(row, ("ID", "Id", "id"))
            if not raw_id.isdigit():
                continue
            iid = int(raw_id)
            name = _first_nonempty(row, ("Display_lang", "Name_lang", "Name", "Display"))
            if is_excluded_non_forever_entry("item", iid, name, from_classic_fallback=False):
                skipped += 1
                continue
            rec: Dict[str, Any] = {"name": name}
            q_raw = _first_nonempty(row, ("OverallQualityID", "Quality"))
            if q_raw.isdigit():
                rec["q"] = int(q_raw)
            ilvl_raw = _first_nonempty(row, ("ItemLevel",))
            if ilvl_raw.isdigit() and int(ilvl_raw) > 0:
                rec["ilvl"] = int(ilvl_raw)
            items[iid] = rec

    quest_csv = tables.get("QuestV2")
    if quest_csv:
        for row in _parse_csv_rows(quest_csv):
            raw_id = _first_nonempty(row, ("ID", "Id", "id"))
            if not raw_id.isdigit():
                continue
            qid = int(raw_id)
            name = _first_nonempty(row, ("LogTitle", "Name_lang", "Title"))
            lvl_raw = _first_nonempty(row, ("QuestLevel", "Level"))
            lvl = int(lvl_raw) if lvl_raw.isdigit() else None
            if is_excluded_non_forever_entry("quest", qid, name, level=lvl, from_classic_fallback=False):
                skipped += 1
                continue
            rec = {"name": name}
            if lvl is not None and lvl > 0:
                rec["lvl"] = lvl
            quests[qid] = rec

    npc_csv = tables.get("Creature")
    if npc_csv:
        for row in _parse_csv_rows(npc_csv):
            raw_id = _first_nonempty(row, ("ID", "Id", "id"))
            if not raw_id.isdigit():
                continue
            nid = int(raw_id)
            name = _first_nonempty(row, ("Name_lang", "Name[0]", "Name"))
            if is_excluded_non_forever_entry("npc", nid, name, from_classic_fallback=False):
                skipped += 1
                continue
            npcs[nid] = {"name": name}

    obj_csv = tables.get("GameObjects")
    if obj_csv:
        for row in _parse_csv_rows(obj_csv):
            raw_id = _first_nonempty(row, ("ID", "Id", "id"))
            if not raw_id.isdigit():
                continue
            oid = int(raw_id)
            name = _first_nonempty(row, ("Name_lang", "Name"))
            if is_excluded_non_forever_entry("object", oid, name, from_classic_fallback=False):
                skipped += 1
                continue
            rec = {"name": name}
            prof, skill = infer_object_profession(name)
            if prof:
                rec["prof"] = prof
            if skill > 0:
                rec["skill"] = skill
            objects[oid] = rec

    spell_csv = tables.get("SpellName")
    if spell_csv:
        for row in _parse_csv_rows(spell_csv):
            raw_id = _first_nonempty(row, ("ID", "Id", "id"))
            if not raw_id.isdigit():
                continue
            spid = int(raw_id)
            spname = _first_nonempty(row, ("Name_lang", "Name"))
            if is_excluded_non_forever_entry("spell", spid, spname, from_classic_fallback=False):
                skipped += 1
                continue
            spells[spid] = {"name": spname}

    reporter.log(
        f"[Forever DB2] Parsed {len(items):,} items, {len(quests):,} quests, "
        f"{len(npcs):,} NPCs, {len(objects):,} objects, {len(spells):,} spells "
        f"({skipped:,} non-Forever/stub rows excluded)."
    )
    return items, quests, npcs, objects, spells, skipped


def build_forever_database_from_local_db2(
    db2_dir: Path,
    reporter: ProgressReporter,
) -> Tuple[
    Dict[int, Dict[str, Any]],
    Dict[int, Dict[str, Any]],
    Dict[int, Dict[str, Any]],
    Dict[int, Dict[str, Any]],
    Dict[int, Dict[str, Any]],
    bool,
]:
    tables: Dict[str, Optional[str]] = {}
    found_any = False
    for tbl in ("ItemSparse", "QuestV2", "Creature", "GameObjects", "SpellName"):
        for cand in (db2_dir / f"{tbl}.csv", db2_dir / f"{tbl.lower()}.csv"):
            if cand.exists() and cand.stat().st_size > 0:
                reporter.log(f"  [local-db2] Reading {cand.name}...")
                tables[tbl] = cand.read_text(encoding="utf-8", errors="replace")
                found_any = True
                break
    if not found_any:
        return {}, {}, {}, {}, {}, False
    items, quests, npcs, objects, spells, _ = parse_forever_db2_tables(tables, reporter)
    got_data = any([items, quests, npcs, objects, spells])
    return items, quests, npcs, objects, spells, got_data


def build_forever_database_from_wago(
    forever_build: str,
    cache_dir: Path,
    reporter: ProgressReporter,
    timeout: float = 20.0,
    opener: Optional[urllib.request.OpenerDirector] = None,
    force_refresh: bool = False,
) -> Tuple[
    Dict[int, Dict[str, Any]],
    Dict[int, Dict[str, Any]],
    Dict[int, Dict[str, Any]],
    Dict[int, Dict[str, Any]],
    Dict[int, Dict[str, Any]],
    bool,
]:
    bulk_dir = cache_dir / f"forever_{forever_build}"
    bulk_dir.mkdir(parents=True, exist_ok=True)
    tables: Dict[str, Optional[str]] = {}
    for tbl in ("ItemSparse", "QuestV2", "Creature", "GameObjects", "SpellName"):
        url = f"https://wago.tools/db2/{tbl}/csv?build={forever_build}"
        tables[tbl] = download_bulk_cached(
            url,
            bulk_dir / f"wago_{tbl}_{forever_build}.csv",
            f"Warcraft Forever DB2 {tbl} ({forever_build})",
            reporter,
            timeout=max(timeout, 25.0),
            opener=opener,
            force_refresh=force_refresh,
        )
    if not any(tables.values()):
        return {}, {}, {}, {}, {}, False
    items, quests, npcs, objects, spells, _ = parse_forever_db2_tables(tables, reporter)
    got_data = any([items, quests, npcs, objects, spells])
    return items, quests, npcs, objects, spells, got_data


# ---------------------------------------------------------------------------
# Fast Parsers for Full Classic Era Bulk Datasets
# ---------------------------------------------------------------------------

def lua_unescape(text: str) -> str:
    return (
        text.replace('\\"', '"')
        .replace("\\'", "'")
        .replace("\\n", " ")
        .replace("\\r", " ")
        .replace("\\\\", "\\")
        .strip()
    )


def parse_pf_flat_string_table(lua_text: str) -> Dict[int, str]:
    """Parse `[123] = "Name",` tables from pfQuest localization Lua files."""
    out: Dict[int, str] = {}
    for m in re.finditer(r'^\s*\[(\d+)\]\s*=\s*"((?:\\.|[^"\\])*)"', lua_text, re.M):
        out[int(m.group(1))] = lua_unescape(m.group(2))
    return out


def parse_pf_quests_enUS(lua_text: str) -> Dict[int, str]:
    """Parse quest titles (`["T"]`) from pfQuest enUS/quests.lua."""
    out: Dict[int, str] = {}
    cur_id: Optional[int] = None
    id_re = re.compile(r'^\s{2}\[(\d+)\]\s*=\s*\{')
    title_re = re.compile(r'\["T"\]\s*=\s*"((?:\\.|[^"\\])*)"')
    for line in lua_text.splitlines():
        m_id = id_re.match(line)
        if m_id:
            cur_id = int(m_id.group(1))
            continue
        if cur_id is not None:
            m_t = title_re.search(line)
            if m_t:
                out[cur_id] = lua_unescape(m_t.group(1))
                cur_id = None
    return out


def parse_pf_quests_data(lua_text: str) -> Dict[int, Dict[str, Any]]:
    """Parse quest level, min level, race bitmask, and start giver from pfQuest db/quests.lua."""
    out: Dict[int, Dict[str, Any]] = {}
    blocks = re.split(r'(?m)^  \[(\d+)\] = \{', lua_text)
    # blocks = [header, id1, body1, id2, body2, ...]
    for i in range(1, len(blocks) - 1, 2):
        qid = int(blocks[i])
        body = blocks[i + 1]
        rec: Dict[str, Any] = {}
        m_lvl = re.search(r'\["lvl"\]\s*=\s*(\d+)', body)
        if m_lvl:
            rec["lvl"] = int(m_lvl.group(1))
        m_min = re.search(r'\["min"\]\s*=\s*(\d+)', body)
        if m_min:
            rec["min"] = int(m_min.group(1))
        m_race = re.search(r'\["race"\]\s*=\s*(\d+)', body)
        if m_race:
            mask = int(m_race.group(1))
            is_ally = bool(mask & 77)
            is_horde = bool(mask & 178)
            if is_ally and not is_horde:
                rec["side"] = "Alliance"
            elif is_horde and not is_ally:
                rec["side"] = "Horde"
            else:
                rec["side"] = "Both"
        m_start_u = re.search(r'\["start"\]\s*=\s*\{[^}]*\["U"\]\s*=\s*\{\s*(\d+)', body, re.S)
        if m_start_u:
            rec["start_npc"] = int(m_start_u.group(1))
        out[qid] = rec
    return out


def parse_pf_coords_blocks(
    lua_text: str,
    zones: Dict[int, str],
    collect_all_zones: bool = False,
) -> Dict[int, Dict[str, Any]]:
    """Parse pfQuest db/units.lua or db/objects.lua spawn coordinates & level."""
    out: Dict[int, Dict[str, Any]] = {}
    blocks = re.split(r'(?m)^  \[(\d+)\] = \{', lua_text)
    coord_re = re.compile(r'\[\d+\]\s*=\s*\{\s*([\d.]+)\s*,\s*([\d.]+)\s*,\s*(\d+)')
    lvl_re = re.compile(r'\["lvl"\]\s*=\s*"([^"]+)"')
    for i in range(1, len(blocks) - 1, 2):
        eid = int(blocks[i])
        body = blocks[i + 1]
        rec: Dict[str, Any] = {}

        m_lvl = lvl_re.search(body)
        if m_lvl:
            raw_lvl = m_lvl.group(1).strip()
            if raw_lvl == "??":
                rec["lvl"] = 63
                rec["boss"] = True
            else:
                m_num = re.search(r'(\d+)$', raw_lvl)
                if m_num:
                    lv = int(m_num.group(1))
                    rec["lvl"] = lv
                    if lv >= 63:
                        rec["boss"] = True

        if collect_all_zones:
            z_seen: List[str] = []
            for mc in coord_re.finditer(body):
                zid = int(mc.group(3))
                zname = zones.get(zid)
                if zname and zname not in z_seen:
                    z_seen.append(zname)
                    if len(z_seen) >= 6:
                        break
            if z_seen:
                rec["zones"] = z_seen
        else:
            mc = coord_re.search(body)
            if mc:
                rec["x"] = round(float(mc.group(1)), 1)
                rec["y"] = round(float(mc.group(2)), 1)
                zid = int(mc.group(3))
                if zid in zones:
                    rec["zone"] = zones[zid]
        out[eid] = rec
    return out


def format_classic_item_source(src: Any) -> str:
    if not isinstance(src, dict):
        return ""
    cat = str(src.get("category") or "").strip()
    if cat == "Boss Drop":
        name = str(src.get("name") or "").strip()
        zone = str(src.get("zone") or "").strip()
        if name and zone:
            return f"{zone} - {name}"
        return name or zone or "Boss Drop"
    if cat == "Quest":
        quests = src.get("quests")
        if isinstance(quests, list) and quests:
            qname = str(quests[0].get("name") or "").strip()
            if qname:
                return f"Quest: {qname}"
        return "Quest"
    if cat == "Vendor":
        return "Vendor"
    if cat == "Drop":
        name = str(src.get("name") or "").strip()
        return f"Drop: {name}" if name else "World Drop"
    return cat


def infer_object_profession(name: str) -> Tuple[str, int]:
    low = name.lower()
    for needle, prof, skill in GATHERING_HINTS:
        if needle in low:
            return prof, skill
    return "", 0


def build_filtered_vanilla_baseline(
    cache_dir: Path,
    reporter: ProgressReporter,
    timeout: float = 20.0,
    opener: Optional[urllib.request.OpenerDirector] = None,
    force_refresh: bool = False,
    locale: str = "deDE",
) -> Tuple[
    Dict[int, Dict[str, Any]],
    Dict[int, Dict[str, Any]],
    Dict[int, Dict[str, Any]],
    Dict[int, Dict[str, Any]],
    Dict[int, Dict[str, Any]],
    bool,
]:
    """Opt-in ONLY (`--allow-classic-base`): builds a strictly Forever-filtered 1-60 baseline.

    Every single item, quest, NPC, object, zone, and talent/spell passes through
    `is_excluded_non_forever_entry(..., from_classic_fallback=True)` so Season of
    Discovery (SoD), Hardcore/Era-only, TBC/Outland, WotLK, and Retail entries
    can NEVER enter PluribusWowheadDB. Also NEVER downloads Classic Era SpellName DB2.
    """
    bulk_dir = cache_dir / "bulk_filtered"
    bulk_dir.mkdir(parents=True, exist_ok=True)
    loc = "deDE" if locale.lower() == "dede" else "enUS"

    items: Dict[int, Dict[str, Any]] = {}
    quests: Dict[int, Dict[str, Any]] = {}
    npcs: Dict[int, Dict[str, Any]] = {}
    objects: Dict[int, Dict[str, Any]] = {}
    spells: Dict[int, Dict[str, Any]] = {}
    excluded_count = 0

    reporter.log(f"[1/5 Zones] Downloading 1-60 zone index ({loc}) with Forever filter...")
    zones_txt = download_bulk_cached(
        BULK_URLS[f"zones_{loc}"], bulk_dir / f"pf_zones_{loc}.lua", f"Zones ({loc})",
        reporter, timeout=timeout, opener=opener, force_refresh=force_refresh,
    )
    raw_zones = parse_pf_flat_string_table(zones_txt) if zones_txt else {}
    zones = {
        zid: zname
        for zid, zname in raw_zones.items()
        if not is_excluded_non_forever_entry("zone", zid, zname, zone=zname, from_classic_fallback=True)
    }
    reporter.log(f"[1/5 Zones] Kept {len(zones):,} Forever-compatible zones.")

    # --- 2. Items ---
    reporter.log(f"[2/5 Items] Downloading 1-60 item baseline ({loc}) with strict SoD/TBC filter...")
    pf_items_txt = download_bulk_cached(
        BULK_URLS[f"items_{loc}"], bulk_dir / f"pf_items_{loc}.lua", f"Baseline Items ({loc})",
        reporter, timeout=timeout, opener=opener, force_refresh=force_refresh,
    )
    classic_items_txt = download_bulk_cached(
        BULK_URLS["classic_items_json"], bulk_dir / "classic_items.json", "1-60 Item Metadata",
        reporter, timeout=max(timeout, 30.0), opener=opener, force_refresh=force_refresh,
    )
    pf_item_names = parse_pf_flat_string_table(pf_items_txt) if pf_items_txt else {}
    for iid, iname in pf_item_names.items():
        if is_excluded_non_forever_entry("item", iid, iname, from_classic_fallback=True):
            excluded_count += 1
            continue
        items[iid] = {"name": iname}

    if classic_items_txt:
        try:
            raw_items = json.loads(classic_items_txt)
            if isinstance(raw_items, list):
                for entry in raw_items:
                    if not isinstance(entry, dict):
                        continue
                    iid = entry.get("itemId")
                    if not isinstance(iid, int):
                        continue
                    if iid not in pf_item_names and iid > 24500:
                        excluded_count += 1
                        continue
                    name = str(pf_item_names.get(iid) or entry.get("name") or "").strip()
                    src_txt = format_classic_item_source(entry.get("source"))
                    if is_excluded_non_forever_entry("item", iid, name, zone=src_txt, from_classic_fallback=True):
                        excluded_count += 1
                        continue
                    rec: Dict[str, Any] = {"name": name}
                    q_raw = entry.get("quality")
                    if isinstance(q_raw, str):
                        rec["q"] = QUALITY_NAME_TO_INT.get(q_raw.lower(), 1)
                    elif isinstance(q_raw, int):
                        rec["q"] = q_raw
                    ilvl = entry.get("itemLevel")
                    if isinstance(ilvl, int) and ilvl > 0:
                        rec["ilvl"] = ilvl
                    slot = str(entry.get("slot") or "").strip()
                    if slot and slot != "Non-equippable":
                        rec["slot"] = slot
                    cls = str(entry.get("subclass") or entry.get("class") or "").strip()
                    if cls:
                        rec["class"] = cls
                    icon = str(entry.get("icon") or "").strip()
                    if icon:
                        rec["icon"] = icon
                    if src_txt:
                        rec["src"] = src_txt
                    items[iid] = rec
        except Exception as exc:
            reporter.warn(f"  [warn] Could not parse item metadata JSON ({exc})")
    reporter.log(f"[2/5 Items] Compiled {len(items):,} Forever-safe items.")

    # --- 3. NPCs ---
    reporter.log(f"[3/5 NPCs] Downloading 1-60 NPC baseline ({loc})...")
    units_en_txt = download_bulk_cached(
        BULK_URLS[f"units_{loc}"], bulk_dir / f"pf_units_{loc}.lua", f"Baseline NPC Names ({loc})",
        reporter, timeout=timeout, opener=opener, force_refresh=force_refresh,
    )
    units_data_txt = download_bulk_cached(
        BULK_URLS["units_data"], bulk_dir / "pf_units_data.lua", "Baseline NPC Spawns",
        reporter, timeout=timeout, opener=opener, force_refresh=force_refresh,
    )
    unit_names = parse_pf_flat_string_table(units_en_txt) if units_en_txt else {}
    unit_meta = parse_pf_coords_blocks(units_data_txt, zones, collect_all_zones=False) if units_data_txt else {}

    for uid, uname in unit_names.items():
        meta = unit_meta.get(uid) or {}
        if is_excluded_non_forever_entry(
            "npc", uid, uname,
            zone=str(meta.get("zone") or ""),
            level=meta.get("lvl") if isinstance(meta.get("lvl"), int) else None,
            from_classic_fallback=True,
        ):
            excluded_count += 1
            continue
        rec = {"name": uname}
        if "lvl" in meta:
            rec["lvl"] = meta["lvl"]
        if meta.get("zone"):
            rec["zone"] = meta["zone"]
        if meta.get("boss"):
            rec["boss"] = True
        npcs[uid] = rec
    reporter.log(f"[3/5 NPCs] Compiled {len(npcs):,} Forever-safe NPCs & bosses.")

    # --- 4. Quests ---
    reporter.log(f"[4/5 Quests] Downloading 1-60 quest baseline ({loc})...")
    quests_en_txt = download_bulk_cached(
        BULK_URLS[f"quests_{loc}"], bulk_dir / f"pf_quests_{loc}.lua", f"Baseline Quest Titles ({loc})",
        reporter, timeout=timeout, opener=opener, force_refresh=force_refresh,
    )
    quests_data_txt = download_bulk_cached(
        BULK_URLS["quests_data"], bulk_dir / "pf_quests_data.lua", "Baseline Quest Metadata",
        reporter, timeout=timeout, opener=opener, force_refresh=force_refresh,
    )
    quest_titles = parse_pf_quests_enUS(quests_en_txt) if quests_en_txt else {}
    quest_meta = parse_pf_quests_data(quests_data_txt) if quests_data_txt else {}

    for qid, qtitle in quest_titles.items():
        qm = quest_meta.get(qid) or {}
        giver_id = qm.get("start_npc")
        gm = unit_meta.get(giver_id) if isinstance(giver_id, int) else None
        qzone = str((gm or {}).get("zone") or "")
        qlvl = qm.get("lvl") if isinstance(qm.get("lvl"), int) else None
        if is_excluded_non_forever_entry("quest", qid, qtitle, zone=qzone, level=qlvl, from_classic_fallback=True):
            excluded_count += 1
            continue
        rec = {"name": qtitle}
        if qlvl is not None:
            rec["lvl"] = qlvl
        if "min" in qm:
            rec["min"] = qm["min"]
        if "side" in qm:
            rec["side"] = qm["side"]
        if isinstance(giver_id, int):
            gname = unit_names.get(giver_id)
            if gname:
                rec["giver"] = gname
            if gm:
                if gm.get("zone"):
                    rec["zone"] = gm["zone"]
                if "x" in gm and "y" in gm:
                    rec["x"] = gm["x"]
                    rec["y"] = gm["y"]
        quests[qid] = rec
    reporter.log(f"[4/5 Quests] Compiled {len(quests):,} Forever-safe quests.")

    # --- 5. Objects & Gathering Nodes ---
    reporter.log(f"[5/5 Objects] Downloading 1-60 gathering nodes & objects ({loc})...")
    objs_en_txt = download_bulk_cached(
        BULK_URLS[f"objects_{loc}"], bulk_dir / f"pf_objects_{loc}.lua", f"Baseline Object Names ({loc})",
        reporter, timeout=timeout, opener=opener, force_refresh=force_refresh,
    )
    objs_data_txt = download_bulk_cached(
        BULK_URLS["objects_data"], bulk_dir / "pf_objects_data.lua", "Baseline Object Spawns",
        reporter, timeout=timeout, opener=opener, force_refresh=force_refresh,
    )
    obj_names = parse_pf_flat_string_table(objs_en_txt) if objs_en_txt else {}
    obj_meta = parse_pf_coords_blocks(objs_data_txt, zones, collect_all_zones=True) if objs_data_txt else {}

    for oid, oname in obj_names.items():
        om = obj_meta.get(oid) or {}
        ozones = om.get("zones") or []
        if is_excluded_non_forever_entry("object", oid, oname, zones=ozones, from_classic_fallback=True):
            excluded_count += 1
            continue
        rec = {"name": oname}
        prof, skill = infer_object_profession(oname)
        if prof:
            rec["prof"] = prof
        if skill > 0:
            rec["skill"] = skill
        if ozones:
            rec["zones"] = ozones
        objects[oid] = rec
    reporter.log(
        f"[5/5 Objects] Compiled {len(objects):,} Forever-safe objects "
        f"(total Classic-Era/SoD/TBC/stub entries filtered out: {excluded_count:,})."
    )

    # Note: We intentionally DO NOT pull `wow_classic_era` SpellName DB2 here because it contains
    # Season of Discovery (SoD) runes/abilities and Classic-Era-only spells. Use `--forever-db2-dir`
    # or a Wago `1.60.*` build for full Warcraft Forever spells.
    got_bulk = (len(items) > 0) or (len(quests) > 0) or (len(npcs) > 0)
    return items, quests, npcs, objects, spells, got_bulk


# ---------------------------------------------------------------------------
# Wowhead Live Tooltip Enricher (for custom IDs or --wowhead-enrich)
# ---------------------------------------------------------------------------

def preflight_check(
    cache_dir: Path,
    timeout: float = 6.0,
    opener: Optional[urllib.request.OpenerDirector] = None,
    locale: str = "deDE",
) -> Tuple[bool, str, float]:
    """Quick single-request connectivity check against Wowhead tooltips (opt-in only)."""
    t0 = time.monotonic()
    locale_id = WOWHEAD_LOCALE_IDS.get(locale, 0)
    url = WOWHEAD_TOOLTIP_URL.format(kind="item", entity_id=19019, locale_id=locale_id)
    req = _make_request(url, referer="https://www.wowhead.com/classic/")
    open_fn = opener.open if opener is not None else urllib.request.urlopen
    try:
        with open_fn(req, timeout=min(timeout, 6.0)) as resp:
            raw = resp.read().decode("utf-8", errors="replace")
            data = json.loads(raw)
            elapsed = time.monotonic() - t0
            if isinstance(data, dict) and data.get("name"):
                cache_dir.mkdir(parents=True, exist_ok=True)
                (cache_dir / f"item_19019_{locale_id}.json").write_text(
                    json.dumps(data, ensure_ascii=False), encoding="utf-8"
                )
                return True, f"HTTP 200 ({data['name']})", elapsed
            return False, "Unexpected non-JSON response from Wowhead", elapsed
    except urllib.error.HTTPError as exc:
        return False, f"HTTP {exc.code} {exc.reason}", time.monotonic() - t0
    except Exception as exc:
        return False, f"{type(exc).__name__}: {exc}", time.monotonic() - t0


def fetch_json_cached_with_status(
    kind: str,
    entity_id: int,
    cache_dir: Path,
    delay: float,
    timeout: float = 8.0,
    retries: int = 1,
    warn_fn: Optional[Callable[[str], None]] = None,
    opener: Optional[urllib.request.OpenerDirector] = None,
    locale: str = "deDE",
) -> Tuple[Optional[Dict[str, Any]], str]:
    locale_id = WOWHEAD_LOCALE_IDS.get(locale, 0)
    cache_dir.mkdir(parents=True, exist_ok=True)
    cache_file = cache_dir / f"{kind}_{entity_id}_{locale_id}.json"
    if cache_file.exists():
        try:
            cached = json.loads(cache_file.read_text(encoding="utf-8"))
            if isinstance(cached, dict) and cached.get("name"):
                return cached, "cache"
        except Exception:
            pass

    url = WOWHEAD_TOOLTIP_URL.format(kind=kind, entity_id=entity_id, locale_id=locale_id)
    req = _make_request(url, referer="https://www.wowhead.com/classic/")
    open_fn = opener.open if opener is not None else urllib.request.urlopen

    last_err: Optional[Exception] = None
    for attempt in range(retries + 1):
        try:
            if delay > 0:
                time.sleep(delay)
            with open_fn(req, timeout=timeout) as resp:
                raw = resp.read().decode("utf-8", errors="replace")
                data = json.loads(raw)
                if isinstance(data, dict) and data.get("name"):
                    cache_file.write_text(
                        json.dumps(data, ensure_ascii=False), encoding="utf-8"
                    )
                    return data, "live"
                return None, "miss"
        except urllib.error.HTTPError as exc:
            last_err = exc
            if exc.code == 404:
                return None, "miss"
            if exc.code in (403, 429):
                msg = f"[warn] Wowhead returned HTTP {exc.code} for {kind}:{entity_id}"
                if warn_fn is not None:
                    warn_fn(msg)
                else:
                    sys.stderr.write(msg + "\n")
                return None, "blocked"
            if attempt < retries:
                time.sleep(min(2.0, max(delay, 0.4) * (attempt + 1)))
        except Exception as exc:
            last_err = exc
            if attempt < retries:
                time.sleep(min(2.0, max(delay, 0.4) * (attempt + 1)))

    msg = f"[warn] Failed to fetch {kind}:{entity_id} ({last_err})"
    if warn_fn is not None:
        warn_fn(msg)
    else:
        sys.stderr.write(msg + "\n")
    return None, "error"


def fetch_json_cached(
    kind: str,
    entity_id: int,
    cache_dir: Path,
    delay: float,
    timeout: float = 8.0,
    retries: int = 1,
) -> Optional[Dict[str, Any]]:
    data, _ = fetch_json_cached_with_status(
        kind=kind,
        entity_id=entity_id,
        cache_dir=cache_dir,
        delay=delay,
        timeout=timeout,
        retries=retries,
    )
    return data


def strip_html(text: str) -> str:
    clean = re.sub(r"<br\s*/?>", " ", text, flags=re.IGNORECASE)
    clean = re.sub(r"<[^>]+>", "", clean)
    clean = html.unescape(clean)
    clean = re.sub(r"\s+", " ", clean).strip()
    return clean


def parse_item_tooltip(data: Dict[str, Any], fallback: Optional[Dict[str, Any]] = None) -> Dict[str, Any]:
    out = dict(fallback or {})
    out["name"] = str(data.get("name") or out.get("name") or "Unknown Item")
    if "quality" in data and isinstance(data["quality"], int):
        out["q"] = data["quality"]
    tooltip = str(data.get("tooltip") or "")
    m_ilvl = re.search(r"Item Level\s*(?:<!--ilvl-->)?(\d+)", tooltip, re.IGNORECASE)
    if m_ilvl:
        out["ilvl"] = int(m_ilvl.group(1))
    if data.get("icon"):
        out["icon"] = str(data["icon"])
    out.setdefault("q", 1)
    out.setdefault("src", "Warcraft Forever DB")
    return out


def parse_quest_tooltip(data: Dict[str, Any], fallback: Optional[Dict[str, Any]] = None) -> Dict[str, Any]:
    out = dict(fallback or {})
    out["name"] = str(data.get("name") or out.get("name") or "Unknown Quest")
    tooltip = strip_html(str(data.get("tooltip") or ""))
    m_lvl = re.search(r"Level\s+(\d+)", tooltip, re.IGNORECASE)
    if m_lvl:
        out["lvl"] = int(m_lvl.group(1))
    out.setdefault("lvl", 60)
    return out


def parse_npc_tooltip(data: Dict[str, Any], fallback: Optional[Dict[str, Any]] = None) -> Dict[str, Any]:
    out = dict(fallback or {})
    out["name"] = str(data.get("name") or out.get("name") or "Unknown NPC")
    tooltip = strip_html(str(data.get("tooltip") or ""))
    m_lvl = re.search(r"Level\s+(\d+|\?\?)", tooltip, re.IGNORECASE)
    if m_lvl:
        out["lvl"] = 63 if m_lvl.group(1) == "??" else int(m_lvl.group(1))
    if out.get("lvl", 0) >= 63:
        out["boss"] = True
    return out


def parse_object_tooltip(data: Dict[str, Any], fallback: Optional[Dict[str, Any]] = None) -> Dict[str, Any]:
    out = dict(fallback or {})
    out["name"] = str(data.get("name") or out.get("name") or "Unknown Object")
    tooltip = strip_html(str(data.get("tooltip") or ""))
    m_req = re.search(r"Requires\s+(Herbalism|Mining|Fishing|Lockpicking)\s*\((\d+)\)", tooltip, re.IGNORECASE)
    if m_req:
        out["prof"] = m_req.group(1).title()
        out["skill"] = int(m_req.group(2))
    return out


def parse_spell_tooltip(data: Dict[str, Any], fallback: Optional[Dict[str, Any]] = None) -> Dict[str, Any]:
    out = dict(fallback or {})
    out["name"] = str(data.get("name") or out.get("name") or "Unknown Spell")
    if data.get("icon"):
        out["icon"] = str(data["icon"])
    tooltip = strip_html(str(data.get("tooltip") or ""))
    if tooltip and not out.get("desc"):
        out["desc"] = tooltip[:160]
    return out


# ---------------------------------------------------------------------------
# Safe Lua 5.1 Serializer (Chunked to avoid Lua 5.1 262k constant-pool limit!)
# ---------------------------------------------------------------------------

def lua_escape(value: str) -> str:
    return (
        value.replace("\\", "\\\\")
        .replace('"', '\\"')
        .replace("\r", " ")
        .replace("\n", " ")
    )


def to_lua_value(val: Any) -> str:
    if val is None:
        return "nil"
    if isinstance(val, bool):
        return "true" if val else "false"
    if isinstance(val, (int, float)):
        return str(val)
    if isinstance(val, str):
        return f'"{lua_escape(val)}"'
    if isinstance(val, (list, tuple)):
        return "{" + ",".join(to_lua_value(v) for v in val) + "}"
    if isinstance(val, dict):
        parts = []
        for k in sorted(val.keys()):
            v = val[k]
            if v is None or v == "" or v == []:
                continue
            if isinstance(k, str) and re.match(r"^[A-Za-z_][A-Za-z0-9_]*$", k):
                parts.append(f"{k}={to_lua_value(v)}")
            else:
                parts.append(f"[{to_lua_value(k)}]={to_lua_value(v)}")
        return "{" + ",".join(parts) + "}"
    return f'"{lua_escape(str(val))}"'


def write_lua_table_file(
    path: Path,
    table_name: str,
    entries: Dict[int, Dict[str, Any]],
    header_note: str,
    chunk_size: int = 2000,
) -> int:
    """Write a Lua 5.1 safe table file split into anonymous loader closures.

    Splitting every 2,000 entries into `(function(T) ... end)(DB.<Table>)`
    prevents WoW Classic's Lua 5.1 VM from ever hitting the 262,144
    constant-table limit even with 50,000+ entries in one file.
    """
    path.parent.mkdir(parents=True, exist_ok=True)
    lines: List[str] = [
        f"-- PluribusWowheadDB :: {header_note}",
        "-- Auto-generated by tools/fetch_wowhead_db.py -- DO NOT hand-edit; re-run script to refresh.",
        "local DB = _G.PluribusWowheadDB",
        "if not DB then return end",
        "local T = {}",
        f"DB.{table_name} = T",
        "local function _c(fn) fn(T) end",
    ]
    sorted_ids = sorted(entries.keys())
    for start in range(0, len(sorted_ids), chunk_size):
        batch = sorted_ids[start : start + chunk_size]
        lines.append("_c(function(t)")
        for eid in batch:
            lines.append(f"t[{eid}]={to_lua_value(entries[eid])}")
        lines.append("end)")
    lines.append("")
    content = "\n".join(lines)
    path.write_text(content, encoding="utf-8")
    return len(content.encode("utf-8"))


def write_addon_files(
    out_dir: Path,
    items: Dict[int, Dict[str, Any]],
    quests: Dict[int, Dict[str, Any]],
    npcs: Dict[int, Dict[str, Any]],
    objects: Dict[int, Dict[str, Any]],
    spells: Dict[int, Dict[str, Any]],
    source_mode: str,
    reporter: Optional[ProgressReporter] = None,
) -> None:
    out_dir.mkdir(parents=True, exist_ok=True)
    data_dir = out_dir / "Data"
    data_dir.mkdir(parents=True, exist_ok=True)

    generated_iso = datetime.datetime.now(datetime.timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")

    toc_content = "\n".join([
        f"## Interface: {FOREVER_INTERFACE_TOC}",
        "## Title: |cff00ccffPluribus|r |cffffd100WowheadDB|r",
        "## Notes: Standalone Warcraft Forever (1.60.1) Database for the Pluribus Suite (Items, Quests, NPCs, Gathering Nodes, Spells). Strictly filtered against Classic Era/SoD/TBC leaks.",
        "## Author: Pluribus Community (Warcraft Forever 1.60.1)",
        f"## Version: {SCRIPT_VERSION}",
        "## LoadOnDemand: 0",
        "",
        "Init.lua",
        "Data\\Items.lua",
        "Data\\Quests.lua",
        "Data\\NPCs.lua",
        "Data\\Objects.lua",
        "Data\\Spells.lua",
        "",
    ])
    (out_dir / "PluribusWowheadDB.toc").write_text(toc_content, encoding="utf-8")

    init_content = "\n".join([
        "-- ============================================================================",
        "-- PluribusWowheadDB :: Standalone Warcraft Forever (1.60.1) Database Addon",
        "-- Generated by tools/fetch_wowhead_db.py (strict Forever-only filter)",
        "-- ============================================================================",
        "local DB = {",
        f'    version = "{SCRIPT_VERSION}",',
        f'    targetClient = "1.60.1",',
        f'    generatedAt = "{generated_iso}",',
        f'    sourceMode = "{lua_escape(source_mode)}",',
        "    Items = {},",
        "    Quests = {},",
        "    NPCs = {},",
        "    Objects = {},",
        "    Spells = {},",
        "}",
        "_G.PluribusWowheadDB = DB",
        "",
        "function DB:GetCounts()",
        "    local function count(t)",
        "        local n = 0",
        "        if type(t) == 'table' then for _ in pairs(t) do n = n + 1 end end",
        "        return n",
        "    end",
        "    return {",
        "        items = count(self.Items),",
        "        quests = count(self.Quests),",
        "        npcs = count(self.NPCs),",
        "        objects = count(self.Objects),",
        "        spells = count(self.Spells),",
        "    }",
        "end",
        "",
        "function DB:Lookup(kind, id)",
        "    local numId = tonumber(id)",
        "    if not numId then return nil end",
        "    if kind == 'item' then return self.Items[numId]",
        "    elseif kind == 'quest' then return self.Quests[numId]",
        "    elseif kind == 'npc' then return self.NPCs[numId]",
        "    elseif kind == 'object' then return self.Objects[numId]",
        "    elseif kind == 'spell' then return self.Spells[numId]",
        "    end",
        "    return nil",
        "end",
        "",
        "function DB:FindByName(kind, query, maxResults)",
        "    local bucket = (kind == 'item' and self.Items)",
        "        or (kind == 'quest' and self.Quests)",
        "        or (kind == 'npc' and self.NPCs)",
        "        or (kind == 'object' and self.Objects)",
        "        or (kind == 'spell' and self.Spells)",
        "    if not bucket or not query or query == '' then return {} end",
        "    local needle = string.lower(tostring(query))",
        "    local limit = tonumber(maxResults) or 100",
        "    local hits = {}",
        "    for id, entry in pairs(bucket) do",
        "        if entry and entry.name and string.find(string.lower(entry.name), needle, 1, true) then",
        "            hits[#hits + 1] = { id = id, data = entry }",
        "            if #hits >= limit then break end",
        "        end",
        "    end",
        "    return hits",
        "end",
        "",
    ])
    (out_dir / "Init.lua").write_text(init_content, encoding="utf-8")

    files_spec = [
        ("Items.lua", "Items", items, f"Warcraft Forever Items ({len(items)})"),
        ("Quests.lua", "Quests", quests, f"Warcraft Forever Quests ({len(quests)})"),
        ("NPCs.lua", "NPCs", npcs, f"Warcraft Forever NPCs & Bosses ({len(npcs)})"),
        ("Objects.lua", "Objects", objects, f"Warcraft Forever Gathering Nodes & Objects ({len(objects)})"),
        ("Spells.lua", "Spells", spells, f"Warcraft Forever Spells, Buffs & Mechanics ({len(spells)})"),
    ]
    for fname, tname, data_map, note in files_spec:
        nbytes = write_lua_table_file(data_dir / fname, tname, data_map, note)
        if reporter is not None:
            reporter.log(f"  [write] Data/{fname} ({len(data_map):,} entries, {format_bytes(nbytes)})")


def parse_id_list(raw: Optional[str]) -> List[int]:
    if not raw:
        return []
    ids: List[int] = []
    for part in raw.split(","):
        part = part.strip()
        if not part:
            continue
        if "-" in part:
            a, b = part.split("-", 1)
            if a.isdigit() and b.isdigit():
                lo, hi = int(a), int(b)
                if hi >= lo and (hi - lo) <= 5000:
                    ids.extend(range(lo, hi + 1))
        elif part.isdigit():
            ids.append(int(part))
    return ids


def build_target_ids(
    seed_map: Dict[int, Dict[str, Any]],
    extra_ids: Sequence[int],
    max_items: int,
) -> List[int]:
    # Prioritize user-requested extra IDs first, then curated seed IDs
    ordered = list(dict.fromkeys(list(extra_ids) + list(seed_map.keys())))
    return ordered[:max_items]


class CircuitBreakerError(RuntimeError):
    """Raised when consecutive network/HTTP errors exceed the safety threshold."""


def enrich_category(
    kind: str,
    ids: Sequence[int],
    base_map: Dict[int, Dict[str, Any]],
    seed_map: Dict[int, Dict[str, Any]],
    parser,
    cache_dir: Path,
    delay: float,
    max_items: int,
    progress: Optional[ProgressReporter] = None,
    step_index: int = 1,
    total_steps: int = 1,
    timeout: float = 8.0,
    retries: int = 1,
    max_consecutive_errors: int = 5,
    opener: Optional[urllib.request.OpenerDirector] = None,
    locale: str = "deDE",
) -> Dict[int, Dict[str, Any]]:
    reporter = progress or ProgressReporter()
    merged: Dict[int, Dict[str, Any]] = {k: dict(v) for k, v in base_map.items()}
    target_ids = list(dict.fromkeys(ids))[:max_items] if ids else build_target_ids(seed_map, [], max_items)
    total = len(target_ids)
    step_label = f"[WH {step_index}/{total_steps} {kind}]"
    locale_id = WOWHEAD_LOCALE_IDS.get(locale, 0)

    cached_flags = [(cache_dir / f"{kind}_{eid}_{locale_id}.json").exists() for eid in target_ids]
    remaining_uncached = sum(1 for is_cached in cached_flags if not is_cached)
    pre_cached = total - remaining_uncached

    reporter.log(
        f"{step_label} Enriching {total} {kind}s via Wowhead "
        f"({pre_cached} cached, {remaining_uncached} live)..."
    )

    live_hits = 0
    cache_hits = 0
    misses = 0
    consecutive_errors = 0
    live_attempts = 0
    live_elapsed = 0.0
    cat_start = time.monotonic()
    non_tty_interval = max(1, min(10, total // 10 or 1))

    for idx, eid in enumerate(target_ids, start=1):
        was_cached = cached_flags[idx - 1]
        seed_name = str(merged.get(eid, {}).get("name") or f"{kind} #{eid}")

        avg_live_sec = (live_elapsed / live_attempts) if live_attempts > 0 else (max(delay, 0.1) + 0.20)
        est_eta = remaining_uncached * avg_live_sec

        if not was_cached and reporter.is_tty and not reporter.verbose:
            reporter.update(
                step_label=step_label,
                current=idx - 1,
                total=total,
                live_count=live_hits,
                cache_count=cache_hits,
                miss_count=misses,
                eta_seconds=est_eta,
                detail=f"fetching {kind}:{eid} ({seed_name})",
                emit_line=False,
            )

        req_start = time.monotonic()
        data, status = fetch_json_cached_with_status(
            kind,
            eid,
            cache_dir=cache_dir,
            delay=delay,
            timeout=timeout,
            retries=retries,
            warn_fn=reporter.warn,
            opener=opener,
            locale=locale,
        )
        req_elapsed = time.monotonic() - req_start

        if not was_cached:
            remaining_uncached = max(0, remaining_uncached - 1)

        if status == "cache":
            cache_hits += 1
        elif status == "live":
            live_hits += 1
            live_attempts += 1
            live_elapsed += req_elapsed
            consecutive_errors = 0
        elif status == "miss":
            misses += 1
            consecutive_errors = 0
            if not was_cached:
                live_attempts += 1
                live_elapsed += req_elapsed
        else:
            misses += 1
            consecutive_errors += 1
            if not was_cached:
                live_attempts += 1
                live_elapsed += req_elapsed

        resolved_name = seed_name
        if data:
            parsed = parser(data, merged.get(eid))
            if not is_excluded_non_forever_entry(
                kind,
                eid,
                str(parsed.get("name") or ""),
                zone=str(parsed.get("zone") or ""),
                level=parsed.get("lvl") if isinstance(parsed.get("lvl"), int) else None,
                from_classic_fallback=True,
            ):
                merged[eid] = parsed
                resolved_name = str(merged[eid].get("name") or seed_name)
            else:
                status = "filtered"
                resolved_name = f"excluded non-Forever ({parsed.get('name', eid)})"

        avg_live_sec = (live_elapsed / live_attempts) if live_attempts > 0 else (max(delay, 0.1) + 0.20)
        eta_after = remaining_uncached * avg_live_sec
        should_emit = (idx == 1) or (idx == total) or (idx % non_tty_interval == 0)

        reporter.update(
            step_label=step_label,
            current=idx,
            total=total,
            live_count=live_hits,
            cache_count=cache_hits,
            miss_count=misses,
            eta_seconds=eta_after,
            detail=f"{status}: {kind}:{eid} {resolved_name}",
            emit_line=should_emit,
        )

        if max_consecutive_errors > 0 and consecutive_errors >= max_consecutive_errors:
            raise CircuitBreakerError(
                f"Stopped live Wowhead enrichment after {consecutive_errors} consecutive errors "
                f"(last status: {status} on {kind}:{eid})."
            )

    elapsed = time.monotonic() - cat_start
    enriched_total = live_hits + cache_hits
    reporter.finish_inline(
        f"{step_label} Done in {format_duration(elapsed)} -- "
        f"{len(merged):,} total entries ({enriched_total} enriched: "
        f"{live_hits} live, {cache_hits} cached, {misses} missed)"
    )
    return merged


def merge_seed_overlay(
    items: Dict[int, Dict[str, Any]],
    quests: Dict[int, Dict[str, Any]],
    npcs: Dict[int, Dict[str, Any]],
    objects: Dict[int, Dict[str, Any]],
    spells: Dict[int, Dict[str, Any]],
) -> None:
    for target, seed in (
        (items, SEED_ITEMS),
        (quests, SEED_QUESTS),
        (npcs, SEED_NPCS),
        (objects, SEED_OBJECTS),
        (spells, SEED_SPELLS),
    ):
        for eid, sdata in seed.items():
            merged = dict(target.get(eid, {}))
            merged.update(sdata)
            target[eid] = merged


def run_self_test() -> int:
    """Verify strict Warcraft Forever filtering rejects SoD, Classic-Era-only, TBC, WotLK & GM stubs."""
    must_reject = [
        ("spell", 402137, "Engrave Chest - Living Flame", "", None, True),
        ("spell", 430023, "Boon of Blackfathom", "", None, False),
        ("item", 184937, "Chronoboon Displacer", "", None, True),
        ("item", 211449, "Waylaid Supplies: Bronze Bars", "", None, True),
        ("item", 28288, "Abacus of Violent Odds", "Tempest Keep", None, True),
        ("quest", 81721, "Nightmare Incursion: Duskwood", "Duskwood", 50, True),
        ("quest", 10050, "Unrelenting Assault", "Hellfire Peninsula", 60, True),
        ("npc", 215000, "Emerald Warden Quartermaster", "Ashenvale", 60, True),
        ("npc", 19001, "Fel Reaver", "Hellfire Peninsula", 70, True),
        ("object", 181555, "Fel Iron Deposit", "Hellfire Peninsula", None, True),
        ("spell", 349863, "Supercharged Chronoboon Displacer", "", None, True),
    ]
    must_allow = [
        ("item", 19019, "Thunderfury, Blessed Blade of the Windseeker", "Molten Core", None, True),
        ("item", 11815, "Hand of Justice", "Blackrock Depths", None, True),
        ("quest", 7848, "Attunement to the Core", "Blackrock Mountain", 60, True),
        ("npc", 11502, "Ragnaros", "Molten Core", 63, True),
        ("object", 176589, "Black Lotus", "Eastern Plaguelands", None, True),
        ("spell", 21564, "Prayer of Fortitude", "", None, True),
    ]
    failures: List[str] = []
    for kind, eid, name, zone, lvl, fb in must_reject:
        if not is_excluded_non_forever_entry(kind, eid, name, zone=zone, level=lvl, from_classic_fallback=fb):
            failures.append(f"FAILED TO REJECT {kind}:{eid} ({name})")
    for kind, eid, name, zone, lvl, fb in must_allow:
        if is_excluded_non_forever_entry(kind, eid, name, zone=zone, level=lvl, from_classic_fallback=fb):
            failures.append(f"FALSELY REJECTED {kind}:{eid} ({name})")

    if failures:
        for line in failures:
            sys.stderr.write("[SELF-TEST FAIL] " + line + "\n")
        return 1
    print(
        f"[PluribusWowheadDB] Self-test PASSED: {len(must_reject)} Classic-Era/SoD/TBC leaks blocked, "
        f"{len(must_allow)} Warcraft Forever entries accepted (TOC {FOREVER_INTERFACE_TOC}).",
        flush=True,
    )
    return 0


def main(argv: Optional[Sequence[str]] = None) -> int:
    configure_console()

    parser = argparse.ArgumentParser(
        description=(
            "Build the PluribusWowheadDB addon for Warcraft Forever (1.60.1 / TOC 16001) "
            "with strict protection against accidental Classic Era / SoD / TBC data leaks."
        )
    )
    parser.add_argument("--out", type=Path, default=DEFAULT_OUT_DIR, help="Output addon directory (default: tools/PluribusWowheadDB)")
    parser.add_argument("--cache", type=Path, default=DEFAULT_CACHE_DIR, help="Cache directory for downloaded datasets")
    parser.add_argument("--forever-db2-dir", type=Path, default=None, help="Directory with exported Warcraft Forever 1.60.1 DB2 CSVs (ItemSparse.csv, SpellName.csv, QuestV2.csv, Creature.csv, GameObjects.csv)")
    parser.add_argument("--forever-build", type=str, default="", help="Explicit Warcraft Forever 1.60.* build version for wago.tools (e.g. 1.60.1.71139)")
    parser.add_argument("--locale", type=str, default="deDE", choices=["deDE", "enUS"], help="Preferred language for baseline datasets (default: deDE)")
    parser.add_argument("--seed-only", action="store_true", help="Offline mode: build immediately from the curated Warcraft Forever seed only")
    parser.add_argument("--allow-classic-base", action="store_true", help="Opt-in: allow downloading shared 1-60 baseline tables if no 1.60.* DB2 is available (still strictly filters out SoD, Chronoboon, Hardcore & TBC/WotLK)")
    parser.add_argument("--refresh", action="store_true", help="Force re-download of cached datasets")
    parser.add_argument("--wowhead-enrich", action="store_true", help="Opt-in live Wowhead tooltip enrichment (requires --allow-classic-base; filters out SoD/TBC IDs)")
    parser.add_argument("--items", type=str, default="", help="Extra item IDs or ranges to fetch live (requires --allow-classic-base)")
    parser.add_argument("--quests", type=str, default="", help="Extra quest IDs or ranges to fetch live (requires --allow-classic-base)")
    parser.add_argument("--npcs", type=str, default="", help="Extra NPC IDs or ranges to fetch live (requires --allow-classic-base)")
    parser.add_argument("--objects", type=str, default="", help="Extra gathering object IDs or ranges to fetch live (requires --allow-classic-base)")
    parser.add_argument("--spells", type=str, default="", help="Extra spell IDs or ranges to fetch live (requires --allow-classic-base)")
    parser.add_argument("--delay", type=float, default=0.35, help="Polite delay in seconds between live tooltip requests (default: 0.35)")
    parser.add_argument("--timeout", type=float, default=15.0, help="HTTP timeout in seconds (default: 15.0)")
    parser.add_argument("--retries", type=int, default=1, help="Retries per failed tooltip request (default: 1)")
    parser.add_argument("--max-errors", type=int, default=5, help="Abort live enrichment after N consecutive errors (default: 5)")
    parser.add_argument("--max-per-category", type=int, default=200, help="Max IDs per category for --wowhead-enrich")
    parser.add_argument("--ipv4", action="store_true", help="Force IPv4 DNS resolution")
    parser.add_argument("--no-proxy", action="store_true", help="Bypass system/Windows auto-proxy settings")
    parser.add_argument("--skip-preflight", action="store_true", help="Skip preflight check during live tooltip enrichment")
    parser.add_argument("--self-test", action="store_true", help="Run built-in Classic-Era/SoD/TBC exclusion self-test and exit")
    parser.add_argument("--verbose", action="store_true", help="Print a separate progress line for every entity")
    parser.add_argument("--quiet", action="store_true", help="Suppress progress updates and print only the final summary")
    args = parser.parse_args(argv)

    if args.self_test:
        return run_self_test()

    run_start = time.monotonic()
    reporter = ProgressReporter(verbose=args.verbose, quiet=args.quiet)
    reporter.log(f"[PluribusWowheadDB] Builder v{SCRIPT_VERSION} (Warcraft Forever 1.60.1 / TOC {FOREVER_INTERFACE_TOC}) starting...")

    if args.ipv4:
        enable_ipv4_only()
        reporter.log("[PluribusWowheadDB] IPv4-only DNS mode enabled.")

    socket.setdefaulttimeout(args.timeout)
    opener = build_url_opener(no_proxy=args.no_proxy)

    items: Dict[int, Dict[str, Any]] = {}
    quests: Dict[int, Dict[str, Any]] = {}
    npcs: Dict[int, Dict[str, Any]] = {}
    objects: Dict[int, Dict[str, Any]] = {}
    spells: Dict[int, Dict[str, Any]] = {}

    source_mode = "forever-seed"
    interrupted = False
    aborted_reason: Optional[str] = None
    got_bulk = False

    if args.seed_only:
        reporter.log(f"[PluribusWowheadDB] Mode: {source_mode} (offline seed only) | Output: {args.out}")
    else:
        reporter.log(f"[PluribusWowheadDB] Cache: {args.cache} | Output: {args.out} | Locale: {args.locale}")
        try:
            # 1) Local Warcraft Forever 1.60.1 DB2 CSV directory (highest priority, 100% pure Forever)
            if args.forever_db2_dir is not None:
                reporter.log(f"[Forever DB2] Loading local Forever DB2 exports from {args.forever_db2_dir}...")
                items, quests, npcs, objects, spells, got_bulk = build_forever_database_from_local_db2(
                    args.forever_db2_dir, reporter,
                )
                if got_bulk:
                    source_mode = "forever-local-db2"
                else:
                    reporter.warn(f"[Forever DB2] No valid DB2 CSV files found in {args.forever_db2_dir}.")

            # 2) Wago.tools Warcraft Forever 1.60.* live DB2 (NEVER Classic Era 1.15.*)
            if not got_bulk:
                forever_ver = args.forever_build.strip()
                if forever_ver and not forever_ver.startswith(FOREVER_VERSION_PREFIX):
                    reporter.warn(
                        f"[PluribusWowheadDB] Rejected --forever-build '{forever_ver}': "
                        f"only '{FOREVER_VERSION_PREFIX}*' builds are allowed to prevent Classic Era leaks!"
                    )
                    forever_ver = ""
                if not forever_ver:
                    forever_ver = resolve_forever_build(
                        args.cache / "bulk_forever", reporter,
                        timeout=args.timeout, opener=opener, force_refresh=args.refresh,
                    ) or ""
                if forever_ver:
                    reporter.log(f"[Forever Wago] Found Warcraft Forever build {forever_ver}!")
                    items, quests, npcs, objects, spells, got_bulk = build_forever_database_from_wago(
                        forever_ver, args.cache, reporter,
                        timeout=args.timeout, opener=opener, force_refresh=args.refresh,
                    )
                    if got_bulk:
                        source_mode = f"forever-wago-{forever_ver}"

            # 3) Explicit opt-in ONLY for strictly filtered 1-60 baseline (blocks accidental Classic Era pulls!)
            if not got_bulk:
                if args.allow_classic_base:
                    reporter.log(
                        "[PluribusWowheadDB] --allow-classic-base enabled: loading 1-60 baseline with STRICT "
                        "SoD / Chronoboon / Hardcore / TBC / WotLK exclusion filter (no Classic Era SpellName DB2)..."
                    )
                    items, quests, npcs, objects, spells, got_bulk = build_filtered_vanilla_baseline(
                        cache_dir=args.cache,
                        reporter=reporter,
                        timeout=args.timeout,
                        opener=opener,
                        force_refresh=args.refresh,
                        locale=args.locale,
                    )
                    if got_bulk:
                        source_mode = f"forever-filtered-base-{args.locale}"
                    else:
                        aborted_reason = "Filtered baseline mirrors unreachable"
                else:
                    reporter.log(
                        "[PluribusWowheadDB] Strict Forever Guard: No public 1.60.* DB2 mirror found on wago.tools. "
                        "Skipping Classic Era / SoD sources to prevent Classic data leaks!"
                    )
                    reporter.log(
                        "[PluribusWowheadDB] Tipp: Nutze --forever-db2-dir <ordner> für echte 1.60.1 DB2-CSVs "
                        "oder explizit --allow-classic-base für gefilterte 1-60 Basisdaten (ohne SoD/TBC/Chronoboon)."
                    )

            # 4) Optional Wowhead live enrichment (strictly gated behind --allow-classic-base)
            extra_items = parse_id_list(args.items)
            extra_quests = parse_id_list(args.quests)
            extra_npcs = parse_id_list(args.npcs)
            extra_objects = parse_id_list(args.objects)
            extra_spells = parse_id_list(args.spells)
            want_wh = args.wowhead_enrich or any([extra_items, extra_quests, extra_npcs, extra_objects, extra_spells])

            if want_wh and not args.allow_classic_base:
                reporter.warn(
                    "[PluribusWowheadDB] Blocked live Wowhead Classic enrichment because --allow-classic-base was not set "
                    "(prevents Classic Era / SoD tooltips from entering Warcraft Forever DB)."
                )
            elif want_wh:
                plan: List[Tuple[str, List[int], Dict[int, Dict[str, Any]], Dict[int, Dict[str, Any]], Any]] = []
                if args.wowhead_enrich or extra_items:
                    plan.append(("item", [i for i in extra_items if not is_excluded_non_forever_entry("item", i, f"id{i}", from_classic_fallback=True)], items, SEED_ITEMS, parse_item_tooltip))
                if args.wowhead_enrich or extra_quests:
                    plan.append(("quest", [i for i in extra_quests if not is_excluded_non_forever_entry("quest", i, f"id{i}", from_classic_fallback=True)], quests, SEED_QUESTS, parse_quest_tooltip))
                if args.wowhead_enrich or extra_npcs:
                    plan.append(("npc", [i for i in extra_npcs if not is_excluded_non_forever_entry("npc", i, f"id{i}", from_classic_fallback=True)], npcs, SEED_NPCS, parse_npc_tooltip))
                if args.wowhead_enrich or extra_objects:
                    plan.append(("object", [i for i in extra_objects if not is_excluded_non_forever_entry("object", i, f"id{i}", from_classic_fallback=True)], objects, SEED_OBJECTS, parse_object_tooltip))
                if args.wowhead_enrich or extra_spells:
                    plan.append(("spell", [i for i in extra_spells if not is_excluded_non_forever_entry("spell", i, f"id{i}", from_classic_fallback=True)], spells, SEED_SPELLS, parse_spell_tooltip))

                can_fetch_wh = True
                if not args.skip_preflight:
                    reporter.log("[PluribusWowheadDB] Testing Wowhead tooltip connection (nether.wowhead.com)...")
                    ok, detail, probe_sec = preflight_check(
                        cache_dir=args.cache, timeout=min(args.timeout, 8.0), opener=opener, locale=args.locale,
                    )
                    if ok:
                        reporter.log(f"[PluribusWowheadDB] Wowhead OK in {format_duration(probe_sec)}: {detail}")
                    else:
                        can_fetch_wh = False
                        reporter.warn(f"[PluribusWowheadDB] Wowhead tooltip preflight failed ({detail}); skipping live enrichment.")

                if can_fetch_wh:
                    source_mode = f"{source_mode}+wowhead"
                    total_steps = len(plan)
                    for step_idx, (kind, extra_ids, base_map, seed_map, entity_parser) in enumerate(plan, start=1):
                        enriched = enrich_category(
                            kind=kind,
                            ids=extra_ids,
                            base_map=base_map,
                            seed_map=seed_map,
                            parser=entity_parser,
                            cache_dir=args.cache,
                            delay=args.delay,
                            max_items=args.max_per_category,
                            progress=reporter,
                            step_index=step_idx,
                            total_steps=total_steps,
                            timeout=min(args.timeout, 10.0),
                            retries=args.retries,
                            max_consecutive_errors=args.max_errors,
                            opener=opener,
                            locale=args.locale,
                        )
                        if kind == "item":
                            items = enriched
                        elif kind == "quest":
                            quests = enriched
                        elif kind == "npc":
                            npcs = enriched
                        elif kind == "object":
                            objects = enriched
                        elif kind == "spell":
                            spells = enriched
        except CircuitBreakerError as exc:
            aborted_reason = str(exc)
            reporter.warn(f"\n[PluribusWowheadDB] {exc}\n[PluribusWowheadDB] Saving database with all downloaded entries...")
        except KeyboardInterrupt:
            interrupted = True
            reporter.warn(
                "\n[PluribusWowheadDB] Interrupted by user (Ctrl+C). "
                "Downloaded files are cached; writing partial addon files..."
            )

    # Overlay curated Warcraft Forever seed entries so iconic 1-60 raid/attunement entries are always present
    merge_seed_overlay(items, quests, npcs, objects, spells)

    reporter.log(f"[PluribusWowheadDB] Writing Lua addon files to {args.out}...")
    write_addon_files(
        out_dir=args.out,
        items=items,
        quests=quests,
        npcs=npcs,
        objects=objects,
        spells=spells,
        source_mode=source_mode,
        reporter=reporter,
    )

    total = len(items) + len(quests) + len(npcs) + len(objects) + len(spells)
    elapsed_all = time.monotonic() - run_start
    if interrupted:
        status_tag = "Partial build saved"
    elif aborted_reason and not got_bulk:
        status_tag = "Fallback seed build saved"
    else:
        status_tag = "Generated"
    print(
        f"[PluribusWowheadDB] {status_tag} {args.out} ({source_mode}) in {format_duration(elapsed_all)}: "
        f"{len(items):,} items, {len(quests):,} quests, {len(npcs):,} NPCs, "
        f"{len(objects):,} objects, {len(spells):,} spells ({total:,} total).",
        flush=True,
    )
    print(
        f"[PluribusWowheadDB] Next step: copy '{args.out}' into your WoW '_forever_\\Interface\\AddOns\\' directory.",
        flush=True,
    )
    return 130 if interrupted else 0


if __name__ == "__main__":
    raise SystemExit(main())
