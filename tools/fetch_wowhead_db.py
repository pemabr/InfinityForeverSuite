#!/usr/bin/env python3
"""
Pluribus Wowhead Classic Database Fetcher & Addon Builder
=========================================================
Fetches item, quest, NPC, gathering object (herbs/ores/chests), and spell
metadata from Wowhead Classic (https://www.wowhead.com/classic) and compiles
a standalone, zero-dependency World of Warcraft Classic Era / TBC database
addon (`PluribusWowheadDB`) directly consumed by the Pluribus Suite.

Credits & Community Inspiration:
  - Wowhead Classic database & tooltip endpoints
  - Questie, GatherMate2, AtlasLootClassic, idTip, and Forever DB schemas

Usage:
  python3 tools/fetch_wowhead_db.py --seed-only
      Builds PluribusWowheadDB immediately from the curated built-in Classic
      reference seed (offline-safe, zero network calls).

  python3 tools/fetch_wowhead_db.py --all --delay 0.8 --max-per-category 150
      Fetches live data from Wowhead Classic tooltips/pages (with local JSON
      caching in tools/.wowhead_cache/), merges with the curated Classic seed,
      and writes the full PluribusWowheadDB addon.

  python3 tools/fetch_wowhead_db.py --items 19019,17182,19364 --quests 7488,7489
      Fetches specific IDs and updates the generated addon.
"""

from __future__ import annotations

import argparse
import datetime
import html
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

SCRIPT_VERSION = "1.2.1"
SCRIPT_DIR = Path(__file__).resolve().parent
REPO_ROOT = SCRIPT_DIR.parent
DEFAULT_OUT_DIR = SCRIPT_DIR / "PluribusWowheadDB"
DEFAULT_CACHE_DIR = SCRIPT_DIR / ".wowhead_cache"

USER_AGENT = (
    "Mozilla/5.0 (Windows NT 10.0; Win64; x64) "
    "AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36"
)

WOWHEAD_TOOLTIP_URL = "https://nether.wowhead.com/classic/tooltip/{kind}/{entity_id}?dataEnv=4&locale=0"
WOWHEAD_PAGE_URL = "https://www.wowhead.com/classic/{kind}={entity_id}"

# ---------------------------------------------------------------------------
# Curated Classic Era / Forever Seed Dataset
# Ensures PluribusWowheadDB is immediately rich and functional even offline.
# ---------------------------------------------------------------------------

SEED_ITEMS: Dict[int, Dict[str, Any]] = {
    # Legendaries & Iconic Weapons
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
    # Attunement Keys & Essential Consumables / Mats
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
    20475: {"name": "Living Bomb", "school": "Boss Mechanic", "desc": "Baron Geddon — run out of raid before 8s detonation!"},
    18173: {"name": "Burning Adrenaline", "school": "Boss Mechanic", "desc": "Vaelastrasz — instant casts, explodes on death!"},
    23170: {"name": "Brood Affliction: Bronze", "school": "Boss Mechanic", "desc": "Chromaggus — use Hourglass Sand immediately!"},
    28089: {"name": "Polarity Shift", "school": "Boss Mechanic", "desc": "Thaddius — stack with matching +/- polarity!"},
    29204: {"name": "Fungal Creep", "school": "Boss Mechanic", "desc": "Loatheb — +50% Crit, zero threat for 90s"},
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


def render_progress_bar(current: int, total: int, width: int = 22) -> str:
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
        if self.quiet:
            return

        pct = (100.0 * current / total) if total > 0 else 100.0
        bar = render_progress_bar(current, total, width=16)
        eta_txt = format_duration(eta_seconds) if eta_seconds is not None else "--"
        stats = f"L:{live_count} C:{cache_count} M:{miss_count}"
        line = f"{step_label} {bar} {pct:5.1f}% ({current}/{total}) {stats} ETA {eta_txt} | {detail}"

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

    def finish_inline(self, summary: str) -> None:
        if self.quiet:
            return
        self._clear_inline()
        sys.stdout.write(summary + "\n")
        sys.stdout.flush()


# ---------------------------------------------------------------------------
# Polite HTTP Client with Local Disk Cache, Preflight & Fast-Fail Safeguards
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


def _make_request(url: str) -> urllib.request.Request:
    return urllib.request.Request(
        url,
        headers={
            "User-Agent": USER_AGENT,
            "Accept": "application/json, text/plain, */*",
            "Referer": "https://www.wowhead.com/classic/",
        },
    )


def preflight_check(
    cache_dir: Path,
    timeout: float = 6.0,
    opener: Optional[urllib.request.OpenerDirector] = None,
) -> Tuple[bool, str, float]:
    """Quick single-request connectivity check against Wowhead Classic tooltips."""
    t0 = time.monotonic()
    url = WOWHEAD_TOOLTIP_URL.format(kind="item", entity_id=19019)
    req = _make_request(url)
    open_fn = opener.open if opener is not None else urllib.request.urlopen
    try:
        with open_fn(req, timeout=min(timeout, 6.0)) as resp:
            raw = resp.read().decode("utf-8", errors="replace")
            data = json.loads(raw)
            elapsed = time.monotonic() - t0
            if isinstance(data, dict) and data.get("name"):
                cache_dir.mkdir(parents=True, exist_ok=True)
                (cache_dir / "item_19019.json").write_text(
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
) -> Tuple[Optional[Dict[str, Any]], str]:
    """Fetch a Wowhead tooltip JSON payload with local disk caching.

    Returns (data, status) where status is one of:
    'cache', 'live', 'miss', 'blocked', 'error'.
    """
    cache_dir.mkdir(parents=True, exist_ok=True)
    cache_file = cache_dir / f"{kind}_{entity_id}.json"
    if cache_file.exists():
        try:
            cached = json.loads(cache_file.read_text(encoding="utf-8"))
            if isinstance(cached, dict) and cached.get("name"):
                return cached, "cache"
        except Exception:
            pass

    url = WOWHEAD_TOOLTIP_URL.format(kind=kind, entity_id=entity_id)
    req = _make_request(url)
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
    out.setdefault("ilvl", 0)
    out.setdefault("slot", "")
    out.setdefault("class", "")
    out.setdefault("src", "Wowhead Classic")
    return out


def parse_quest_tooltip(data: Dict[str, Any], fallback: Optional[Dict[str, Any]] = None) -> Dict[str, Any]:
    out = dict(fallback or {})
    out["name"] = str(data.get("name") or out.get("name") or "Unknown Quest")
    tooltip = strip_html(str(data.get("tooltip") or ""))
    m_lvl = re.search(r"Level\s+(\d+)", tooltip, re.IGNORECASE)
    if m_lvl:
        out["lvl"] = int(m_lvl.group(1))
    out.setdefault("lvl", 60)
    out.setdefault("min", max(1, out["lvl"] - 5))
    out.setdefault("zone", "Azeroth")
    out.setdefault("side", "Both")
    out.setdefault("giver", "")
    out.setdefault("x", 50)
    out.setdefault("y", 50)
    return out


def parse_npc_tooltip(data: Dict[str, Any], fallback: Optional[Dict[str, Any]] = None) -> Dict[str, Any]:
    out = dict(fallback or {})
    out["name"] = str(data.get("name") or out.get("name") or "Unknown NPC")
    tooltip = strip_html(str(data.get("tooltip") or ""))
    m_lvl = re.search(r"Level\s+(\d+|\?\?)", tooltip, re.IGNORECASE)
    if m_lvl:
        out["lvl"] = 63 if m_lvl.group(1) == "??" else int(m_lvl.group(1))
    out.setdefault("lvl", 60)
    out.setdefault("type", "Humanoid")
    out.setdefault("zone", "Azeroth")
    out.setdefault("boss", out.get("lvl", 60) >= 63)
    return out


def parse_object_tooltip(data: Dict[str, Any], fallback: Optional[Dict[str, Any]] = None) -> Dict[str, Any]:
    out = dict(fallback or {})
    out["name"] = str(data.get("name") or out.get("name") or "Unknown Object")
    tooltip = strip_html(str(data.get("tooltip") or ""))
    m_req = re.search(r"Requires\s+(Herbalism|Mining|Fishing|Lockpicking)\s*\((\d+)\)", tooltip, re.IGNORECASE)
    if m_req:
        out["prof"] = m_req.group(1).title()
        out["skill"] = int(m_req.group(2))
    out.setdefault("prof", "Object")
    out.setdefault("skill", 0)
    out.setdefault("zones", [])
    return out


def parse_spell_tooltip(data: Dict[str, Any], fallback: Optional[Dict[str, Any]] = None) -> Dict[str, Any]:
    out = dict(fallback or {})
    out["name"] = str(data.get("name") or out.get("name") or "Unknown Spell")
    if data.get("icon"):
        out["icon"] = str(data["icon"])
    tooltip = strip_html(str(data.get("tooltip") or ""))
    if tooltip and not out.get("desc"):
        out["desc"] = tooltip[:160]
    out.setdefault("school", "Spell")
    out.setdefault("desc", "")
    return out


# ---------------------------------------------------------------------------
# Safe Lua 5.1 Serializer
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
        return "{ " + ", ".join(to_lua_value(v) for v in val) + " }"
    if isinstance(val, dict):
        parts = []
        for k in sorted(val.keys()):
            v = val[k]
            if isinstance(k, str) and re.match(r"^[A-Za-z_][A-Za-z0-9_]*$", k):
                parts.append(f"{k} = {to_lua_value(v)}")
            else:
                parts.append(f"[{to_lua_value(k)}] = {to_lua_value(v)}")
        return "{ " + ", ".join(parts) + " }"
    return f'"{lua_escape(str(val))}"'


def write_lua_table_file(path: Path, table_name: str, entries: Dict[int, Dict[str, Any]], header_note: str) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    lines: List[str] = [
        f"-- PluribusWowheadDB :: {header_note}",
        "-- Auto-generated by tools/fetch_wowhead_db.py — DO NOT hand-edit; re-run script to refresh.",
        "local DB = _G.PluribusWowheadDB",
        "if not DB then return end",
        f"DB.{table_name} = {{",
    ]
    for eid in sorted(entries.keys()):
        lines.append(f"    [{eid}] = {to_lua_value(entries[eid])},")
    lines.append("}")
    lines.append("")
    path.write_text("\n".join(lines), encoding="utf-8")


def write_addon_files(
    out_dir: Path,
    items: Dict[int, Dict[str, Any]],
    quests: Dict[int, Dict[str, Any]],
    npcs: Dict[int, Dict[str, Any]],
    objects: Dict[int, Dict[str, Any]],
    spells: Dict[int, Dict[str, Any]],
    source_mode: str,
) -> None:
    out_dir.mkdir(parents=True, exist_ok=True)
    data_dir = out_dir / "Data"
    data_dir.mkdir(parents=True, exist_ok=True)

    generated_iso = datetime.datetime.now(datetime.timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")

    toc_content = "\n".join([
        "## Interface: 11508, 11507, 11506, 11505, 20505",
        "## Title: |cff00ccffPluribus|r |cffffd100WowheadDB|r",
        "## Notes: Standalone Classic Era & Forever Wowhead Database for the Pluribus Suite (Items, Quests, NPCs, Gathering Nodes, Spells). Generated by tools/fetch_wowhead_db.py.",
        "## Author: Pluribus Community (Data: Wowhead Classic)",
        "## Version: 1.0.0",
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
        "-- PluribusWowheadDB :: Standalone Database Addon for Pluribus Suite",
        "-- Generated by tools/fetch_wowhead_db.py",
        "-- Credits & Community Inspiration: Wowhead Classic, Questie, GatherMate2, idTip",
        "-- ============================================================================",
        "local DB = {",
        '    version = "1.0.0",',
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
        "function DB:FindByName(kind, query)",
        "    local bucket = (kind == 'item' and self.Items)",
        "        or (kind == 'quest' and self.Quests)",
        "        or (kind == 'npc' and self.NPCs)",
        "        or (kind == 'object' and self.Objects)",
        "        or (kind == 'spell' and self.Spells)",
        "    if not bucket or not query or query == '' then return {} end",
        "    local needle = string.lower(tostring(query))",
        "    local hits = {}",
        "    for id, entry in pairs(bucket) do",
        "        if entry and entry.name and string.find(string.lower(entry.name), needle, 1, true) then",
        "            hits[#hits + 1] = { id = id, data = entry }",
        "        end",
        "    end",
        "    return hits",
        "end",
        "",
    ])
    (out_dir / "Init.lua").write_text(init_content, encoding="utf-8")

    write_lua_table_file(data_dir / "Items.lua", "Items", items, f"Classic Items ({len(items)})")
    write_lua_table_file(data_dir / "Quests.lua", "Quests", quests, f"Classic Quests ({len(quests)})")
    write_lua_table_file(data_dir / "NPCs.lua", "NPCs", npcs, f"Classic NPCs & Bosses ({len(npcs)})")
    write_lua_table_file(data_dir / "Objects.lua", "Objects", objects, f"Gathering Nodes & Objects ({len(objects)})")
    write_lua_table_file(data_dir / "Spells.lua", "Spells", spells, f"World Buffs, Flasks & Boss Mechanics ({len(spells)})")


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
                if hi >= lo and (hi - lo) <= 500:
                    ids.extend(range(lo, hi + 1))
        elif part.isdigit():
            ids.append(int(part))
    return ids


def build_target_ids(
    seed_map: Dict[int, Dict[str, Any]],
    extra_ids: Sequence[int],
    max_items: int,
) -> List[int]:
    return list(dict.fromkeys(list(seed_map.keys()) + list(extra_ids)))[:max_items]


class CircuitBreakerError(RuntimeError):
    """Raised when consecutive network/HTTP errors exceed the safety threshold."""


def enrich_category(
    kind: str,
    ids: Sequence[int],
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
) -> Dict[int, Dict[str, Any]]:
    reporter = progress or ProgressReporter()
    merged: Dict[int, Dict[str, Any]] = {k: dict(v) for k, v in seed_map.items()}
    target_ids = build_target_ids(seed_map, ids, max_items)
    total = len(target_ids)
    step_label = f"[{step_index}/{total_steps} {kind}]"

    cached_flags = [(cache_dir / f"{kind}_{eid}.json").exists() for eid in target_ids]
    remaining_uncached = sum(1 for is_cached in cached_flags if not is_cached)
    pre_cached = total - remaining_uncached

    reporter.log(
        f"{step_label} Starting {total} {kind}s "
        f"({pre_cached} cached, {remaining_uncached} to fetch live)..."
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

        # Show what is currently being fetched right away so live delays never look frozen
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
            merged[eid] = parser(data, merged.get(eid))
            resolved_name = str(merged[eid].get("name") or seed_name)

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
                f"Stopped live fetch after {consecutive_errors} consecutive errors "
                f"(last status: {status} on {kind}:{eid})."
            )

    elapsed = time.monotonic() - cat_start
    enriched_total = live_hits + cache_hits
    reporter.finish_inline(
        f"{step_label} Done in {format_duration(elapsed)} -- "
        f"{len(merged)} total entries ({enriched_total} enriched: "
        f"{live_hits} live, {cache_hits} cached, {misses} missed)"
    )
    return merged


def main(argv: Optional[Sequence[str]] = None) -> int:
    configure_console()

    parser = argparse.ArgumentParser(
        description="Fetch Wowhead Classic data and build the PluribusWowheadDB WoW addon."
    )
    parser.add_argument("--out", type=Path, default=DEFAULT_OUT_DIR, help="Output addon directory (default: tools/PluribusWowheadDB)")
    parser.add_argument("--cache", type=Path, default=DEFAULT_CACHE_DIR, help="Cache directory for Wowhead JSON responses")
    parser.add_argument("--delay", type=float, default=0.35, help="Polite delay in seconds between live HTTP requests (default: 0.35)")
    parser.add_argument("--timeout", type=float, default=8.0, help="Per-request HTTP timeout in seconds (default: 8.0)")
    parser.add_argument("--retries", type=int, default=1, help="Retries per failed request (default: 1)")
    parser.add_argument("--max-errors", type=int, default=5, help="Abort live fetch after N consecutive errors (default: 5, 0 to disable)")
    parser.add_argument("--max-per-category", type=int, default=200, help="Max IDs to fetch live per category")
    parser.add_argument("--seed-only", action="store_true", help="Skip live HTTP requests and build directly from the curated Classic seed")
    parser.add_argument("--all", action="store_true", help="Live-fetch all categories (items, quests, npcs, objects, spells)")
    parser.add_argument("--items", type=str, default="", help="Extra item IDs or ranges (e.g. 19019,17182,19340-19380)")
    parser.add_argument("--quests", type=str, default="", help="Extra quest IDs or ranges")
    parser.add_argument("--npcs", type=str, default="", help="Extra NPC IDs or ranges")
    parser.add_argument("--objects", type=str, default="", help="Extra gathering object IDs or ranges")
    parser.add_argument("--spells", type=str, default="", help="Extra spell IDs or ranges")
    parser.add_argument("--ipv4", action="store_true", help="Force IPv4 DNS resolution (fixes broken IPv6 stalls on some ISPs)")
    parser.add_argument("--no-proxy", action="store_true", help="Bypass system/Windows auto-proxy settings")
    parser.add_argument("--skip-preflight", action="store_true", help="Skip initial Wowhead connectivity test")
    parser.add_argument("--verbose", action="store_true", help="Print a separate progress line for every entity")
    parser.add_argument("--quiet", action="store_true", help="Suppress progress updates and print only the final summary")
    args = parser.parse_args(argv)

    run_start = time.monotonic()
    reporter = ProgressReporter(verbose=args.verbose, quiet=args.quiet)
    reporter.log(f"[PluribusWowheadDB] Builder v{SCRIPT_VERSION} starting...")

    if args.ipv4:
        enable_ipv4_only()
        reporter.log("[PluribusWowheadDB] IPv4-only DNS mode enabled.")

    socket.setdefaulttimeout(args.timeout)
    opener = build_url_opener(no_proxy=args.no_proxy)

    items = {k: dict(v) for k, v in SEED_ITEMS.items()}
    quests = {k: dict(v) for k, v in SEED_QUESTS.items()}
    npcs = {k: dict(v) for k, v in SEED_NPCS.items()}
    objects = {k: dict(v) for k, v in SEED_OBJECTS.items()}
    spells = {k: dict(v) for k, v in SEED_SPELLS.items()}

    source_mode = "seed-classic"
    interrupted = False
    aborted_reason: Optional[str] = None

    if not args.seed_only:
        do_items = args.all or bool(args.items)
        do_quests = args.all or bool(args.quests)
        do_npcs = args.all or bool(args.npcs)
        do_objects = args.all or bool(args.objects)
        do_spells = args.all or bool(args.spells)
        if not any([do_items, do_quests, do_npcs, do_objects, do_spells]):
            do_items = do_quests = do_npcs = do_objects = do_spells = True

        source_mode = "wowhead-live+seed"
        plan: List[Tuple[str, List[int], Dict[int, Dict[str, Any]], Any]] = []
        if do_items:
            plan.append(("item", parse_id_list(args.items), items, parse_item_tooltip))
        if do_quests:
            plan.append(("quest", parse_id_list(args.quests), quests, parse_quest_tooltip))
        if do_npcs:
            plan.append(("npc", parse_id_list(args.npcs), npcs, parse_npc_tooltip))
        if do_objects:
            plan.append(("object", parse_id_list(args.objects), objects, parse_object_tooltip))
        if do_spells:
            plan.append(("spell", parse_id_list(args.spells), spells, parse_spell_tooltip))

        planned_total = sum(
            len(build_target_ids(seed_map, extra_ids, args.max_per_category))
            for _, extra_ids, seed_map, _ in plan
        )
        planned_cached = sum(
            1
            for kind, extra_ids, seed_map, _ in plan
            for eid in build_target_ids(seed_map, extra_ids, args.max_per_category)
            if (args.cache / f"{kind}_{eid}.json").exists()
        )
        planned_live = planned_total - planned_cached
        est_total_sec = planned_live * (max(args.delay, 0.1) + 0.20)

        reporter.log(
            f"[PluribusWowheadDB] Mode: {source_mode} | Categories: {', '.join(k for k, _, _, _ in plan)}"
        )
        reporter.log(
            f"[PluribusWowheadDB] Planned: {planned_total} IDs "
            f"({planned_cached} cached, {planned_live} live @ {args.delay:.2f}s delay, "
            f"timeout {args.timeout:.0f}s, est. ~{format_duration(est_total_sec)})"
        )
        reporter.log(f"[PluribusWowheadDB] Cache: {args.cache} | Output: {args.out}")

        can_fetch_live = True
        if planned_live > 0 and not args.skip_preflight:
            reporter.log("[PluribusWowheadDB] Testing connection to Wowhead (nether.wowhead.com)...")
            ok, detail, probe_sec = preflight_check(
                cache_dir=args.cache,
                timeout=args.timeout,
                opener=opener,
            )
            if ok:
                reporter.log(f"[PluribusWowheadDB] Connection OK in {format_duration(probe_sec)}: {detail}")
            else:
                can_fetch_live = False
                aborted_reason = f"Wowhead unreachable ({detail})"
                source_mode = "seed-classic"
                reporter.warn(
                    f"[PluribusWowheadDB] Preflight check failed in {format_duration(probe_sec)}: {detail}\n"
                    "[PluribusWowheadDB] Hint: try --ipv4 --no-proxy if your network stalls on IPv6/proxy, "
                    "or use --seed-only for instant offline build.\n"
                    "[PluribusWowheadDB] Falling back to curated Classic seed dataset..."
                )

        if can_fetch_live:
            total_steps = len(plan)
            try:
                for step_idx, (kind, extra_ids, seed_map, entity_parser) in enumerate(plan, start=1):
                    enriched = enrich_category(
                        kind=kind,
                        ids=extra_ids,
                        seed_map=seed_map,
                        parser=entity_parser,
                        cache_dir=args.cache,
                        delay=args.delay,
                        max_items=args.max_per_category,
                        progress=reporter,
                        step_index=step_idx,
                        total_steps=total_steps,
                        timeout=args.timeout,
                        retries=args.retries,
                        max_consecutive_errors=args.max_errors,
                        opener=opener,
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
                reporter.warn(
                    f"\n[PluribusWowheadDB] {exc}\n"
                    "[PluribusWowheadDB] Saving addon with seed + already-fetched data..."
                )
            except KeyboardInterrupt:
                interrupted = True
                reporter.warn(
                    "\n[PluribusWowheadDB] Interrupted by user (Ctrl+C). "
                    "Fetched responses are saved in cache; writing partial addon files..."
                )
    else:
        reporter.log(f"[PluribusWowheadDB] Mode: {source_mode} (offline seed only) | Output: {args.out}")

    reporter.log(f"[PluribusWowheadDB] Writing addon files to {args.out}...")
    write_addon_files(
        out_dir=args.out,
        items=items,
        quests=quests,
        npcs=npcs,
        objects=objects,
        spells=spells,
        source_mode=source_mode,
    )

    total = len(items) + len(quests) + len(npcs) + len(objects) + len(spells)
    elapsed_all = time.monotonic() - run_start
    if interrupted:
        status_tag = "Partial build saved"
    elif aborted_reason:
        status_tag = "Fallback build saved"
    else:
        status_tag = "Generated"
    print(
        f"[PluribusWowheadDB] {status_tag} {args.out} ({source_mode}) in {format_duration(elapsed_all)}: "
        f"{len(items)} items, {len(quests)} quests, {len(npcs)} NPCs, "
        f"{len(objects)} objects, {len(spells)} spells ({total} total).",
        flush=True,
    )
    print(
        f"[PluribusWowheadDB] Next step: copy the folder '{args.out}' into your WoW 'Interface\\AddOns\\' directory.",
        flush=True,
    )
    return 130 if interrupted else 0


if __name__ == "__main__":
    raise SystemExit(main())
