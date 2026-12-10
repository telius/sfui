#!/usr/bin/env python3
"""
SFUI Recipe & Source Synchronizer (Camelot / Classic Forever)
Automates pulling recipe spells, items, reagents, skill brackets, and source locations
(trainers, vendors, drops, quests) from Wowhead Forever endpoints:
  - https://www.wowhead.com/forever/spells/professions/
  - https://www.wowhead.com/forever/spells/secondary-skills/
  - https://www.wowhead.com/forever/items/recipes/
  - https://www.wowhead.com/forever/npc=

Outputs:
  - data/recipes_wowhead.json (raw intermediate scrape cache)
  - data/recipes_npcs.json (NPC mapID and coordinate cache)
  - data/recipes_camelot.lua (authoritative Lua database for SFUI on Camelot)

Usage:
    python3 scripts/sync-recipes.py [--refresh] [--professions cooking,alchemy] [--dry-run] [--check] [--verbose]
"""

import argparse
import json
import os
import re
import subprocess
import sys
import time
from concurrent.futures import ThreadPoolExecutor

from sync_core import (
    DATA_DIR,
    REPO_ROOT,
    extract_listview_data,
    fetch_npc_tooltip_nether,
    fetch_url,
    fetch_wago_db2_csv,
    fetch_wowsims_forever_db,
    fetch_zone_tooltip_nether,
    load_forever_zones,
    parse_relaxed_json,
)

CACHE_FILE = os.path.join(DATA_DIR, "recipes_wowhead.json")
NPC_CACHE_FILE = os.path.join(DATA_DIR, "recipes_npcs.json")
ZONE_CACHE_FILE = os.path.join(DATA_DIR, "recipes_zones.json")
REP_CACHE_FILE = os.path.join(DATA_DIR, "recipes_rep_cache.json")
LUA_TARGET = os.path.join(REPO_ROOT, "sfui_camelot_data", "data", "recipes_camelot.lua")

PROFESSIONS = {
    "cooking":        { "skillID": 185, "type": "secondary", "name": "Cooking" },
    "first-aid":      { "skillID": 129, "type": "secondary", "name": "First Aid" },
    "alchemy":        { "skillID": 171, "type": "primary",   "name": "Alchemy" },
    "blacksmithing":  { "skillID": 164, "type": "primary",   "name": "Blacksmithing" },
    "enchanting":     { "skillID": 333, "type": "primary",   "name": "Enchanting" },
    "engineering":    { "skillID": 202, "type": "primary",   "name": "Engineering" },
    "leatherworking": { "skillID": 165, "type": "primary",   "name": "Leatherworking" },
    "tailoring":      { "skillID": 197, "type": "primary",   "name": "Tailoring" },
}

SOURCE_TYPES = {
    1: "craft",
    2: "drop",
    3: "pvp",
    4: "quest",
    5: "vendor",
    6: "trainer",
    16: "event",
    21: "discovery",
}

MANUAL_ALIASES = {
    "mithrilheadtrout": "mithrilheadedtrout",
    "elixirofdetectlesserinvisibility": "draughtofdetectlesserinvisibility",
    "greaterdreamlesssleep": "greaterdreamlesssleeppotion",
    "clusterlauncher": "fireworkclusterlauncher",
    "gnomishalarmobot": "alarmobot",
    "enchantbracerhealing": "enchantbracerhealingpower",
}

EVENT_MAP = {
    # Feast of Winter Veil
    21143: "winter_veil",     # Gingerbread Cookie
    21144: "winter_veil",     # Egg Nog
    21913: "winter_veil",     # Edge of Winter
    21931: "winter_veil",     # Enchant Weapon - Winter's Might
    21940: "winter_veil",     # Snowmaster 9000
    21943: "winter_veil",     # Gloves of the Greatfather
    21945: "winter_veil",     # Green Holiday Shirt
    44950: "winter_veil",     # Green Winter Clothes
    44953: "winter_veil",     # Winter Boots
    44958: "winter_veil",     # Red Winter Clothes

    # Lunar Festival
    23066: "lunar_festival",  # Red Firework
    23067: "lunar_festival",  # Blue Firework
    23068: "lunar_festival",  # Green Firework
    23507: "lunar_festival",  # Snake Burst Firework
    26403: "lunar_festival",  # Festival Dress
    26407: "lunar_festival",  # Festival Suit
    26416: "lunar_festival",  # Small Blue Rocket
    26417: "lunar_festival",  # Small Green Rocket
    26418: "lunar_festival",  # Small Red Rocket
    26420: "lunar_festival",  # Large Blue Rocket
    26421: "lunar_festival",  # Large Green Rocket
    26422: "lunar_festival",  # Large Red Rocket
    26423: "lunar_festival",  # Blue Rocket Cluster
    26424: "lunar_festival",  # Green Rocket Cluster
    26425: "lunar_festival",  # Red Rocket Cluster
    26426: "lunar_festival",  # Large Blue Rocket Cluster
    26427: "lunar_festival",  # Large Green Rocket Cluster
    26428: "lunar_festival",  # Large Red Rocket Cluster
    26442: "lunar_festival",  # Firework Launcher
    26443: "lunar_festival",  # Firework Cluster Launcher

    # Midsummer Fire Festival
    29699: "midsummer",       # Toasted Smorcs
    29700: "midsummer",       # Midsummer Sausage
    29701: "midsummer",       # Fire-Toasted Bun
    29702: "midsummer",       # Elderberry Pie
    23083: "midsummer",       # Captured Flame
    23412: "midsummer",       # Brazier of Dancing Flames

    # Darkmoon Faire
    23403: "darkmoon_faire",  # Frog Illusions
    24718: "darkmoon_faire",  # Darkmoon Storage Box
    24719: "darkmoon_faire",  # Greater Darkmoon Storage Box

    # Stranglethorn Fishing Extravaganza
    25958: "fishing_extravaganza", # Arcanite Fishing Pole
    25959: "fishing_extravaganza", # Hook of the Master Angler
    25960: "fishing_extravaganza", # Nat Pagle's Extreme Angler FC-5000
    25961: "fishing_extravaganza", # High-test Fishing Line / Boots

    # Harvest Festival
    21746: "harvest_festival", # Harvest Bread
    21747: "harvest_festival", # Harvest Nectar
    21748: "harvest_festival", # Harvest Boar
}

SPECIALIZATION_RECIPES = {
    # Engineering: Goblin Engineering
    12715: "goblin engineering",
    12716: "goblin engineering",
    12717: "goblin engineering",
    12718: "goblin engineering",
    12754: "goblin engineering",
    12755: "goblin engineering",
    12758: "goblin engineering",
    12759: "goblin engineering",
    12760: "goblin engineering",
    12761: "goblin engineering",
    12762: "goblin engineering",
    12763: "goblin engineering",
    23077: "goblin engineering",
    23078: "goblin engineering",
    23079: "goblin engineering",
    23080: "goblin engineering",
    23081: "goblin engineering",

    # Engineering: Gnomish Engineering
    12719: "gnomish engineering",
    12720: "gnomish engineering",
    12722: "gnomish engineering",
    12723: "gnomish engineering",
    12724: "gnomish engineering",
    12725: "gnomish engineering",
    12726: "gnomish engineering",
    12727: "gnomish engineering",
    12728: "gnomish engineering",
    12729: "gnomish engineering",
    12730: "gnomish engineering",
    12756: "gnomish engineering",
    12757: "gnomish engineering",
    23070: "gnomish engineering",
    23071: "gnomish engineering",
    23074: "gnomish engineering",
    23075: "gnomish engineering",
    23076: "gnomish engineering",
    1266939: "gnomish engineering",

    # Blacksmithing: Armorsmith
    16648: "armorsmith",  # Radiant Breastplate
    16654: "armorsmith",  # Radiant Gloves
    16656: "armorsmith",  # Radiant Boots
    16659: "armorsmith",  # Radiant Circlet
    16660: "armorsmith",  # Dawnbringer Shoulders
    20874: "armorsmith",  # Dark Iron Bracers
    20876: "armorsmith",  # Dark Iron Leggings
    23636: "armorsmith",  # Dark Iron Helm
    23637: "armorsmith",  # Dark Iron Gauntlets
    24399: "armorsmith",  # Dark Iron Boots
    28461: "armorsmith",  # Ironvine Breastplate
    28462: "armorsmith",  # Ironvine Gloves
    28463: "armorsmith",  # Ironvine Belt

    # Blacksmithing: Weaponsmith
    10015: "weaponsmith", # Truesilver Champion
    15292: "weaponsmith", # Dark Iron Pulverizer
    16970: "weaponsmith", # Dawn's Edge
    16978: "weaponsmith", # Blazing Rapier
    16983: "weaponsmith", # Serenity
    16984: "weaponsmith", # Volcanic Hammer
    20890: "weaponsmith", # Dark Iron Reaver
    20897: "weaponsmith", # Dark Iron Destroyer
    21161: "weaponsmith", # Sulfuron Hammer
    23653: "weaponsmith", # Nightfall

    # Blacksmithing: Master Swordsmith
    16990: "master swordsmith", # Corruption
    16991: "master swordsmith", # Dark Iron Sunderer
    23626: "master swordsmith", # Blackguard

    # Blacksmithing: Master Axesmith
    17006: "master axesmith",   # Annihilator
    17007: "master axesmith",   # Dark Iron Destroyer

    # Blacksmithing: Master Hammersmith
    17013: "master hammersmith", # Hammer of the Titans
    17014: "master hammersmith", # Masterwork Stormhammer

    # Leatherworking: Dragonscale Leatherworking
    10619: "dragonscale leatherworking",  # Dragonscale Gauntlets
    10650: "dragonscale leatherworking",  # Dragonscale Breastplate
    19050: "dragonscale leatherworking",  # Green Dragonscale Breastplate
    19054: "dragonscale leatherworking",  # Red Dragonscale Breastplate
    19057: "dragonscale leatherworking",  # Blue Dragonscale Breastplate
    19059: "dragonscale leatherworking",  # Black Dragonscale Breastplate
    19060: "dragonscale leatherworking",  # Black Dragonscale Shoulders
    24655: "dragonscale leatherworking",  # Green Dragonscale Gauntlets
    24703: "dragonscale leatherworking",  # Dreamscale Breastplate
    28222: "dragonscale leatherworking",  # Icy Scale Breastplate
    28223: "dragonscale leatherworking",  # Icy Scale Gauntlets
    28224: "dragonscale leatherworking",  # Icy Scale Bracers

    # Leatherworking: Elemental Leatherworking
    10630: "elemental leatherworking",  # Gauntlets of the Sea
    10632: "elemental leatherworking",  # Helm of Fire
    19052: "elemental leatherworking",  # Living Breastplate
    19055: "elemental leatherworking",  # Volcanic Leggings
    19058: "elemental leatherworking",  # Stormshroud Armor
    19062: "elemental leatherworking",  # Stormshroud Shoulders
    19063: "elemental leatherworking",  # Stormshroud Gloves
    19064: "elemental leatherworking",  # Volcanic Breastplate
    19065: "elemental leatherworking",  # Volcanic Shoulders
    24654: "elemental leatherworking",  # Living Leggings
    28219: "elemental leatherworking",  # Polar Tunic
    28220: "elemental leatherworking",  # Polar Gloves
    28221: "elemental leatherworking",  # Polar Bracers

    # Leatherworking: Tribal Leatherworking
    10621: "tribal leatherworking",  # Wolfshead Helm
    10647: "tribal leatherworking",  # Feathered Breastplate
    19051: "tribal leatherworking",  # Chitinous Vest
    19066: "tribal leatherworking",  # Frostsaber Boots
    19068: "tribal leatherworking",  # Warbear Harness
    19074: "tribal leatherworking",  # Frostsaber Leggings
    19080: "tribal leatherworking",  # Warbear Woolies
    19084: "tribal leatherworking",  # Devilsaur Gauntlets
    19086: "tribal leatherworking",  # Ironfeather Breastplate
    19087: "tribal leatherworking",  # Frostsaber Gloves
    19097: "tribal leatherworking",  # Devilsaur Leggings
    19104: "tribal leatherworking",  # Frostsaber Tunic
    23703: "tribal leatherworking",  # Might of the Timbermaw
    23704: "tribal leatherworking",  # Timbermaw Brawlers
    24355: "tribal leatherworking",  # Primal Batskin Jerkin
    24356: "tribal leatherworking",  # Primal Batskin Bracers
    24357: "tribal leatherworking",  # Primal Batskin Gloves
    28472: "tribal leatherworking",  # Bramblewood Helm
    28473: "tribal leatherworking",  # Bramblewood Boots
    28474: "tribal leatherworking",  # Bramblewood Belt
}

# Starter recipes learned automatically upon learning the profession (minSkill = 0)
# In Forever, Blizzard set colors[0] = 0 on these, causing Wowhead's JS to set learnedat to colors[1] (yellow).
STARTER_RECIPES = {
    818, 2538, 2540, 8604,                        # Cooking: Basic Campfire, Charred Wolf Meat, Roasted Boar Meat, Herb Baked Egg
    3275,                                         # First Aid: Linen Bandage
    7183, 1245246, 1245250,                       # Alchemy: Elixir of Minor Defense, Minor Arcane Elixir, Elixir of Minor Force
    2660, 2663, 3115, 12260, 1245287,             # Blacksmithing: Rough Sharpening Stone, Copper Bracers, Rough Weightstone, Rough Copper Vest, Copper Rod
    7418, 7421, 1245320, 1245321,                 # Enchanting: Enchant Bracer - Inferior Stamina, Runed Copper Rod, Dust to Motes, Novice's Practice Wand
    3918, 3919, 3920,                             # Engineering: Rough Blasting Powder, Rough Dynamite, Crafted Light Shot
    2149, 2152, 2881, 7126, 9058, 9059,           # Leatherworking: Handstitched Leather Boots/Vest/Cloak/Bracers, Light Armor Kit, Light Leather
    2387, 2963, 3915, 12044,                      # Tailoring: Linen Cloak, Bolt of Linen Cloth, Brown Linen Shirt, Simple Linen Pants
}

# Non-item trainer/quest/reputation recipes where Wowhead's colors[0] == 0 inflated learnedat to the yellow threshold
NON_ITEM_SKILL_OVERRIDES = {
    11452:   210,  # Restorative Potion (quest: Badlands Reagent Run II)
    24266:   300,  # Gurubashi Mojo Madness (Edge of Madness tablet in Zul'Gurub)
    1244645: 55,   # Lesser Discolored Healing Potion
    1244646: 110,  # Discolored Healing Potion
    1244647: 155,  # Greater Discolored Healing Potion
    1244648: 215,  # Superior Discolored Healing Potion
    9957:    205,  # Orcish War Leggings (quest: The Old Ways, lowered from 230 in Forever)
    9972:    215,  # Ornate Mithril Breastplate (quest, lowered from 240 in Forever)
    9979:    220,  # Ornate Mithril Boots (quest, lowered from 245 in Forever)
    9980:    220,  # Ornate Mithril Helm (quest, lowered from 245 in Forever)
    13028:   175,  # Goldthorn Tea (Henry Stern in Razorfen Downs)
    24801:   285,  # Smoked Desert Dumplings (quest: Sharing the Knowledge)
    12716:   205,  # Goblin Mortar
    23486:   260,  # Dimensional Ripper - Everlook
    23489:   260,  # Ultrasafe Transporter - Gadgetzan
    26011:   250,  # Tranquil Mechanical Yeti
    10619:   200,  # Dragonscale Gauntlets (trainer, lowered from 225 in Forever)
    10621:   200,  # Wolfshead Helm (trainer, lowered from 225 in Forever)
    10630:   205,  # Gauntlets of the Sea (trainer, lowered from 230 in Forever)
    10632:   225,  # Helm of Fire (trainer, lowered from 250 in Forever)
    10647:   225,  # Feathered Breastplate (trainer, lowered from 250 in Forever)
    10650:   230,  # Dragonscale Breastplate (trainer, lowered from 255 in Forever)
    24655:   255,  # Green Dragonscale Gauntlets (trainer, lowered from 280 in Forever)
    19093:   300,  # Onyxia Scale Cloak
    22813:   275,  # Gordok Ogre Suit (Tailoring)
    22815:   275,  # Gordok Ogre Suit (Leatherworking)
    24703:   300,  # Dreamscale Breastplate
    24846:   300,  # Spitfire Bracers
    24847:   300,  # Spitfire Gauntlets
    24848:   300,  # Spitfire Breastplate
    24849:   300,  # Sandstalker Bracers
    24850:   300,  # Sandstalker Gauntlets
    24851:   300,  # Sandstalker Breastplate
    28219:   300,  # Polar Tunic
    28220:   300,  # Polar Gloves
    28221:   300,  # Polar Bracers
    28222:   300,  # Icy Scale Breastplate
    28223:   300,  # Icy Scale Gauntlets
    28224:   300,  # Icy Scale Bracers
    28472:   300,  # Bramblewood Helm
    28473:   300,  # Bramblewood Boots
    28474:   300,  # Bramblewood Belt
    19435:   265,  # Mooncloth Boots (Sacred Cloth quest after Mooncloth 230)
}

# Unused / NYI / Beta DBC spells with no trainer cost, no recipe item, and no source
IGNORED_SPELLS = {
    2365,     # Draught of Tongues (removed Alpha/Beta spell)
    26086,    # Felcloth Bag (unused duplicate of Core Felcloth Bag 26087)
    1217189,  # Enchant Bracer - Spell Power (unused duplicate)
    1229737,  # Basic Campfire (unused duplicate of 818)
    1255241,  # Cleansing Stew (quest dummy spell learnedat=9999)
}

REPUTATION_RECIPES = {
    # Thorium Brotherhood (Lokhtos Darkbargainer, BRD Grim Guzzler, npc 12944)
    # Friendly
    20872: { "faction": "thorium brotherhood", "standing": "friendly", "tokens": "dark iron ore x10" }, # fiery chain girdle
    20874: { "faction": "thorium brotherhood", "standing": "friendly", "tokens": "dark iron ore x15" }, # dark iron bracers
    20854: { "faction": "thorium brotherhood", "standing": "friendly", "tokens": "dark iron ore x10" }, # molten helm
    20849: { "faction": "thorium brotherhood", "standing": "friendly", "tokens": "dark iron ore x10" }, # flarecore gloves
    20853: { "faction": "thorium brotherhood", "standing": "friendly", "tokens": "dark iron ore x10" }, # corehound boots
    # Honored
    20873: { "faction": "thorium brotherhood", "standing": "honored", "tokens": "dark iron ore x20" },  # fiery chain shoulders
    20876: { "faction": "thorium brotherhood", "standing": "honored", "tokens": "dark iron ore x30" },  # dark iron leggings
    20890: { "faction": "thorium brotherhood", "standing": "honored", "tokens": "dark iron ore x30" },  # dark iron reaver
    20848: { "faction": "thorium brotherhood", "standing": "honored", "tokens": "dark iron ore x20" },  # flarecore mantle
    23707: { "faction": "thorium brotherhood", "standing": "honored", "tokens": "dark iron ore x20" },  # lava belt
    24399: { "faction": "thorium brotherhood", "standing": "honored", "tokens": "lava core x2" },       # dark iron boots
    23666: { "faction": "thorium brotherhood", "standing": "honored", "tokens": "dark iron ore x20" },  # flarecore robe
    # Revered
    23636: { "faction": "thorium brotherhood", "standing": "revered", "tokens": "dark iron ore x20" },  # dark iron helm
    20897: { "faction": "thorium brotherhood", "standing": "revered", "tokens": "dark iron ore x25" },  # dark iron destroyer
    23637: { "faction": "thorium brotherhood", "standing": "revered", "tokens": "blood of the mountain x2" }, # dark iron gauntlets
    23667: { "faction": "thorium brotherhood", "standing": "revered", "tokens": "dark iron ore x25" },  # flarecore leggings
    23708: { "faction": "thorium brotherhood", "standing": "revered", "tokens": "dark iron ore x25" },  # chromatic cloak
    # Exalted
    21161: { "faction": "thorium brotherhood", "standing": "exalted", "tokens": "sulfuron ingot" },     # sulfuron hammer
    23653: { "faction": "thorium brotherhood", "standing": "exalted", "tokens": "fiery core x2" },     # nightfall

    # Timbermaw Hold (Meilosh, Felwood, npc 11557)
    # Friendly
    19068: { "faction": "timbermaw hold", "standing": "friendly" }, # warbear harness
    19080: { "faction": "timbermaw hold", "standing": "friendly" }, # warbear woolies
    # Honored
    23628: { "faction": "timbermaw hold", "standing": "honored" },  # heavy timbermaw belt
    23629: { "faction": "timbermaw hold", "standing": "honored" },  # heavy timbermaw boots
    23663: { "faction": "timbermaw hold", "standing": "honored" },  # mantle of the timbermaw
    23704: { "faction": "timbermaw hold", "standing": "honored" },  # timbermaw brawlers
    27837: { "faction": "timbermaw hold", "standing": "honored" },  # enchant 2h weapon - agility
    # Revered
    23662: { "faction": "timbermaw hold", "standing": "revered" },  # wisdom of the timbermaw
    23800: { "faction": "timbermaw hold", "standing": "revered" },  # enchant weapon - agility
    17561: { "faction": "timbermaw hold", "standing": "revered" },  # transmute earth to water

    # Argent Dawn (Quartermaster Miranda Breechlock, Light's Hope Chapel, npc 11039)
    # Friendly
    17559: { "faction": "argent dawn", "standing": "friendly", "npcID": 11039, "npcName": "quartermaster miranda breechlock", "zone": "eastern plaguelands", "mapID": 1423, "x": 0.816, "y": 0.578 }, # transmute: air to fire
    16223: { "faction": "argent dawn", "standing": "friendly", "npcID": 11039, "npcName": "quartermaster miranda breechlock", "zone": "eastern plaguelands", "mapID": 1423, "x": 0.816, "y": 0.578 }, # enchant bracer - mana regeneration
    # Honored
    23701: { "faction": "argent dawn", "standing": "honored", "npcID": 11039, "npcName": "quartermaster miranda breechlock", "zone": "eastern plaguelands", "mapID": 1423, "x": 0.816, "y": 0.578 },  # dawn's reach
    23802: { "faction": "argent dawn", "standing": "honored", "npcID": 11039, "npcName": "quartermaster miranda breechlock", "zone": "eastern plaguelands", "mapID": 1423, "x": 0.816, "y": 0.578 },  # enchant bracer - healing power
    # Revered
    23702: { "faction": "argent dawn", "standing": "revered", "npcID": 11039, "npcName": "quartermaster miranda breechlock", "zone": "eastern plaguelands", "mapID": 1423, "x": 0.816, "y": 0.578 },  # golden mantle of the dawn
    # Exalted
    23703: { "faction": "argent dawn", "standing": "exalted", "npcID": 11039, "npcName": "quartermaster miranda breechlock", "zone": "eastern plaguelands", "mapID": 1423, "x": 0.816, "y": 0.578 },  # dawn's edgings

    # Zandalar Tribe (Rin'wosho the Trader, Yojamba Isle, Stranglethorn Vale, npc 14921)
    # Friendly
    24136: { "faction": "zandalar tribe", "standing": "friendly", "tokens": "zandalar honor token" }, # bloodsoul breastplate
    24137: { "faction": "zandalar tribe", "standing": "friendly", "tokens": "zandalar honor token" }, # bloodsoul shoulders
    24138: { "faction": "zandalar tribe", "standing": "friendly", "tokens": "zandalar honor token" }, # bloodsoul gauntlets
    24357: { "faction": "zandalar tribe", "standing": "friendly", "tokens": "zandalar honor token" }, # primal batskin gloves
    24356: { "faction": "zandalar tribe", "standing": "friendly", "tokens": "zandalar honor token" }, # primal batskin bracers
    24355: { "faction": "zandalar tribe", "standing": "friendly", "tokens": "zandalar honor token" }, # primal batskin jerkin
    24395: { "faction": "zandalar tribe", "standing": "friendly", "tokens": "zandalar honor token" }, # darksoul shoulders
    24396: { "faction": "zandalar tribe", "standing": "friendly", "tokens": "zandalar honor token" }, # darksoul leggings
    24397: { "faction": "zandalar tribe", "standing": "friendly", "tokens": "zandalar honor token" }, # darksoul breastplate
    24266: { "faction": "zandalar tribe", "standing": "friendly", "tokens": "zandalar honor token" }, # greater dreamless sleep potion
    # Honored
    24365: { "faction": "zandalar tribe", "standing": "honored", "tokens": "zandalar honor token" },  # bloodvine vest
    24366: { "faction": "zandalar tribe", "standing": "honored", "tokens": "zandalar honor token" },  # bloodvine leggings
    24367: { "faction": "zandalar tribe", "standing": "honored", "tokens": "zandalar honor token" },  # bloodvine boots
    24267: { "faction": "zandalar tribe", "standing": "honored", "tokens": "zandalar honor token" },  # mageblood potion
    24268: { "faction": "zandalar tribe", "standing": "honored", "tokens": "zandalar honor token" },  # living action potion
    24398: { "faction": "zandalar tribe", "standing": "honored", "tokens": "zandalar honor token" },  # gurubashi mojo madness
    24407: { "faction": "zandalar tribe", "standing": "honored", "tokens": "zandalar honor token" },  # brilliant wizard oil
    24408: { "faction": "zandalar tribe", "standing": "honored", "tokens": "zandalar honor token" },  # brilliant mana oil

    # Cenarion Circle (Cenarion Hold, Silithus)
    # Friendly
    25072: { "faction": "cenarion circle", "standing": "friendly", "npcID": 15179, "npcName": "mishta", "zone": "silithus", "mapID": 1451, "x": 0.498, "y": 0.364 }, # sandstalker bracers
    25075: { "faction": "cenarion circle", "standing": "friendly", "npcID": 15419, "npcName": "kania", "zone": "silithus", "mapID": 1451, "x": 0.520, "y": 0.392 }, # spitfire bracers
    25081: { "faction": "cenarion circle", "standing": "friendly", "npcID": 15176, "npcName": "vargus", "zone": "silithus", "mapID": 1451, "x": 0.512, "y": 0.388 }, # ironvine belt
    # Honored
    25073: { "faction": "cenarion circle", "standing": "honored", "npcID": 15179, "npcName": "mishta", "zone": "silithus", "mapID": 1451, "x": 0.498, "y": 0.364 },  # sandstalker gauntlets
    25076: { "faction": "cenarion circle", "standing": "honored", "npcID": 15419, "npcName": "kania", "zone": "silithus", "mapID": 1451, "x": 0.520, "y": 0.392 },  # spitfire gauntlets
    25082: { "faction": "cenarion circle", "standing": "honored", "npcID": 15176, "npcName": "vargus", "zone": "silithus", "mapID": 1451, "x": 0.512, "y": 0.388 },  # ironvine gloves
    25124: { "faction": "cenarion circle", "standing": "honored" }, # transmute: elemental fire
    # Revered
    25074: { "faction": "cenarion circle", "standing": "revered", "npcID": 15179, "npcName": "mishta", "zone": "silithus", "mapID": 1451, "x": 0.498, "y": 0.364 },  # sandstalker breastplate
    25077: { "faction": "cenarion circle", "standing": "revered", "npcID": 15419, "npcName": "kania", "zone": "silithus", "mapID": 1451, "x": 0.520, "y": 0.392 },  # spitfire breastplate
    25083: { "faction": "cenarion circle", "standing": "revered", "npcID": 15176, "npcName": "vargus", "zone": "silithus", "mapID": 1451, "x": 0.512, "y": 0.388 },  # ironvine breastplate
}

UNIQUE_ENCOUNTER_SOURCES = {
    # Field Repair Bot 74A (on floor near Golem Lord Argelmach in BRD)
    22704: [
        {
            "type": "object",
            "name": "schematic on floor near golem lord argelmach",
            "zone": "blackrock depths",
            "mapID": 1584,
        }
    ],
    # Dirge's Kickin' Chimaerok Chops (quest reward from the scepter of the shifting sands chain)
    25659: [
        {
            "type": "quest",
            "name": "dirge's kickin' chimaerok chops (the scepter of the shifting sands)",
            "questID": 8313,
            "zone": "tanaris",
        }
    ],
    # Smoked Desert Dumplings (quest 'sharing the knowledge' from calandrath in silithus)
    24801: [
        {
            "type": "quest",
            "name": "sharing the knowledge (calandrath)",
            "questID": 8307,
            "zone": "silithus",
        }
    ],
}


KNOWN_DROP_MOBS = {
    423, 441, 1032, 1036, 1853, 2103, 2368, 3715, 3783, 6427, 7800, 10339, 10363, 10508
}

VENDOR_FACTIONS = {
    # Wetlands
    "wenna silkbeard": "alliance",
    # Arathi Highlands
    "androd fadran": "alliance",
    "drovnar strongbrew": "alliance",
    "hammon karwn": "alliance",
    "deneb walker": "alliance",
    "tunkk": "horde",
    "keena": "horde",
    # Duskwood
    "danielle zipstitch": "alliance",
    "sherman femmel": "alliance",
    "sheri zipstitch": "alliance",
    # Redridge Mountains
    "clyde ranthal": "alliance",
    # Hillsbrad Foothills
    "christoph jeffcoat": "horde",
    "nandar branson": "alliance",
    "george candarte": "horde",
    "michalii": "horde",
    # Ashenvale
    "harklan moongrove": "alliance",
    "dalria": "alliance",
    # Stonetalon Mountains
    "kulwia": "horde",
    "jeeda": "horde",
    "veena": "horde",
    # Desolace
    "kireena": "horde",
    "muuran": "horde",
    "whuut": "horde",
    # Thousand Needles
    "jandia": "horde",
    "montarr": "horde",
    "vzars": "horde",
    # Feralas
    "pratt mcgrubben": "alliance",
    "logannas": "alliance",
    "jangdor swiftstrider": "horde",
    "bronk": "horde",
    # The Hinterlands
    "harggan": "alliance",
    # Swamp of Sorrows
    "gharash": "horde",
    "raxikl": "horde",
    "zen'balai": "horde",
    "masat t'andr": "alliance",
    # Stranglethorn Vale
    "vharr": "horde",
    "uthrk": "horde",
    # Western Plaguelands
    "leonard porter": "alliance",
    # Tirisfal Glades
    "werg thickblade": "horde",
    # Felwood
    "malygen": "alliance",
    "bale": "horde",
    # Blasted Lands
    "nina lightbrew": "alliance",
    # Loch Modan
    "xandar goodbeard": "alliance",
    "mallenali": "alliance",
    "valdemar stormseeker": "alliance",
    # Westfall
    "kriggon talsone": "alliance",
    "gina macgregor": "alliance",
    # The Barrens
    "kor'jus": "horde",
    "hula'mahi": "horde",
    "ralen": "horde",
    # Silverpine Forest
    "leo sarn": "horde",
    "lilly": "horde",
    "mallory": "horde",
    # Elwynn Forest
    "tharynn bouden": "alliance",
}

WOWHEAD_ZONES = {
    1: "dun morogh",
    3: "badlands",
    4: "blasted lands",
    8: "swamp of sorrows",
    10: "duskwood",
    11: "wetlands",
    12: "loch modan",
    14: "durotar",
    15: "dustwallow marsh",
    16: "azshara",
    17: "the barrens",
    28: "western plaguelands",
    33: "stranglethorn vale",
    36: "alterac mountains",
    38: "loch modan",
    40: "westfall",
    41: "deadwind pass",
    44: "redridge mountains",
    45: "arathi highlands",
    46: "burning steppes",
    47: "the hinterlands",
    51: "searing gorge",
    85: "tirisfal glades",
    130: "silverpine forest",
    139: "eastern plaguelands",
    141: "teldrassil",
    148: "darkshore",
    209: "shadowfang keep",
    215: "mulgore",
    267: "hillsbrad foothills",
    331: "ashenvale",
    357: "feralas",
    361: "felwood",
    400: "thousand needles",
    405: "desolace",
    406: "stonetalon mountains",
    440: "tanaris",
    490: "un'goro crater",
    493: "moonglade",
    618: "winterspring",
    718: "wailing caverns",
    719: "blackfathom deeps",
    721: "gnomeregan",
    722: "razorfen kraul",
    796: "scarlet monastery",
    1176: "zul'farrak",
    1337: "uldaman",
    1377: "silithus",
    1417: "sunken temple",
    1477: "sunken temple",
    1519: "stormwind city",
    1537: "ironforge",
    1581: "the deadmines",
    1583: "blackrock spire",
    1584: "blackrock depths",
    1637: "orgrimmar",
    1657: "darnassus",
    1977: "zul'gurub",
    2017: "stratholme",
    2057: "scholomance",
    2557: "dire maul",
    2717: "molten core",
    3428: "temple of ahn'qiraj",
    3429: "ruins of ahn'qiraj",
    # Classic Forever / Camelot New Zones
    616: "mount hyjal",
    16236: "scarlet enclave",
    16591: "riverglades",
    16593: "zephras isle",
    16611: "ruins of lordaeron",
}



def clean_recipe_name(name: str) -> str:
    if not name:
        return ""
    # Strip common recipe prefixes
    s = re.sub(r"^(recipe|pattern|plans|schematic|formula|manual|book|blueprint):\s*", "", name.strip(), flags=re.IGNORECASE)
    return s.strip()

def norm_key(name: str) -> str:
    s = clean_recipe_name(name)
    return re.sub(r"[^a-zA-Z0-9]", "", s).lower()

def escape_lua_str(val: str) -> str:
    if not val:
        return ""
    return str(val).replace("\\", "\\\\").replace('"', '\\"').replace("\n", "\\n")

def compact_spell(sp: dict) -> dict:
    keep_keys = ("id", "name", "rank", "learnedat", "colors", "creates", "trainingcost", "reagents", "source", "sourcemore", "envChange")
    return {k: sp[k] for k in keep_keys if k in sp and sp[k] is not None}

def compact_item(it: dict) -> dict:
    keep_keys = ("id", "name", "skill", "level", "reqlevel", "quality", "source", "sourcemore", "buyprice", "sm_checked", "envChange")
    return {k: it[k] for k in keep_keys if k in it and it[k] is not None}

def is_sod_or_invalid_item(it: dict) -> bool:
    iid = int(it.get("id") or 0)
    if iid in (16072, 16084):  # Expert Cooking / First Aid rank books (not craft recipes)
        return True
    name = it.get("name") or ""
    if "OLD" in name:
        return True
    env = it.get("envChange") or {}
    labels = env.get("labels") or []
    status = env.get("status")
    if "seasonal" in labels or status == "unconfirmed":
        return True
    if 190000 <= iid < 245000 and status != "new":
        return True
    return False

def is_sod_or_invalid_spell(sp: dict) -> bool:
    sid = int(sp.get("id") or 0)
    if sid in IGNORED_SPELLS:
        return True
    env = sp.get("envChange") or {}
    labels = env.get("labels") or []
    status = env.get("status")
    if "seasonal" in labels or status == "unconfirmed":
        return True
    if sid >= 300000 and status != "new":
        return True
    return False

def fetch_uncategorized_spell_for_item(item: dict) -> dict | None:
    """
    Resolves a craft spell taught by a Forever recipe scroll when Wowhead categorized
    the spell under Uncategorized Spells instead of the profession's spell listview.
    Extracts spell ID, output item ID, and reagents directly from the item's XML tooltip.
    """
    iid = int(item.get("id") or 0)
    if not iid:
        return None
    try:
        xml = fetch_url(f"https://www.wowhead.com/forever/item={iid}&xml", timeout=8, max_retries=2)
        if not xml:
            return None
        m = re.search(r"spell=(\d+)[^>]*>Teaches you how to", xml, re.I)
        if not m:
            m = re.search(r"spell=(\d+)", xml, re.I)
        if not m:
            return None
        sid = int(m.group(1))
        sp = {
            "id": sid,
            "name": clean_recipe_name(item.get("name", "")),
            "learnedat": int(item.get("skill") or 0),
            "source": item.get("source") or [2],
            "envChange": item.get("envChange") or {"status": "new"},
        }
        m_out = re.search(r"itemEffects:1--><br>.*?<a href=\"[^\"]*item=(\d+)/", xml, re.S)
        if m_out:
            sp["creates"] = [int(m_out.group(1)), 1, 1]
        reagents = []
        m_reag = re.search(r"whtt-reagents\">(.*?)</div>", xml, re.S)
        if m_reag:
            for r_m in re.finditer(r"item=(\d+)/[^\"]*\"[^>]*>[^<]+</a>(?:(?:&nbsp;|\s)*\((\d+)\))?", m_reag.group(1)):
                reagents.append([int(r_m.group(1)), int(r_m.group(2) or 1)])
        if reagents:
            sp["reagents"] = reagents
        return compact_spell(sp)
    except Exception:
        pass
    return None

def fetch_spells_for_profession(prof_slug: str, prof_info: dict) -> list:
    sub = "secondary-skills" if prof_info["type"] == "secondary" else "professions"
    url = f"https://www.wowhead.com/forever/spells/{sub}/{prof_slug}"
    try:
        html = fetch_url(url)
        if not html:
            return []
        _, data = extract_listview_data(html, "spells")
        if data:
            return [compact_spell(sp) for sp in data]
    except Exception as e:
        print(f"Warning: Failed to parse spells for {prof_slug}: {e}", file=sys.stderr)
    return []

def fetch_recipe_items_for_profession(prof_slug: str) -> list:
    url = f"https://www.wowhead.com/forever/items/recipes/{prof_slug}"
    try:
        html = fetch_url(url)
        if not html:
            return []
        _, data = extract_listview_data(html, "items")
        if data:
            return [compact_item(it) for it in data]
    except Exception as e:
        print(f"Warning: Failed to parse recipe items for {prof_slug}: {e}", file=sys.stderr)
    return []

def fetch_item_sourcemore(item_id: int) -> tuple[int, list | None, bool]:
    """
    Scrapes /forever/item=<item_id> for multi-vendor, dungeon/zone drop, or quest sources
    when Wowhead's recipe listview omits `sourcemore` (e.g. recipes sold by 2+ vendors or dropped in new dungeons).
    """
    url = f"https://www.wowhead.com/forever/item={item_id}"
    try:
        html = fetch_url(url, timeout=8, max_retries=2)
        if not html:
            return item_id, None, False
        sm = []
        _, sold = extract_listview_data(html, "sold-by")
        for npc in sold[:4]:
            nid = npc.get("id")
            if nid:
                locs = npc.get("location") or []
                entry = {"t": 1, "ti": int(nid), "n": npc.get("name", ""), "st": "vendor"}
                if locs and int(locs[0]) > 0:
                    entry["z"] = int(locs[0])
                sm.append(entry)

        _, reward = extract_listview_data(html, "reward-from-q")
        for q in reward[:4]:
            qid = q.get("id")
            if qid:
                entry = {"t": 5, "ti": int(qid), "n": q.get("name", "")}
                z = q.get("zone") or q.get("category")
                if z and int(z) > 0:
                    entry["z"] = int(z)
                sm.append(entry)

        _, objs = extract_listview_data(html, "contained-in-object")
        for obj in objs[:2]:
            oid = obj.get("id")
            if oid:
                locs = obj.get("location") or []
                entry = {"t": 2, "ti": int(oid), "n": obj.get("name", "")}
                if locs and int(locs[0]) > 0:
                    entry["z"] = int(locs[0])
                sm.append(entry)

        _, dropped = extract_listview_data(html, "dropped-by")
        if dropped and not sold:
            if len(dropped) <= 4:
                for npc in dropped[:4]:
                    nid = npc.get("id")
                    if nid:
                        locs = npc.get("location") or []
                        entry = {"t": 1, "ti": int(nid), "n": npc.get("name", ""), "st": "drop"}
                        if locs and int(locs[0]) > 0:
                            entry["z"] = int(locs[0])
                        sm.append(entry)
            else:
                drop_zones = []
                for npc in dropped:
                    for z in (npc.get("location") or []):
                        if z and int(z) > 0 and int(z) not in drop_zones:
                            drop_zones.append(int(z))
                if 1 <= len(drop_zones) <= 2:
                    for z in drop_zones:
                        sm.append({"z": z})
        return item_id, sm, True
    except Exception:
        return item_id, None, False

def _build_zone_lookup_maps(forever_zones: dict | None = None):
    fz = forever_zones if forever_zones is not None else load_forever_zones(refresh=False)
    wh_to_uimap: dict[int, int] = {}
    wh_to_name: dict[int, str] = {}
    for k, v in fz.items():
        if not isinstance(v, dict):
            continue
        zid = int(v.get("wh_id") or (k if str(k).isdigit() else 0))
        uid = v.get("uimap")
        nm = (v.get("name") or "").strip().lower()
        if zid > 0:
            if uid:
                wh_to_uimap[zid] = int(uid)
            if nm:
                wh_to_name[zid] = nm
        for alt_id in (v.get("alt_wh_ids") or []):
            aid = int(alt_id or 0)
            if aid > 0:
                if uid and aid not in wh_to_uimap:
                    wh_to_uimap[aid] = int(uid)
                if nm and aid not in wh_to_name:
                    wh_to_name[aid] = nm
    for r in fetch_wago_db2_csv("AreaTable"):
        aid = int(r.get("ID") or 0)
        aname = (r.get("AreaName_lang") or "").strip().lower()
        if aid > 0 and aname and aid not in wh_to_name:
            wh_to_name[aid] = aname
    return wh_to_uimap, wh_to_name


def _extract_zone_from_npc_tooltip(tip_html: str) -> str | None:
    if not tip_html:
        return None
    m = re.search(r'<a[^>]*href="[^"]*zone=(\d+)"[^>]*>([^<]+)</a>', tip_html, re.I)
    if m:
        return m.group(2).strip().lower()
    return None


def fetch_npc_location(
    npc_id: int,
    wh_to_uimap: dict[int, int] | None = None,
    wh_to_name: dict[int, str] | None = None,
    wowsims_npcs: dict[int, dict] | None = None,
) -> dict:
    """Resolves NPC mapID & normalized coordinates via Nether JSON CDN + Wago AreaTable + WowSims fallback."""
    if wh_to_uimap is None or wh_to_name is None:
        wh_to_uimap, wh_to_name = _build_zone_lookup_maps()

    info = fetch_npc_tooltip_nether(npc_id)
    if info:
        zid = info.get("zone")
        coords_dict = info.get("coords") or {}
        for _, pts in coords_dict.items():
            if isinstance(pts, list) and pts:
                p0 = pts[0]
                if isinstance(p0, (list, tuple)) and len(p0) >= 2:
                    uimap = wh_to_uimap.get(zid) if zid else None
                    zname = (wh_to_name.get(zid) or WOWHEAD_ZONES.get(zid)) if zid else None
                    return {
                        "npcID": npc_id,
                        "mapID": uimap,
                        "zoneID": zid,
                        "mapName": zname,
                        "x": round(float(p0[0]) / 100.0, 4),
                        "y": round(float(p0[1]) / 100.0, 4),
                    }
        tip_zone = _extract_zone_from_npc_tooltip(info.get("tooltip") or "")
        zname = (wh_to_name.get(zid) or WOWHEAD_ZONES.get(zid)) if zid else tip_zone
        if not zname and wowsims_npcs and npc_id in wowsims_npcs:
            wzid = int(wowsims_npcs[npc_id].get("zoneId") or 0)
            if wzid:
                zid = zid or wzid
                zname = wh_to_name.get(wzid) or WOWHEAD_ZONES.get(wzid)
        return {
            "npcID": npc_id,
            "mapID": None,
            "zoneID": zid,
            "mapName": zname,
            "x": None,
            "y": None,
            "no_coords": True,
            "checked_at": int(time.time()),
        }

    if wowsims_npcs and npc_id in wowsims_npcs:
        wzid = int(wowsims_npcs[npc_id].get("zoneId") or 0)
        zname = wh_to_name.get(wzid) or WOWHEAD_ZONES.get(wzid) if wzid else None
        if wzid or zname:
            return {
                "npcID": npc_id,
                "mapID": None,
                "zoneID": wzid or None,
                "mapName": zname,
                "x": None,
                "y": None,
                "no_coords": True,
                "checked_at": int(time.time()),
            }

    return {"npcID": npc_id, "mapID": None, "mapName": None, "x": None, "y": None, "error": True}


def fetch_zone_name(zone_id: int, wh_to_name: dict[int, str] | None = None) -> dict:
    zid = int(zone_id or 0)
    if wh_to_name and zid in wh_to_name:
        return {"zoneID": zid, "name": wh_to_name[zid]}
    if zid in WOWHEAD_ZONES:
        return {"zoneID": zid, "name": WOWHEAD_ZONES[zid]}
    info = fetch_zone_tooltip_nether(zid)
    if info.get("name"):
        return {"zoneID": zid, "name": info["name"].lower()}
    return {"zoneID": zid, "name": None, "error": True}

def fetch_recipe_item_rep_and_spec(item_id: int) -> tuple:
    url = f"https://www.wowhead.com/forever/item={item_id}&xml"
    try:
        xml = fetch_url(url, timeout=8, max_retries=2)
        if not xml:
            return item_id, {"error": True}
        m_rep = re.search(r'Requires\s+(?:<[^>]+>)?([^<]+)(?:</[^>]+>)?\s*-\s*(Neutral|Friendly|Honored|Revered|Exalted)', xml, re.I)
        m_spec = re.search(r'Requires\s+(?:<[^>]+>)?((?:Gnomish|Goblin)\s+Engineer|(?:Tribal|Elemental|Dragonscale)\s+Leatherworking|(?:Armorsmith|Weaponsmith|Axesmith|Hammersmith|Swordsmith|Master\s+Axesmith|Master\s+Swordsmith|Master\s+Hammersmith))', xml, re.I)
        rep_faction = m_rep.group(1).strip().lower() if m_rep else None
        rep_standing = m_rep.group(2).strip().lower() if m_rep else None
        spec = m_spec.group(1).strip().lower() if m_spec else None
        return item_id, {
            "faction": rep_faction,
            "standing": rep_standing,
            "spec": spec,
        }
    except Exception as e:
        return item_id, {"error": str(e)}

def build_spells_by_norm(spells: list) -> dict:
    """Indexes spells by normalized current name and pre-Forever (Vanilla) name."""
    by_norm = {}
    for sp in spells:
        if is_sod_or_invalid_spell(sp):
            continue
        names = [sp.get("name", "")]
        before_name = ((sp.get("envChange") or {}).get("before") or {}).get("name")
        if before_name:
            names.append(before_name)
        for nm in names:
            nk = norm_key(nm)
            if nk:
                lst = by_norm.setdefault(nk, [])
                if not any(existing.get("id") == sp.get("id") for existing in lst):
                    lst.append(sp)
    return by_norm

def choose_best_spell_for_item(item: dict, candidates: list) -> dict | None:
    if not candidates:
        return None
    if len(candidates) == 1:
        return candidates[0]
    iid = int(item.get("id") or 0)
    is_forever_item = (iid >= 245000) or ((item.get("envChange") or {}).get("status") == "new")

    def score_sp(sp):
        sid = int(sp.get("id") or 0)
        is_forever_sp = (sid >= 1200000) or ((sp.get("envChange") or {}).get("status") == "new")
        sc = 0
        if is_forever_item and is_forever_sp:
            sc += 5000
        elif not is_forever_item and sid < 100000:
            sc += 5000
        if item.get("skill") and sp.get("learnedat") == item.get("skill"):
            sc += 500
        if sp.get("creates"):
            sc += 100
        return (sc, -sid)

    return max(candidates, key=score_sp)

def find_matching_spell(item_or_name, spells_by_norm: dict) -> dict | None:
    """Finds the craft spell corresponding to a recipe scroll item, handling suffixes and naming variations."""
    if isinstance(item_or_name, dict):
        item = item_or_name
        item_name = item.get("name", "")
    else:
        item = {"id": 0, "name": str(item_or_name)}
        item_name = str(item_or_name)

    nk = norm_key(item_name)
    if not nk:
        return None

    def pick(key):
        val = spells_by_norm.get(key)
        if isinstance(val, list):
            return choose_best_spell_for_item(item, val)
        return val

    # 1. Direct normalized key
    if nk in spells_by_norm:
        return pick(nk)

    # 2. Known manual alias
    if nk in MANUAL_ALIASES and MANUAL_ALIASES[nk] in spells_by_norm:
        return pick(MANUAL_ALIASES[nk])

    # 3. Singular / plural variation (strip or append 's')
    if nk.endswith("s") and nk[:-1] in spells_by_norm:
        return pick(nk[:-1])
    if (nk + "s") in spells_by_norm:
        return pick(nk + "s")

    # 4. Suffix variations (potion, elixir, oil, etc.)
    for sfx in ["potion", "elixir", "oil", "transmutation"]:
        if (nk + sfx) in spells_by_norm:
            return pick(nk + sfx)

    return None

def _sync_professions_open_sources(raw_cache: dict, selected_profs: list[str], refresh: bool = False, verbose: bool = False) -> tuple[bool, dict]:
    """
    Reconciles profession spells, reagents, recipe scroll items, and item sourcemore metadata
    against Wago Tools `wowf` DB2 CSVs (`SkillLineAbility`, `SpellName`, `SpellReagents`, `SpellEffect`,
    `Item`, `ItemSparse`, `ItemEffect`, `ItemXItemEffect`) + `wowsims/forever` `db.json`.
    Additive-only: never removes existing curated/cached spells, items, or sourcemore entries.
    Returns `(cache_dirty, wowsims_npcs_by_id)`.
    """
    cache_dirty = False
    wowsims_db = fetch_wowsims_forever_db(refresh=refresh)
    wowsims_npcs = {int(n["id"]): n for n in (wowsims_db.get("npcs") or []) if isinstance(n, dict) and n.get("id")}
    wowsims_items = {int(it["id"]): it for it in (wowsims_db.get("items") or []) if isinstance(it, dict) and it.get("id")}

    sla_rows = fetch_wago_db2_csv("SkillLineAbility", refresh=refresh)
    if not sla_rows:
        return False, wowsims_npcs

    spell_names = {int(r["ID"]): (r.get("Name_lang") or "").strip() for r in fetch_wago_db2_csv("SpellName", refresh=refresh) if str(r.get("ID") or "").isdigit()}
    reagents_by_spell: dict[int, list] = {}
    for r in fetch_wago_db2_csv("SpellReagents", refresh=refresh):
        sid = int(r.get("SpellID") or 0)
        if sid <= 0:
            continue
        rlist = []
        for idx in range(8):
            rid = int(r.get(f"Reagent_{idx}") or 0)
            rcnt = int(r.get(f"ReagentCount_{idx}") or 0)
            if rid > 0 and rcnt > 0:
                rlist.append([rid, rcnt])
        if rlist:
            reagents_by_spell[sid] = rlist

    creates_by_spell: dict[int, list] = {}
    learn_spell_to_taught: dict[int, int] = {}
    for r in fetch_wago_db2_csv("SpellEffect", refresh=refresh):
        sid = int(r.get("SpellID") or 0)
        eff = int(r.get("Effect") or 0)
        if sid <= 0:
            continue
        if eff == 24:  # Create Item
            oid = int(r.get("EffectItemType") or 0)
            cnt = max(1, int(float(r.get("EffectBasePointsF") or 0)) + 1)
            if oid > 0 and sid not in creates_by_spell:
                creates_by_spell[sid] = [oid, cnt, cnt]
        elif eff == 36:  # Learn Spell
            trig = int(r.get("EffectTriggerSpell") or 0)
            if trig > 0:
                learn_spell_to_taught[sid] = trig

    item_cls = {int(r["ID"]): int(r.get("ClassID") or 0) for r in fetch_wago_db2_csv("Item", refresh=refresh) if str(r.get("ID") or "").isdigit()}
    item_sparse: dict[int, dict] = {}
    for r in fetch_wago_db2_csv("ItemSparse", refresh=refresh):
        iid = int(r.get("ID") or 0)
        if iid > 0:
            item_sparse[iid] = r

    item_effects_by_id = {int(r["ID"]): r for r in fetch_wago_db2_csv("ItemEffect", refresh=refresh) if str(r.get("ID") or "").isdigit()}
    spell_to_recipe_items: dict[int, list[int]] = {}
    for r in fetch_wago_db2_csv("ItemXItemEffect", refresh=refresh):
        iid = int(r.get("ItemID") or 0)
        eid = int(r.get("ItemEffectID") or 0)
        if iid <= 0 or eid <= 0:
            continue
        eff = item_effects_by_id.get(eid)
        if not eff:
            continue
        sp_id = int(eff.get("SpellID") or 0)
        taught_id = learn_spell_to_taught.get(sp_id, sp_id)
        if item_cls.get(iid) == 9:
            spell_to_recipe_items.setdefault(taught_id, []).append(iid)

    skill_to_prof = {info["skillID"]: p for p, info in PROFESSIONS.items()}
    sla_by_prof: dict[str, list[dict]] = {p: [] for p in selected_profs}
    for r in sla_rows:
        sl = int(r.get("SkillLine") or 0)
        prof = skill_to_prof.get(sl)
        if prof and prof in sla_by_prof:
            sla_by_prof[prof].append(r)

    new_spells_total = 0
    new_items_total = 0
    enriched_sm = 0
    now_ts = int(time.time())

    for p in selected_profs:
        p_entry = raw_cache.setdefault(p, {"spells": [], "items": []})
        p_spells = p_entry.setdefault("spells", [])
        p_items = p_entry.setdefault("items", [])

        spells_by_id = {int(sp.get("id") or 0): sp for sp in p_spells if sp.get("id")}
        items_by_id = {int(it.get("id") or 0): it for it in p_items if it.get("id")}

        prof_spell_ids: set[int] = set(spells_by_id.keys())
        for row in sla_by_prof.get(p, []):
            sid = int(row.get("Spell") or 0)
            if sid <= 0:
                continue
            prof_spell_ids.add(sid)
            sname = spell_names.get(sid, "")
            reag = reagents_by_spell.get(sid)
            creates = creates_by_spell.get(sid)
            if not sname or (not reag and not creates):
                continue

            min_rank = int(row.get("MinSkillLineRank") or 0)
            t_low = int(row.get("TrivialSkillLineRankLow") or 0)
            t_high = int(row.get("TrivialSkillLineRankHigh") or 0)
            t_mid = (t_low + t_high) // 2 if (t_low > 0 and t_high > 0) else t_low

            if sid not in spells_by_id:
                if 100000 <= sid < 1200000:  # exclude SoD / non-Classic / non-Forever spells
                    continue
                new_sp = {
                    "id": sid,
                    "name": sname,
                    "learnedat": min_rank,
                    "colors": [min_rank, t_low, t_mid, t_high] if t_high > 0 else [],
                }
                if sid >= 1200000:
                    new_sp["envChange"] = {"status": "new"}
                if reag:
                    new_sp["reagents"] = reag
                if creates:
                    new_sp["creates"] = creates
                p_spells.append(new_sp)
                spells_by_id[sid] = new_sp
                new_spells_total += 1
                cache_dirty = True
            else:
                ex = spells_by_id[sid]
                if not ex.get("reagents") and reag:
                    ex["reagents"] = reag
                    cache_dirty = True
                if not ex.get("creates") and creates:
                    ex["creates"] = creates
                    cache_dirty = True

        # Add any newly discovered recipe scroll items teaching these profession spells
        for sid in sorted(prof_spell_ids):
            for iid in spell_to_recipe_items.get(sid, []):
                if iid in items_by_id:
                    continue
                if 190000 <= iid < 245000:  # SoD items
                    continue
                isp = item_sparse.get(iid)
                if not isp:
                    continue
                iname = (isp.get("Display_lang") or "").strip()
                if not iname or "OLD" in iname or iname.lower().startswith("deprecated"):
                    continue
                req_skill = int(isp.get("RequiredSkillRank") or 0)
                new_it = {
                    "id": iid,
                    "name": iname,
                    "skill": req_skill,
                    "level": int(isp.get("ItemLevel") or 1),
                    "reqlevel": int(isp.get("RequiredLevel") or 0),
                    "quality": int(isp.get("OverallQualityID") or 1),
                }
                if iid >= 245000:
                    new_it["envChange"] = {"status": "new"}
                p_items.append(new_it)
                items_by_id[iid] = new_it
                new_items_total += 1
                cache_dirty = True

        # Enrich items missing `sourcemore` via wowsims/forever MIT database
        for it in p_items:
            iid = int(it.get("id") or 0)
            if not iid or it.get("sourcemore"):
                continue
            wit = wowsims_items.get(iid)
            if not wit:
                continue
            sm_list = []
            src_codes = list(it.get("source") or [])
            for src in (wit.get("sources") or []):
                if "soldBy" in src:
                    sb = src["soldBy"]
                    if sb.get("npcId"):
                        entry = {"t": 1, "ti": int(sb["npcId"]), "n": sb.get("npcName", ""), "st": "vendor"}
                        if sb.get("zoneId"):
                            entry["z"] = int(sb["zoneId"])
                        sm_list.append(entry)
                        if 5 not in src_codes:
                            src_codes.append(5)
                elif "drop" in src:
                    dr = src["drop"]
                    if dr.get("npcId"):
                        entry = {"t": 1, "ti": int(dr["npcId"]), "n": (wowsims_npcs.get(int(dr["npcId"])) or {}).get("name", ""), "st": "drop"}
                        if dr.get("zoneId"):
                            entry["z"] = int(dr["zoneId"])
                        sm_list.append(entry)
                    elif dr.get("zoneId"):
                        sm_list.append({"z": int(dr["zoneId"])})
                    if 2 not in src_codes:
                        src_codes.append(2)
                elif "quest" in src:
                    qr = src["quest"]
                    if qr.get("id"):
                        entry = {"t": 5, "ti": int(qr["id"]), "n": qr.get("name", "")}
                        if qr.get("zoneId"):
                            entry["z"] = int(qr["zoneId"])
                        sm_list.append(entry)
                        if 4 not in src_codes:
                            src_codes.append(4)
            if sm_list:
                it["sourcemore"] = sm_list[:8]
                if src_codes:
                    it["source"] = src_codes
                it["sm_checked"] = True
                enriched_sm += 1
                cache_dirty = True

        if new_spells_total or new_items_total or enriched_sm:
            p_entry["fetched_at"] = now_ts

    if verbose or new_spells_total or new_items_total or enriched_sm:
        print(f"Wago DB2 & WowSims recipe sync: +{new_spells_total} spells, +{new_items_total} recipe items, +{enriched_sm} source enrichments.")
    return cache_dirty, wowsims_npcs


def sync(prof_list: list = None, refresh: bool = False, skip_npcs: bool = False, dry_run: bool = False, verbose: bool = False, check_only: bool = False, enrich_rep: bool = False):
    os.makedirs(DATA_DIR, exist_ok=True)
    forever_zones = load_forever_zones(refresh=False)
    wh_to_uimap, wh_to_name = _build_zone_lookup_maps(forever_zones)

    # 1. Load or initialize scrape cache
    raw_cache = {}
    if os.path.exists(CACHE_FILE):
        try:
            with open(CACHE_FILE, "r", encoding="utf-8") as f:
                raw_cache = json.load(f)
        except Exception:
            raw_cache = {}

    # 2. Load or initialize NPC cache
    npc_cache = {}
    if os.path.exists(NPC_CACHE_FILE):
        try:
            with open(NPC_CACHE_FILE, "r", encoding="utf-8") as f:
                npc_cache = json.load(f)
        except Exception:
            npc_cache = {}

    # 2.1 Load or initialize Zone cache (seeded with shared forever_zones + Wago AreaTable)
    zone_cache = {str(k): v for k, v in WOWHEAD_ZONES.items()}
    for zid, znm in wh_to_name.items():
        if znm:
            zone_cache[str(zid)] = znm
    if os.path.exists(ZONE_CACHE_FILE):
        try:
            with open(ZONE_CACHE_FILE, "r", encoding="utf-8") as f:
                loaded_zones = json.load(f)
                zone_cache.update(loaded_zones)
        except Exception:
            pass

    # 2.2 Load or initialize Reputation & Spec cache
    rep_cache = {}
    if os.path.exists(REP_CACHE_FILE):
        try:
            with open(REP_CACHE_FILE, "r", encoding="utf-8") as f:
                rep_cache = json.load(f)
        except Exception:
            rep_cache = {}

    if prof_list:
        invalid = [p for p in prof_list if p not in PROFESSIONS]
        if invalid:
            print(f"Warning: Unknown profession(s): {', '.join(invalid)}", file=sys.stderr)
        selected_profs = [p for p in prof_list if p in PROFESSIONS]
    else:
        selected_profs = list(PROFESSIONS.keys())

    if not selected_profs:
        print(f"Error: No valid professions to sync. Supported: {', '.join(PROFESSIONS.keys())}", file=sys.stderr)
        return

    # 3. Sync profession spells, recipe items & sources via Wago DB2 (`wowf`) + WowSims (`db.json`)
    cache_dirty = False
    if raw_cache:
        for _, entry in raw_cache.items():
            if isinstance(entry, dict):
                entry["spells"] = [compact_spell(sp) for sp in entry.get("spells", [])]
                entry["items"] = [compact_item(it) for it in entry.get("items", [])]

    db_dirty, wowsims_npcs = _sync_professions_open_sources(raw_cache, selected_profs, refresh=refresh, verbose=verbose)
    if db_dirty:
        cache_dirty = True

    if cache_dirty and not dry_run and not check_only:
        with open(CACHE_FILE, "w", encoding="utf-8") as f:
            json.dump(raw_cache, f, indent=2)

    # 4. Collect unique NPC IDs from recipe items and spells across all cached professions
    needed_npcs = set()
    for p in PROFESSIONS.keys():
        p_data = raw_cache.get(p, {})
        for it in p_data.get("items", []):
            for sm in it.get("sourcemore", []):
                if sm.get("t") == 1 and sm.get("ti"):
                    needed_npcs.add(sm.get("ti"))
        for sp in p_data.get("spells", []):
            for sm in sp.get("sourcemore", []):
                if sm.get("t") == 1 and sm.get("ti"):
                    needed_npcs.add(sm.get("ti"))

    missing_npcs = sorted(
        nid for nid in needed_npcs
        if (str(nid) not in npc_cache) or npc_cache.get(str(nid), {}).get("error")
    )
    if verbose:
        print(f"Unique NPCs referenced: {len(needed_npcs)} ({len(missing_npcs)} need location lookup via Nether JSON)")

    if missing_npcs and not skip_npcs and not dry_run and not check_only:
        print(f"Resolving coordinates for {len(missing_npcs)} NPCs via Nether JSON CDN...")
        npc_cache_dirty = False

        def resolve_one(nid):
            return fetch_npc_location(nid, wh_to_uimap=wh_to_uimap, wh_to_name=wh_to_name, wowsims_npcs=wowsims_npcs)

        with ThreadPoolExecutor(max_workers=4) as executor:
            for res in executor.map(resolve_one, missing_npcs):
                nid = res["npcID"]
                if not res.get("error"):
                    npc_cache[str(nid)] = res
                    npc_cache_dirty = True
                    if verbose and res.get("mapID"):
                        print(f"  NPC {nid:6d}: {res.get('mapName')} ({res.get('x')}, {res.get('y')})")

        if npc_cache_dirty:
            with open(NPC_CACHE_FILE, "w", encoding="utf-8") as f:
                json.dump(npc_cache, f, indent=2)

    # 4.1 Collect unique Zone IDs and resolve any new/unknown zones via Wago AreaTable / Nether JSON
    needed_zones = set()
    for p in PROFESSIONS.keys():
        p_data = raw_cache.get(p, {})
        for it in p_data.get("items", []):
            for sm in it.get("sourcemore", []):
                if sm.get("z"):
                    needed_zones.add(sm.get("z"))
        for sp in p_data.get("spells", []):
            for sm in sp.get("sourcemore", []):
                if sm.get("z"):
                    needed_zones.add(sm.get("z"))

    missing_zones = [zid for zid in needed_zones if str(zid) not in zone_cache and zid not in zone_cache]
    if missing_zones and not dry_run and not check_only:
        print(f"Resolving names for {len(missing_zones)} new zone IDs via Wago/Nether...")
        zone_cache_dirty = False
        for zid in missing_zones:
            res = fetch_zone_name(zid, wh_to_name=wh_to_name)
            if res.get("name"):
                zone_cache[str(zid)] = res["name"]
                zone_cache_dirty = True
                if verbose:
                    print(f"  Zone {zid}: {res['name']}")
        if zone_cache_dirty:
            with open(ZONE_CACHE_FILE, "w", encoding="utf-8") as f:
                json.dump(zone_cache, f, indent=2, sort_keys=True)
    elif not os.path.exists(ZONE_CACHE_FILE) and not dry_run and not check_only:
        with open(ZONE_CACHE_FILE, "w", encoding="utf-8") as f:
            json.dump(zone_cache, f, indent=2, sort_keys=True)

    # 4.2 Enrich missing reputation / specialization requirements (opt-in with --enrich-rep)
    if enrich_rep and not dry_run and not check_only:
        needed_rep_items = set()
        for p in PROFESSIONS.keys():
            p_data = raw_cache.get(p, {})
            for it in p_data.get("items", []):
                item_id = it.get("id")
                item_srcs = it.get("source") or []
                if item_id and (5 in item_srcs or it.get("sourcemore")):
                    needed_rep_items.add(item_id)

        missing_rep_items = [iid for iid in needed_rep_items if str(iid) not in rep_cache and iid not in rep_cache]
        if missing_rep_items:
            print(f"Checking reputation/spec requirements for {len(missing_rep_items)} recipe items...")
            rep_cache_dirty = False
            for iid in missing_rep_items:
                res_id, res = fetch_recipe_item_rep_and_spec(iid)
                time.sleep(0.15)
                if not res.get("error"):
                    rep_cache[str(res_id)] = res
                    rep_cache_dirty = True
                    if verbose and (res.get("faction") or res.get("spec")):
                        print(f"  Item {res_id}: faction={res.get('faction')}, standing={res.get('standing')}, spec={res.get('spec')}")
            if rep_cache_dirty:
                with open(REP_CACHE_FILE, "w", encoding="utf-8") as f:
                    json.dump(rep_cache, f, indent=2, sort_keys=True)

    # 5. Construct unified recipes database
    # Safe compilation: always compile across all cached professions to prevent accidental truncation
    unified_recipes = {}
    item_to_spell = {}
    output_to_spell = {}

    for p, p_info in PROFESSIONS.items():
        p_data = raw_cache.get(p, {})
        if not p_data.get("spells"):
            continue
        skill_id = p_info["skillID"]

        # Build fast lookup for spells in this profession (indexed by current and pre-Forever names)
        spells_by_norm = build_spells_by_norm(p_data.get("spells", []))

        # Map valid Classic / Forever recipe items to spells (excluding SoD items)
        item_by_spell_id = {}
        for it in p_data.get("items", []):
            if is_sod_or_invalid_item(it):
                continue
            matched_spell = find_matching_spell(it, spells_by_norm)
            if matched_spell:
                sid = matched_spell["id"]
                prev_it = item_by_spell_id.get(sid)
                if not prev_it:
                    item_by_spell_id[sid] = it
                else:
                    # Prefer items with explicit sources or Forever/Classic matching era
                    if it.get("source") and not prev_it.get("source"):
                        item_by_spell_id[sid] = it

        prof_candidates = {}
        for sp in p_data.get("spells", []):
            spell_id = sp.get("id")
            if not spell_id:
                continue

            if is_sod_or_invalid_spell(sp):
                continue

            # Skip invalid / datamined / retail spells:
            # - Spells with rank containing "Tier " (modern retail / player housing)
            # - Spells with min_skill >= 1000 (dummy spells e.g. 9999)
            rank = sp.get("rank")
            if rank and "tier" in str(rank).lower():
                continue

            min_skill = sp.get("learnedat")
            if min_skill is not None and min_skill >= 1000:
                continue

            name = sp.get("name", "").strip()
            colors = sp.get("colors")
            creates = sp.get("creates")
            out_item_id = creates[0] if (creates and len(creates) > 0) else None
            training_cost = sp.get("trainingcost")

            # Reagents
            raw_reagents = sp.get("reagents") or []
            reagents = {}
            for r in raw_reagents:
                if len(r) >= 2:
                    reagents[int(r[0])] = int(r[1])

            # Skip non-crafting skill headers, specializations, and dummy spells (e.g. "Blacksmithing", "Disenchant")
            if not reagents and not out_item_id:
                continue

            # Associated recipe scroll item
            recipe_item = item_by_spell_id.get(spell_id)
            recipe_item_id = recipe_item.get("id") if recipe_item else None
            recipe_item_name = recipe_item.get("name") if recipe_item else None

            # Authoritative minSkill resolution:
            # 1. Starter recipes learned automatically upon learning the profession -> minSkill = 0
            # 2. Item-taught recipes -> recipe_item["skill"] is the authoritative Forever required skill on the scroll
            # 3. Non-item recipes where colors[0] == 0 inflated Wowhead's learnedat to colors[1] (yellow threshold) -> override
            if spell_id in STARTER_RECIPES:
                min_skill = 0
            elif recipe_item and recipe_item.get("skill") and int(recipe_item["skill"]) > 0:
                min_skill = int(recipe_item["skill"])
            elif spell_id in NON_ITEM_SKILL_OVERRIDES:
                min_skill = NON_ITEM_SKILL_OVERRIDES[spell_id]

            # Resolve sources
            sources = []
            raw_sources = sp.get("source") or []

            # 1. Sources from recipe item if taught via item
            if recipe_item:
                item_sources = recipe_item.get("source") or []
                sm_list = recipe_item.get("sourcemore") or []

                for sm in sm_list:
                    sm_type = sm.get("t")
                    sm_id = sm.get("ti")
                    sm_name = sm.get("n", "").strip()
                    z_id = sm.get("z")
                    zone_name = zone_cache.get(str(z_id)) or zone_cache.get(z_id)

                    if sm_type == 1: # NPC
                        npc_loc = npc_cache.get(str(sm_id), {})
                        z = npc_loc.get("mapName") or zone_name
                        is_drop_mob = (
                            sm.get("dd") is not None
                            or sm.get("bd") is not None
                            or sm_id in KNOWN_DROP_MOBS
                        )
                        if is_drop_mob:
                            s_type = "drop"
                        elif sm.get("st") == "vendor" or 5 in item_sources:
                            s_type = "vendor"
                        elif 2 in item_sources:
                            s_type = "drop"
                        else:
                            s_type = sm.get("st") or "trainer" 
                        s_record = {
                            "type": s_type,
                            "name": sm_name.lower(),
                            "npcID": sm_id,
                            "zone": z,
                            "mapID": npc_loc.get("mapID"),
                            "x": npc_loc.get("x"),
                            "y": npc_loc.get("y"),
                        }
                        v_fac = VENDOR_FACTIONS.get(sm_name.lower())
                        if v_fac:
                            s_record["faction"] = v_fac
                        sources.append(s_record)
                    elif sm_type == 2: # GameObject / Cache / Chest
                        s_record = {
                            "type": "object",
                            "name": sm_name.lower() if sm_name else "chest / container",
                            "zone": zone_name,
                        }
                        sources.append(s_record)
                    elif sm_type == 3: # Item container / Pickpocket Lockbox
                        name_lower = sm_name.lower() if sm_name else "container"
                        is_pickpocket = any(k in name_lower for k in ("junkbox", "lockbox", "clippings", "pocket", "strongbox", "footlocker"))
                        s_record = {
                            "type": "pickpocket" if is_pickpocket else "container",
                            "name": name_lower,
                            "zone": zone_name,
                        }
                        sources.append(s_record)
                    elif sm_type == 5: # Quest
                        s_record = {
                            "type": "quest",
                            "name": sm_name.lower(),
                            "questID": sm_id,
                            "zone": zone_name,
                        }
                        sources.append(s_record)
                    elif zone_name:
                        if 5 in item_sources and 2 not in item_sources:
                            s_record = {
                                "type": "vendor",
                                "name": "vendor",
                                "zone": zone_name,
                            }
                        elif 4 in item_sources and 2 not in item_sources:
                            s_record = {
                                "type": "quest",
                                "name": "quest",
                                "zone": zone_name,
                            }
                        else:
                            s_record = {
                                "type": "drop",
                                "name": "zone drop",
                                "zone": zone_name,
                            }
                        sources.append(s_record)


                if not sources:
                    if 5 in item_sources:
                        sources.append({ "type": "vendor", "desc": "vendor" })
                    elif 2 in item_sources:
                        sources.append({ "type": "drop", "desc": "world / creature drop" })
                    elif 4 in item_sources:
                        sources.append({ "type": "quest", "desc": "quest reward" })
                    elif 16 in item_sources:
                        sources.append({ "type": "event", "desc": "world event" })
                    elif 6 in item_sources:
                        sources.append({ "type": "trainer", "desc": "trainer" })
                    else:
                        sources.append({ "type": "vendor" if recipe_item.get("buyprice") else "drop", "desc": "vendor / drop" })
            else:
                # 2. Directly taught by trainer (no scroll)
                s_rec = {
                    "type": "trainer",
                    "desc": "trainer",
                }
                if training_cost and training_cost > 0:
                    s_rec["cost"] = int(training_cost)
                sources.append(s_rec)

            rec_data = {
                "id": spell_id,
                "name": name.lower(),
                "skillID": skill_id,
                "minSkill": min_skill,
                "colors": colors,
                "output": out_item_id,
                "reagents": reagents,
                "recipeItemID": recipe_item_id,
                "recipeItemName": recipe_item_name,
                "sources": sources,
            }

            if spell_id in EVENT_MAP:
                rec_data["isEvent"] = True
                rec_data["event"] = EVENT_MAP[spell_id]

            if spell_id in SPECIALIZATION_RECIPES:
                rec_data["spec"] = SPECIALIZATION_RECIPES[spell_id]
            elif recipe_item_id and str(recipe_item_id) in rep_cache:
                dyn_spec = rep_cache[str(recipe_item_id)].get("spec")
                if dyn_spec:
                    rec_data["spec"] = dyn_spec

            # Reputation recipe enrichment (by spell_id or dynamic rep_cache, avoiding item ID collisions)
            rep_info = REPUTATION_RECIPES.get(spell_id)
            if not rep_info and recipe_item_id and str(recipe_item_id) in rep_cache:
                dyn_rep = rep_cache[str(recipe_item_id)]
                if dyn_rep.get("faction") and dyn_rep.get("standing"):
                    rep_info = {
                        "faction": dyn_rep["faction"],
                        "standing": dyn_rep["standing"],
                    }

            if rep_info:
                rec_data["faction"] = rep_info["faction"]
                rec_data["standing"] = rep_info["standing"]
                matched_vendor = False
                for s in sources:
                    if s.get("type") == "vendor":
                        s["faction"] = rep_info["faction"]
                        s["standing"] = rep_info["standing"]
                        if rep_info.get("tokens"):
                            s["tokens"] = rep_info["tokens"]
                        matched_vendor = True
                if not matched_vendor and rep_info.get("npcName"):
                    s_rec = {
                        "type": "vendor",
                        "name": rep_info["npcName"].lower(),
                        "npcID": rep_info.get("npcID"),
                        "zone": rep_info.get("zone"),
                        "mapID": rep_info.get("mapID"),
                        "x": rep_info.get("x"),
                        "y": rep_info.get("y"),
                        "faction": rep_info["faction"],
                        "standing": rep_info["standing"],
                    }
                    if rep_info.get("tokens"):
                        s_rec["tokens"] = rep_info["tokens"]
                    sources.append(s_rec)

            # Unique encounter mechanics overrides
            if spell_id in UNIQUE_ENCOUNTER_SOURCES:
                sources = list(UNIQUE_ENCOUNTER_SOURCES[spell_id])
                rec_data["sources"] = sources

            norm_n = name.lower()
            prof_candidates.setdefault(norm_n, []).append(rec_data)

        # Select canonical recipe for each unique name in this profession
        for norm_n, candidates in prof_candidates.items():
            if len(candidates) == 1:
                chosen = candidates[0]
            else:
                # Score candidates to select authentic Classic / Forever version
                def candidate_score(c):
                    score = 0
                    sid = c["id"]
                    # Authentic Classic spell IDs (< 100k) or Forever spell IDs (>= 1.2M)
                    if sid < 100000 or sid >= 1200000:
                        score += 10000
                    if c.get("recipeItemID"):
                        score += 2000
                    if c.get("output"):
                        score += 500
                    if c.get("spec"):
                        score += 100
                    if c.get("faction"):
                        score += 100
                    if c.get("sources"):
                        for s in c["sources"]:
                            if s.get("mapID") and s.get("x") is not None:
                                score += 100
                                break
                            elif s.get("name") and s["name"] not in ["trainer", "world / creature drop"]:
                                score += 50
                    return score


                chosen = max(candidates, key=lambda c: (candidate_score(c), -c["id"]))

            sid = chosen["id"]
            unified_recipes[sid] = chosen
            if chosen.get("recipeItemID"):
                item_to_spell[chosen["recipeItemID"]] = sid
            if chosen.get("output"):
                output_to_spell[chosen["output"]] = sid


    # 6. Detailed summary statistics
    source_counts = {"trainer": 0, "vendor": 0, "drop": 0, "quest": 0, "other": 0}
    with_coords = 0
    with_cost = 0
    for r in unified_recipes.values():
        for s in r.get("sources", []):
            st = s.get("type", "other")
            source_counts[st] = source_counts.get(st, 0) + 1
            if s.get("mapID") and s.get("x") is not None:
                with_coords += 1
            if s.get("cost"):
                with_cost += 1

    print("\n--- SFUI Recipe Database Summary ---")
    print(f"Total Crafting Recipes: {len(unified_recipes)}")
    for p in PROFESSIONS:
        count = sum(1 for r in unified_recipes.values() if r["skillID"] == PROFESSIONS[p]["skillID"])
        print(f"  {p:15s}: {count:4d} recipes")
    print("\nSource Breakdown:")
    print(f"  Trainers:                  {source_counts.get('trainer', 0):4d} ({with_cost} with exact training cost)")
    print(f"  Vendors:                   {source_counts.get('vendor', 0):4d}")
    print(f"  Creature / World Drops:    {source_counts.get('drop', 0):4d}")
    print(f"  Quests:                    {source_counts.get('quest', 0):4d}")
    print(f"  With Exact Map Waypoints:  {with_coords:4d}")
    print(f"\nCross-Index Mappings:")
    print(f"  Recipe Scroll Items -> Spells:   {len(item_to_spell):4d}")
    print(f"  Crafted Output Items -> Spells:  {len(output_to_spell):4d}")

    # Check-only mode: compare with existing file and report
    if check_only:
        if os.path.exists(LUA_TARGET):
            size_kb = os.path.getsize(LUA_TARGET) / 1024
            print(f"\n[Check] {os.path.relpath(LUA_TARGET, REPO_ROOT)} exists ({size_kb:.1f} KB).")
        else:
            print(f"\n[Check] {os.path.relpath(LUA_TARGET, REPO_ROOT)} does NOT exist.")
        return

    if dry_run:
        print("\n[Dry Run] Skipping file generation.")
        return

    # 7. Safety Threshold: prevent overwriting good database on network/scraping failure
    if len(unified_recipes) < 1800:
        print(f"Error: Unified recipe count ({len(unified_recipes)}) below safety threshold (1800). Aborting to prevent data corruption.", file=sys.stderr)
        return

    # 8. Write data/recipes_camelot.lua (Atomic write via .tmp file)
    # Pre-index by skillID, pool shared source lists and color tuples, and virtualize recipes via lazy metatable decoding
    skill_to_spells = {}
    source_usage = {}
    color_usage = {}

    for sid, r in unified_recipes.items():
        sk = r["skillID"]
        skill_to_spells.setdefault(sk, []).append(sid)
        if r.get("sources"):
            key = json.dumps(r["sources"], sort_keys=True)
            source_usage[key] = source_usage.get(key, 0) + 1
        if r.get("colors") and len(r["colors"]) == 4:
            ckey = tuple(r["colors"])
            color_usage[ckey] = color_usage.get(ckey, 0) + 1

    # Source pool (pool all unique source lists so every recipe has a clean pool index)
    source_pool = {}  # json_str -> pool_id
    pool_counter = 1
    for key, _ in sorted(source_usage.items(), key=lambda x: -x[1]):
        source_pool[key] = pool_counter
        pool_counter += 1

    # Color pool (pool all unique 4-color threshold tuples)
    color_pool = {}  # tuple -> pool_id
    color_counter = 1
    for ckey, _ in sorted(color_usage.items(), key=lambda x: -x[1]):
        color_pool[ckey] = color_counter
        color_counter += 1

    temp_target = LUA_TARGET + ".tmp"
    print(f"\nWriting {os.path.relpath(temp_target, REPO_ROOT)}...")
    with open(temp_target, "w", encoding="utf-8") as f:
        f.write("local addonName, addon = ...\n")
        f.write("---@diagnostic disable: undefined-global, undefined-field\n")
        f.write("sfui = sfui or {}\n")
        f.write("sfui.recipes_camelot = sfui.recipes_camelot or {}\n\n")
        f.write("-- ══════════════════════════════════════════════════════════════════════════════\n")
        f.write("--  sfui/data/recipes_camelot.lua\n")
        f.write("--  Authoritative Recipe & Source database for Camelot / Classic Forever.\n")
        f.write("--  Generated automatically via scripts/sync-recipes.py from Wowhead Forever.\n")
        f.write("--  Virtualized with lazy metatable decoding to optimize Lua GC heap footprint.\n")
        f.write("-- ══════════════════════════════════════════════════════════════════════════════\n\n")

        # Emit shared source pool
        f.write("-- Shared source tables pool (deduplicated to optimize memory footprint)\n")
        f.write("local SRC_POOL = {\n")
        id_to_sources = {pid: json.loads(key) for key, pid in source_pool.items()}
        for pid in sorted(id_to_sources.keys()):
            sources_list = id_to_sources[pid]
            f.write(f"    [{pid}] = {{\n")
            for s in sources_list:
                parts = [f'type = "{s["type"]}"']
                if s.get("name"):
                    parts.append(f'name = "{escape_lua_str(s["name"])}"')
                if s.get("desc") and s.get("desc") != s.get("type"):
                    parts.append(f'desc = "{escape_lua_str(s["desc"])}"')
                if s.get("cost") and s["cost"] > 0:
                    parts.append(f'cost = {s["cost"]}')
                if s.get("npcID"):
                    parts.append(f'npcID = {s["npcID"]}')
                if s.get("questID"):
                    parts.append(f'questID = {s["questID"]}')
                if s.get("zone"):
                    parts.append(f'zone = "{escape_lua_str(s["zone"])}"')
                if s.get("faction"):
                    parts.append(f'faction = "{escape_lua_str(s["faction"])}"')
                if s.get("standing"):
                    parts.append(f'standing = "{escape_lua_str(s["standing"])}"')
                if s.get("tokens"):
                    parts.append(f'tokens = "{escape_lua_str(s["tokens"])}"')
                if s.get("mapID") and s["mapID"] > 0:
                    parts.append(f'mapID = {s["mapID"]}')
                    if s.get("x") is not None and s.get("y") is not None:
                        x, y = s["x"], s["y"]
                        if 0.0 <= x <= 1.0 and 0.0 <= y <= 1.0:
                            parts.append(f'x = {x:.4f}, y = {y:.4f}')
                f.write(f'        {{ {", ".join(parts)} }},\n')
            f.write("    },\n")
        f.write("}\n\n")

        # Emit shared color pool
        f.write("-- Shared color threshold tables pool (deduplicated to optimize memory footprint)\n")
        f.write("local COLOR_POOL = {\n")
        id_to_colors = {cid: ctuple for ctuple, cid in color_pool.items()}
        for cid in sorted(id_to_colors.keys()):
            c = id_to_colors[cid]
            f.write(f"    [{cid}] = {{ {c[0]}, {c[1]}, {c[2]}, {c[3]} }},\n")
        f.write("}\n\n")

        # Emit raw compact recipes: { name, skillID, minSkill, colorPoolIdx, output, recipeItemID, srcPoolIdx, reagentStr, extra }
        f.write("-- Compact recipe tuples: { name, skillID, minSkill, colorPoolIdx, output, recipeItemID, srcPoolIdx, reagentStr, extra }\n")
        f.write("local RAW = {\n")
        for sid in sorted(unified_recipes.keys()):
            r = unified_recipes[sid]
            name = escape_lua_str(r["name"])
            sk = r["skillID"]
            min_sk = r["minSkill"] if r["minSkill"] is not None else -1
            col_idx = color_pool.get(tuple(r["colors"])) if r.get("colors") and len(r["colors"]) == 4 else 0
            out_id = r["output"] or 0
            rec_item_id = r["recipeItemID"] or 0
            src_key = json.dumps(r["sources"], sort_keys=True) if r.get("sources") else None
            src_idx = source_pool.get(src_key, 0) if src_key else 0

            # Reagents compact string
            if r.get("reagents"):
                reag_str = ",".join(f"{k}:{v}" for k, v in sorted(r["reagents"].items()))
            else:
                reag_str = ""

            # Extra metadata fields (spec, faction, standing, event)
            extra_parts = []
            if r.get("isEvent"):
                extra_parts.append('isEvent = true')
            if r.get("event"):
                extra_parts.append(f'event = "{escape_lua_str(r["event"])}"')
            if r.get("spec"):
                extra_parts.append(f'spec = "{escape_lua_str(r["spec"])}"')
            if r.get("faction"):
                extra_parts.append(f'faction = "{escape_lua_str(r["faction"])}"')
            if r.get("standing"):
                extra_parts.append(f'standing = "{escape_lua_str(r["standing"])}"')

            extra_str = f", {{ {', '.join(extra_parts)} }}" if extra_parts else ""
            if reag_str or extra_str:
                reag_param = f', "{reag_str}"'
            else:
                reag_param = ""

            f.write(f'    [{sid}] = {{ "{name}", {sk}, {min_sk}, {col_idx}, {out_id}, {rec_item_id}, {src_idx}{reag_param}{extra_str} }},\n')
        f.write("}\n\n")

        # Decoder & Lazy Metatable Accessor
        f.write("""local tonumber = tonumber
local pairs = pairs
local next = next
local setmetatable = setmetatable

local decodedCache = {}

local function decode_recipe(sid, raw)
    if not raw then return nil end
    local reagents
    local rStr = raw[8]
    if rStr and rStr ~= "" then
        reagents = {}
        for pair in rStr:gmatch("([^,]+)") do
            local itemID, count = pair:match("^(%d+):(%d+)$")
            if itemID then
                reagents[tonumber(itemID)] = tonumber(count)
            end
        end
    end

    local rec = {
        id           = sid,
        name         = raw[1],
        skillID      = raw[2],
        minSkill     = (raw[3] and raw[3] >= 0) and raw[3] or nil,
        colors       = (raw[4] and raw[4] > 0) and COLOR_POOL[raw[4]] or nil,
        output       = (raw[5] and raw[5] > 0) and raw[5] or nil,
        recipeItemID = (raw[6] and raw[6] > 0) and raw[6] or nil,
        sources      = (raw[7] and raw[7] > 0) and SRC_POOL[raw[7]] or nil,
        reagents     = reagents,
    }

    local extra = raw[9]
    if extra then
        for k, v in pairs(extra) do
            rec[k] = v
        end
    end

    decodedCache[sid] = rec
    return rec
end

sfui.recipes_camelot._raw = RAW
sfui.recipes_camelot.num_recipes = """ + str(len(unified_recipes)) + """
sfui.recipes_camelot.recipes = setmetatable(decodedCache, {
    __index = function(t, sid)
        local raw = RAW[sid]
        if raw then
            return decode_recipe(sid, raw)
        end
        return nil
    end,
})

--- Iterator across all recipes without needing to decode all entries up front
function sfui.recipes_camelot.IterateRecipes()
    local sid = nil
    return function()
        sid = next(RAW, sid)
        if sid then
            return sid, sfui.recipes_camelot.recipes[sid]
        end
    end
end

""")

        # Item mapping (scroll -> spellID)
        f.write("sfui.recipes_camelot.items = {\n")
        for iid in sorted(item_to_spell.keys()):
            f.write(f"    [{iid}] = {item_to_spell[iid]},\n")
        f.write("}\n\n")

        # Output mapping (crafted item -> spellID)
        f.write("sfui.recipes_camelot.outputs = {\n")
        for oid in sorted(output_to_spell.keys()):
            f.write(f"    [{oid}] = {output_to_spell[oid]},\n")
        f.write("}\n\n")

        # Pre-indexed skill mapping (skillID -> spellIDs list)
        f.write("sfui.recipes_camelot.by_skill = {\n")
        for sk in sorted(skill_to_spells.keys()):
            sids = sorted(skill_to_spells[sk])
            f.write(f"    [{sk}] = {{ {', '.join(str(s) for s in sids)} }},\n")
        f.write("}\n")

    # 8.1 Validate syntax with luac before atomically swapping
    print("Validating Lua syntax...")
    try:
        subprocess.run(["luac", "-p", temp_target], check=True, capture_output=True, text=True)
    except (subprocess.CalledProcessError, FileNotFoundError) as e:
        err_msg = getattr(e, "stderr", str(e))
        print(f"Error: Generated Lua failed syntax validation: {err_msg}", file=sys.stderr)
        if os.path.exists(temp_target):
            os.remove(temp_target)
        return

    import filecmp
    if os.path.exists(LUA_TARGET) and filecmp.cmp(temp_target, LUA_TARGET, shallow=False):
        os.remove(temp_target)
        file_size_kb = os.path.getsize(LUA_TARGET) / 1024
        print(f"No changes in {os.path.relpath(LUA_TARGET, REPO_ROOT)} ({file_size_kb:.1f} KB, already up to date).")
    else:
        # Atomic rename (POSIX safe)
        os.replace(temp_target, LUA_TARGET)
        file_size_kb = os.path.getsize(LUA_TARGET) / 1024
        print(f"Atomically updated {os.path.relpath(LUA_TARGET, REPO_ROOT)} successfully ({file_size_kb:.1f} KB).")

if __name__ == "__main__":
    parser = argparse.ArgumentParser(description="Synchronize recipe database from Wowhead Forever.")
    parser.add_argument("--refresh", action="store_true", help="Force re-fetching all pages from Wowhead.")
    parser.add_argument("--professions", type=str, help="Comma-separated list of professions to sync.")
    parser.add_argument("--skip-npcs", action="store_true", help="Skip fetching NPC map coordinates.")
    parser.add_argument("--dry-run", action="store_true", help="Parse and log without modifying files.")
    parser.add_argument("--check", action="store_true", help="Check database status without writing files.")
    parser.add_argument("--verbose", action="store_true", help="Enable verbose log output.")
    parser.add_argument("--enrich-rep", action="store_true", help="Fetch tooltip XML for reputation and specialization requirements.")
    args = parser.parse_args()

    profs = [p.strip().lower() for p in args.professions.split(",")] if args.professions else None
    sync(prof_list=profs, refresh=args.refresh, skip_npcs=args.skip_npcs, dry_run=args.dry_run, verbose=args.verbose, check_only=args.check, enrich_rep=args.enrich_rep)
