#!/usr/bin/env python3
"""
Import & synchronize ForeverDungeonJournal (FDJ) data into SFUI:
  - data/dj_camelot.lua (bosses, items, trash drops, quests, notes, xp, breadcrumbs, boxContents, bossSummonHowto, sharedLoot, questChains, questCoords)
  - data/dj_maps_camelot.lua (boss pins, transitions/gates, in-dungeon quest pins, 17 turn-in spots)
  - sfui_dungeon_maps/data/dungeon_position_camelot.lua (trilateration calibration tables)
  - sfui_dungeon_maps/data/walknet_camelot.lua (world road/terrain/hostile routing graph + solver)

Usage:
  python3 scripts/import_fdj_data.py             # apply full import & repack
  python3 scripts/import_fdj_data.py --diff-json # print JSON diff summary (read-only)
"""

import argparse
import json
import os
import re
import subprocess
import sys
import tempfile
from pathlib import Path

REPO_ROOT = Path("/home/james/projects/sfui")
FDJ_ROOT = Path("/home/james/Games/World of Warcraft/_forever_/Interface/AddOns/ForeverDungeonJournal")
DJ_CAMELOT_PATH = REPO_ROOT / "data" / "dj_camelot.lua"
DJ_MAPS_PATH = REPO_ROOT / "data" / "dj_maps_camelot.lua"
DM_POS_OUT = REPO_ROOT / "sfui_dungeon_maps" / "data" / "dungeon_position_camelot.lua"
DM_WALKNET_OUT = REPO_ROOT / "sfui_dungeon_maps" / "data" / "walknet_camelot.lua"
DM_TOC_PATH = REPO_ROOT / "sfui_dungeon_maps" / "sfui_dungeon_maps.toc"

sys.path.insert(0, str(REPO_ROOT / "scripts"))
import pack_dj_camelot  # noqa: E402

FDJ_TO_SFUI_ID = {
    "Alcaz Prison": "alcaz_prison",
    "Blackfathom Deeps": "blackfathom_deeps",
    "Blackmaw Hold": "blackmaw_hold",
    "Blackrock Depths": "blackrock_depths",
    "City of Dalaran": "city_of_dalaran",
    "Dire Maul: East": "dire_maul_east",
    "Dire Maul: North": "dire_maul_north",
    "Dire Maul: West": "dire_maul_west",
    "Excavation Site: Wetlands": "excavation_site_wetlands",
    "Gnomeregan": "gnomeregan",
    "Hall of Thanes": "hall_of_thanes",
    "Krol'dok Stronghold": "kroldok_stronghold",
    "Lower Blackrock Spire": "lower_blackrock_spire",
    "Maraudon": "maraudon",
    "Ragefire Chasm": "ragefire_chasm",
    "Razorfen Downs": "razorfen_downs",
    "Razorfen Kraul": "razorfen_kraul",
    "Ruins of Lordaeron": "ruins_of_lordaeron",
    "Scarlet Monastery: Armory": "scarlet_monastery_armory",
    "Scarlet Monastery: Cathedral": "scarlet_monastery_cathedral",
    "Scarlet Monastery: Graveyard": "scarlet_monastery_graveyard",
    "Scarlet Monastery: Library": "scarlet_monastery_library",
    "Scholomance": "scholomance",
    "Shadowfang Keep": "shadowfang_keep",
    "Shaper's Terrace": "shapers_terrace",
    "Stratholme: Living": "stratholme_main",
    "Stratholme: Undead": "stratholme_main",
    "Sunken Temple": "sunken_temple",
    "The Deadmines": "the_deadmines",
    "The Drowned City": "the_drowned_city",
    "The Stockade": "the_stockade",
    "Uldaman": "uldaman",
    "Upper Blackrock Spire": "upper_blackrock_spire",
    "Wailing Caverns": "wailing_caverns",
    "Zul'Farrak": "zulfarrak",
}

SFUI_ID_TO_NAME = {
    "alcaz_prison": "Alcaz Prison",
    "blackfathom_deeps": "Blackfathom Deeps",
    "blackmaw_hold": "Blackmaw Hold",
    "blackrock_depths": "Blackrock Depths",
    "city_of_dalaran": "City of Dalaran",
    "dire_maul_east": "Dire Maul: East",
    "dire_maul_north": "Dire Maul: North",
    "dire_maul_west": "Dire Maul: West",
    "excavation_site_wetlands": "Excavation Site: Wetlands",
    "gnomeregan": "Gnomeregan",
    "hall_of_thanes": "Hall of Thanes",
    "kroldok_stronghold": "Krol'dok Stronghold",
    "lower_blackrock_spire": "Lower Blackrock Spire",
    "maraudon": "Maraudon",
    "ragefire_chasm": "Ragefire Chasm",
    "razorfen_downs": "Razorfen Downs",
    "razorfen_kraul": "Razorfen Kraul",
    "ruins_of_lordaeron": "Ruins of Lordaeron",
    "scarlet_monastery_armory": "Scarlet Monastery: Armory",
    "scarlet_monastery_cathedral": "Scarlet Monastery: Cathedral",
    "scarlet_monastery_graveyard": "Scarlet Monastery: Graveyard",
    "scarlet_monastery_library": "Scarlet Monastery: Library",
    "scholomance": "Scholomance",
    "shadowfang_keep": "Shadowfang Keep",
    "shapers_terrace": "Shaper's Terrace",
    "stratholme_main": "Stratholme",
    "sunken_temple": "Sunken Temple",
    "the_deadmines": "The Deadmines",
    "the_drowned_city": "The Drowned City",
    "the_stockade": "The Stockade",
    "uldaman": "Uldaman",
    "upper_blackrock_spire": "Upper Blackrock Spire",
    "wailing_caverns": "Wailing Caverns",
    "zulfarrak": "Zul'Farrak",
}

LUA_EXTRACT = r"""
_G.GetLocale = function() return "enUS" end
_G.UnitFactionGroup = function() return "Alliance", "Alliance" end
_G.UnitClass = function() return "Warrior", "WARRIOR", 1 end
_G.CreateFrame = function()
    local f = {}
    setmetatable(f, { __index = function() return function() end end })
    return f
end
_G.C_Timer = { After = function() end }
_G.hooksecurefunc = function() end
_G.SlashCmdList = {}

local FDJ = {}
_G.ForeverDungeonJournal_NS = FDJ

local FDJ_ROOT = "__FDJ_ROOT__"
local function load_fdj(rel)
    local fn, err = loadfile(FDJ_ROOT .. "/" .. rel)
    if not fn then
        io.stderr:write("LOAD ERR " .. rel .. ": " .. tostring(err) .. "\n")
        return
    end
    local ok, rerr = pcall(fn, "ForeverDungeonJournal", FDJ)
    if not ok then
        io.stderr:write("RUN ERR " .. rel .. ": " .. tostring(rerr) .. "\n")
    end
end

for _, f in ipairs({
    "Core/Bootstrap.lua",
    "Localization/Localization.lua",
    "Localization/Content_NewDungeons.lua",
    "Data/Dungeons.lua",
    "Data/SharedLoot.lua",
    "Data/DungeonEntrances.lua",
    "Data/DungeonRoutes.lua",
    "Data/Bosses.lua",
    "Data/QuestMaps.lua",
    "Data/ArrowNpcIds.lua",
    "Data/QuestChains.lua",
    "Data/QuestRewards.lua",
    "Data/QuestShareability.lua",
    "Data/QuestUpdates.lua",
    "Data/Breadcrumbs.lua",
    "Data/DungeonAliases.lua",
    "Data/RunLogWings.lua",
    "Data/RunLogEncounters.lua",
    "Systems/MapMarkers.lua",
    "Systems/OnyxiaAttunement.lua",
    "Systems/Tier05Chain.lua",
    "Systems/TierSets.lua",
    "Systems/BossSummon.lua",
    "Systems/BossFactionTag.lua",
}) do
    load_fdj(f)
end

-- Extract FDJ.DUNGEON_MAPS block from Core/Journal.lua
do
    local jf = io.open(FDJ_ROOT .. "/Core/Journal.lua", "r")
    local jtxt = jf:read("*a")
    jf:close()
    local s = jtxt:find("FDJ%.DUNGEON_MAPS%s*=%s*{")
    local e = jtxt:find("FDJ%.RenderMapLinks%s*=", s)
    if s and e then
        local fn = loadstring("local FDJ = ...\n" .. jtxt:sub(s, e - 1))
        if fn then pcall(fn, FDJ) end
    end
end

-- Load current sfui data
_G.sfui = { isRetail = false }
dofile("__DJ_CAMELOT__")
dofile("__DJ_MAPS__")

-- Force-decode all lazy tables on sfui
for _, listName in ipairs({ "dungeons", "raids" }) do
    for _, d in ipairs(_G.sfui.dj_camelot[listName] or {}) do
        local _ = d.entrance
        local __ = d.extraEntrances
        local ___ = d.bosses
        local ____ = d.quests
    end
end
do
    -- Trigger lazy questCoords decode for all existing keys + FDJ keys
    local qcoords = _G.sfui.dj_camelot.questCoords
    local mt = getmetatable(qcoords)
    if mt and type(mt.__index) == "function" and debug and debug.getupvalue then
        for idx = 1, 5 do
            local uname, uval = debug.getupvalue(mt.__index, idx)
            if not uname then break end
            if type(uval) == "table" then
                local ks = {}
                for k in pairs(uval) do ks[#ks + 1] = k end
                for _, k in ipairs(ks) do local _ = qcoords[k] end
            end
        end
    end
    for qid in pairs(FDJ.QUEST_START_MAPS or {}) do
        local _ = qcoords[qid]
    end
end
local sfui_maps_decoded = {}
for _, listName in ipairs({ "dungeons", "raids" }) do
    for _, d in ipairs(_G.sfui.dj_camelot[listName] or {}) do
        local m = _G.sfui.dj_camelot.maps[d.id]
        if m then sfui_maps_decoded[d.id] = m end
    end
end
local sfui_qpins_decoded = {}
for _, listName in ipairs({ "dungeons", "raids" }) do
    for _, d in ipairs(_G.sfui.dj_camelot[listName] or {}) do
        local qp = _G.sfui.dj_camelot.mapQuestPins[d.id]
        if qp then sfui_qpins_decoded[d.id] = qp end
    end
end

local function json_str(s)
    s = tostring(s)
    s = s:gsub("\\", "\\\\"):gsub('"', '\\"'):gsub("\r", "\\r"):gsub("\n", "\\n"):gsub("\t", "\\t")
    return '"' .. s .. '"'
end

local function is_array(t)
    local n = #t
    local cnt = 0
    for k in pairs(t) do
        if type(k) ~= "number" or k < 1 or k > n or math.floor(k) ~= k then return false end
        cnt = cnt + 1
    end
    return cnt == n
end

local function to_json(v, seen)
    seen = seen or {}
    local tv = type(v)
    if v == nil then return "null"
    elseif tv == "boolean" then return v and "true" or "false"
    elseif tv == "number" then
        if v ~= v or v == math.huge or v == -math.huge then return "null" end
        return tostring(v)
    elseif tv == "string" then return json_str(v)
    elseif tv == "table" then
        if seen[v] then return "null" end
        seen[v] = true
        if next(v) == nil then seen[v] = nil; return "[]" end
        if is_array(v) then
            local p = {}
            for i = 1, #v do p[i] = to_json(v[i], seen) end
            seen[v] = nil
            return "[" .. table.concat(p, ",") .. "]"
        else
            local keys = {}
            for k in pairs(v) do
                if type(k) == "string" or type(k) == "number" then
                    keys[#keys + 1] = tostring(k)
                end
            end
            table.sort(keys)
            local p = {}
            for _, ks in ipairs(keys) do
                local val = v[ks]
                if val == nil then val = v[tonumber(ks)] end
                if type(val) ~= "function" and type(val) ~= "userdata" and type(val) ~= "thread" then
                    p[#p + 1] = json_str(ks) .. ":" .. to_json(val, seen)
                end
            end
            seen[v] = nil
            return "{" .. table.concat(p, ",") .. "}"
        end
    end
    return "null"
end

-- Sanitize FDJ tables so no circular or function fields exist
local fdj_db_clean = {}
for dn, d in pairs(FDJ.DB or {}) do
    local bosses = {}
    for _, b in ipairs(d.bosses or {}) do
        local items = {}
        for _, it in ipairs(b.loot or {}) do
            local id = type(it) == "table" and (it[1] or it.id) or it
            if id then items[#items + 1] = tonumber(id) end
        end
        local npcID = tonumber(b.npcID)
        local displayId = tonumber(b.displayId)
            or (npcID and FDJ.STATIC_DISPLAY_IDS and tonumber(FDJ.STATIC_DISPLAY_IDS[npcID]))
            or nil
        local lvl = b.level or (FDJ.BOSS_LEVELS and FDJ.BOSS_LEVELS[dn] and FDJ.BOSS_LEVELS[dn][b.name])
        bosses[#bosses + 1] = {
            name = b.name,
            displayId = displayId,
            npcID = npcID,
            level = lvl and tostring(lvl) or nil,
            items = items,
            rare = b.rare and true or nil,
            isTrash = (b.name and b.name:lower():find("trash") ~= nil) or nil,
            factionOnly = b.factionOnly,
            summonItem = tonumber(b.summonItem),
            spawnQuest = type(b.spawnQuest) == "table" and tonumber(b.spawnQuest.quest) or tonumber(b.spawnQuest),
            summonChain = type(b.summonChain) == "table" and tonumber(b.summonChain.quest) or tonumber(b.summonChain),
        }
    end
    local quests = {}
    for _, q in ipairs(d.quests or {}) do
        local ritems = {}
        for _, ri in ipairs(q.rewardItems or {}) do
            local id = type(ri) == "table" and (ri[1] or ri.id) or ri
            if id then ritems[#ritems + 1] = tonumber(id) end
        end
        quests[#quests + 1] = {
            id = tonumber(q.id),
            name = q.name,
            level = tonumber(q.level),
            minLevel = tonumber(q.requires or q.minLevel),
            faction = q.faction,
            pickup = q.pickup,
            turnin = q.turnin,
            pickedUpInDungeon = q.pickedUpInDungeon,
            shareable = q.shareable,
            objective = q.objective,
            rewardItems = ritems,
            rewardSummary = q.rewardSummary,
            prereqId = tonumber(q.requires),
            note = q.note,
            xp = tonumber(q.liveXPFallback),
            races = q.races,
            walkthrough = q.walkthrough,
        }
    end
    fdj_db_clean[dn] = {
        bosses = bosses,
        quests = quests,
        isRaid = d.isRaid,
    }
end

-- Extract Tier 0.5 chains cleanly (keyed by "Alliance_CLASS" / "Horde_CLASS")
local tier05_chains = {}
for _, q in ipairs((FDJ.DB["Tier 0.5"] and FDJ.DB["Tier 0.5"].quests) or {}) do
    if q.id and FDJ.QUEST_PREREQ_CHAINS and FDJ.QUEST_PREREQ_CHAINS[q.id] then
        local steps = {}
        for _, st in ipairs(FDJ.QUEST_PREREQ_CHAINS[q.id]) do
            local det = (FDJ.QUEST_PREREQ_DETAILS and FDJ.QUEST_PREREQ_DETAILS[st.id]) or {}
            steps[#steps + 1] = {
                id = tonumber(st.id),
                name = st.name or det.name,
                pickup = st.pickup or det.pickup,
                turnin = st.turnin or det.turnin,
                objective = st.objective or det.objective,
                note = st.note or det.note,
                minLevel = tonumber(st.minLevel or det.requires),
                coords = FDJ.QUEST_START_MAPS and FDJ.QUEST_START_MAPS[st.id] or nil,
            }
        end
        tier05_chains[tostring(q.id)] = {
            finalQuestID = tonumber(q.id),
            faction = q.faction,
            steps = steps,
        }
    end
end

-- Extract Mallet of Zul'Farrak and Cozy Sleeping Bag chains
local mallet_q = FDJ.DB["Mallet of Zul'Farrak"] and FDJ.DB["Mallet of Zul'Farrak"].quests and FDJ.DB["Mallet of Zul'Farrak"].quests[1]
local sleeping_bag_steps = {}
if FDJ.DB["Cozy Sleeping Bag"] and FDJ.DB["Cozy Sleeping Bag"].quests and FDJ.DB["Cozy Sleeping Bag"].quests[1] then
    local csb = FDJ.DB["Cozy Sleeping Bag"].quests[1]
    for _, st in ipairs((FDJ.QUEST_PREREQ_CHAINS and FDJ.QUEST_PREREQ_CHAINS[csb.id]) or {}) do
        local det = (FDJ.QUEST_PREREQ_DETAILS and FDJ.QUEST_PREREQ_DETAILS[st.id]) or {}
        sleeping_bag_steps[#sleeping_bag_steps + 1] = {
            id = tonumber(st.id),
            name = st.name or det.name,
            pickup = st.pickup or det.pickup,
            objective = st.objective or det.objective,
            note = st.note or det.note,
            coords = FDJ.QUEST_START_MAPS and FDJ.QUEST_START_MAPS[st.id] or nil,
        }
    end
end

print(to_json({
    fdj = {
        db = fdj_db_clean,
        dungeonMaps = FDJ.DUNGEON_MAPS or {},
        mapQuestPins = FDJ.MAP_QUEST_PINS or {},
        turninSpots = FDJ.TURNIN_SPOTS or {},
        questStartMaps = FDJ.QUEST_START_MAPS or {},
        breadcrumbs = FDJ.QUEST_BREADCRUMBS or {},
        xpFallback = FDJ.FOREVER_QUEST_XP_FALLBACK or {},
        shareability = FDJ.QUEST_SHAREABILITY_AUDIT or {},
        boxContents = FDJ.BOX_CONTENTS or {},
        tier05Last = FDJ.TIER05_LAST or {},
        tier05Chains = tier05_chains,
        malletQuest = mallet_q,
        sleepingBagSteps = sleeping_bag_steps,
    },
    sfui = {
        dungeons = _G.sfui.dj_camelot.dungeons,
        raids = _G.sfui.dj_camelot.raids,
        questCoords = _G.sfui.dj_camelot.questCoords,
        encounterBosses = _G.sfui.dj_camelot.encounterBosses,
        maps = sfui_maps_decoded,
        mapQuestPins = sfui_qpins_decoded,
        turninSpots = _G.sfui.dj_camelot.turninSpots,
    },
}))
"""


def parse_boss_summon_howto() -> dict:
    """Parse HOWTO step lists and fallback names from FDJ Systems/BossSummon.lua."""
    bs_path = FDJ_ROOT / "Systems" / "BossSummon.lua"
    if not bs_path.exists():
        return {}
    txt = bs_path.read_text(encoding="utf-8", errors="ignore")
    result = {}
    # Extract [itemID] = { enUS = { "..." } }
    for m in re.finditer(r"\[(\d+)\]\s*=\s*\{\s*enUS\s*=\s*\{(.*?)\}", txt, re.S):
        item_id = m.group(1)
        lines = re.findall(r'"([^"]+)"', m.group(2))
        if lines:
            result[item_id] = [ln.lower() for ln in lines]
    return result


def parse_shared_loot() -> dict:
    """Parse SharedLoot.lua cross-dungeon items cleanly via Lua."""
    sl_path = FDJ_ROOT / "Data" / "SharedLoot.lua"
    if not sl_path.exists():
        return {}
    # FDJ.DB entries already receive SharedLoot items during FDJ load; also preserve a lookup map
    txt = sl_path.read_text(encoding="utf-8", errors="ignore")
    out = {}
    for m in re.finditer(r"\{\s*(\d+)\s*,\s*\"([^\"]+)\"", txt):
        out[m.group(1)] = m.group(2).lower()
    return out


def load_extracted_data() -> dict:
    code = (
        LUA_EXTRACT.replace("__FDJ_ROOT__", str(FDJ_ROOT))
        .replace("__DJ_CAMELOT__", str(DJ_CAMELOT_PATH))
        .replace("__DJ_MAPS__", str(DJ_MAPS_PATH))
    )
    with tempfile.NamedTemporaryFile("w", suffix=".lua", delete=False) as tf:
        tf.write(code)
        tp = tf.name
    try:
        res = subprocess.run(["lua5.1", tp], capture_output=True, text=True, check=True)
    finally:
        os.unlink(tp)
    data = json.loads(res.stdout)
    data["fdj"]["bossSummonHowto"] = parse_boss_summon_howto()
    data["fdj"]["sharedLoot"] = parse_shared_loot()
    return data


QUEST_MINIMAP_TEX = {
    709: "uldamanExcavation",
    1360: "uldamanCommon",
    7029: "maraudonVylestem",
    7041: "maraudonVylestem",
}

BLACKMAW_FLOOR_MAP = {1: 1, 2: 2, 3: 1, 4: 3, 5: 4, 6: 5, 7: 6}

TRANSITION_KEY_LABELS = {
    "MAP_GATE": "open with krol'dok key",
    "MAP_JANDICE": "jandice barov",
    "MAP_RAS_FROSTWHISPER": "ras frostwhisper",
    "MAP_SWIM_LEVEL": "swim underwater to next level",
    "MAP_JUMP_LEVEL": "jump down to floor 2",
    "MAP_ELEVATOR_LEVEL": "elevator to next floor",
    "MAP_SWIM_HERE": "swim underwater here for atal'byzal (floor 2)",
    "MAP_SHARK_EXIT": "shark exit (danger) — go to floor 1",
    "MAP_SAFE_EXIT": "safe exit — go to floor 1",
    "MAP_WREX_KEYRING": "open with wrex's keyring for floor 2",
    "MAP_RFK_VINE": "vine path",
}


def map_fdj_floor(fdj_name: str, floor: int) -> int:
    if fdj_name == "Stratholme: Undead":
        return floor + 1
    if fdj_name == "Blackmaw Hold":
        return BLACKMAW_FLOOR_MAP.get(floor, floor)
    return floor


def norm_boss_name(s: str) -> str:
    return re.sub(r"[^a-z0-9]", "", (s or "").lower())


def lc_str(val):
    return val.lower() if isinstance(val, str) else val


def compute_diff_summary(data: dict) -> dict:
    fdj = data["fdj"]
    sfui = data["sfui"]

    sfui_by_id = {}
    for lst in (sfui["dungeons"], sfui["raids"]):
        for d in lst:
            sfui_by_id[d["id"]] = d

    new_boss_items = []
    new_trash_items = 0
    new_quests = []
    updated_notes = 0
    updated_xp = 0

    for fdj_name, did in FDJ_TO_SFUI_ID.items():
        fd = fdj["db"].get(fdj_name)
        sd = sfui_by_id.get(did)
        if not fd or not sd:
            continue
        sb_items = set()
        sb_by_norm = {}
        for b in sd.get("bosses") or []:
            sb_by_norm[norm_boss_name(b.get("name"))] = b
            for it in b.get("items") or []:
                sb_items.add(it)
        for fb in fd.get("bosses") or []:
            bname = fb.get("name") or ""
            is_trash = bool(fb.get("isTrash")) or ("trash" in bname.lower())
            for it in fb.get("items") or []:
                if it not in sb_items:
                    if is_trash:
                        new_trash_items += 1
                    else:
                        new_boss_items.append({"dungeon": did, "boss": bname, "item": it})
        sq_map = {q["id"]: q for q in (sd.get("quests") or []) if q.get("id")}
        for fq in fd.get("quests") or []:
            qid = fq.get("id")
            if not qid:
                continue
            if qid not in sq_map:
                new_quests.append({"dungeon": did, "id": qid, "name": fq.get("name")})
            else:
                sq = sq_map[qid]
                if fq.get("note") and not sq.get("note"):
                    updated_notes += 1
                xp_val = fq.get("xp") or fdj["xpFallback"].get(str(qid))
                if xp_val and not sq.get("xp"):
                    updated_xp += 1

    # Map pins diff
    new_map_bosses = []
    new_map_transitions = []
    new_map_qpins = []
    for fdj_name, did in FDJ_TO_SFUI_ID.items():
        fm = fdj["dungeonMaps"].get(fdj_name)
        sm = sfui["maps"].get(did)
        if fm and sm:
            sb_names = {norm_boss_name(b.get("name")) for b in (sm.get("bosses") or [])}
            for fb in fm.get("bosses") or []:
                if norm_boss_name(fb.get("name")) not in sb_names:
                    new_map_bosses.append({"dungeon": did, "name": fb.get("name")})
            if len(fm.get("transitions") or []) > len(sm.get("transitions") or []):
                new_map_transitions.append({"dungeon": did, "fdj": len(fm.get("transitions") or []), "sfui": len(sm.get("transitions") or [])})
        fqpins = fdj["mapQuestPins"].get(fdj_name) or []
        sqpins = sfui["mapQuestPins"].get(did) or []
        if len(fqpins) > len(sqpins):
            new_map_qpins.append({"dungeon": did, "fdj": len(fqpins), "sfui": len(sqpins)})

    new_qcoords = sum(1 for qid in fdj["questStartMaps"] if str(qid) not in sfui["questCoords"])
    new_turnins = max(0, len(fdj["turninSpots"]) - len(sfui["turninSpots"]))

    return {
        "new_boss_items": len(new_boss_items),
        "new_boss_item_samples": new_boss_items[:15],
        "new_trash_items": new_trash_items,
        "new_quests": new_quests,
        "updated_quest_notes": updated_notes,
        "updated_quest_xp": updated_xp,
        "new_map_bosses": new_map_bosses,
        "new_map_transitions": new_map_transitions,
        "new_map_qpins": new_map_qpins,
        "new_quest_coords": new_qcoords,
        "new_turnin_spots": new_turnins,
        "box_contents_count": len(fdj["boxContents"]),
    }


def merge_dj_camelot(data: dict) -> dict:
    fdj = data["fdj"]
    sfui = data["sfui"]

    # Build normalized boss name & dungeon lookup
    sfui_by_id = {}
    for lst in (sfui["dungeons"], sfui["raids"]):
        for d in lst:
            sfui_by_id[d["id"]] = d

    # Boss name aliases between FDJ and sfui
    BOSS_ALIAS = {
        "kinggordok": "kinggordokchorush",
        "theldren": "ringoflaw",
    }

    for fdj_name, did in FDJ_TO_SFUI_ID.items():
        fd = fdj["db"].get(fdj_name)
        sd = sfui_by_id.get(did)
        if not fd or not sd:
            continue

        bosses = sd.setdefault("bosses", [])
        by_norm = {norm_boss_name(b.get("name")): b for b in bosses}

        # Ensure Trash Drops exists if FDJ has it; merge all non-trash bosses + items
        for fb in fd.get("bosses") or []:
            bname = fb.get("name") or ""
            bn = norm_boss_name(bname)
            is_trash = bool(fb.get("isTrash")) or ("trash" in bname.lower())
            target = by_norm.get(bn) or by_norm.get(BOSS_ALIAS.get(bn, ""))

            if target is None:
                # Special handling: King Gordok tribute/cache or Secret Safe or Crimson Hammersmith or Trash Drops
                if bn in ("kinggordok",):
                    target = by_norm.get("kinggordokchorush")
                if target is None:
                    new_b = {
                        "name": bname.lower() if is_trash else bname,
                        "displayId": fb.get("displayId"),
                        "npcID": fb.get("npcID"),
                        "level": fb.get("level"),
                        "items": list(dict.fromkeys(fb.get("items") or [])),
                        "rare": fb.get("rare"),
                    }
                    if is_trash:
                        new_b["isTrash"] = True
                        new_b["name"] = "Trash Drops"
                    bosses.append(new_b)
                    by_norm[bn] = new_b
                    target = new_b
            else:
                # Merge any missing items into existing boss (preserving sfui order + dropRates)
                existing_items = target.setdefault("items", [])
                seen_it = set(existing_items)
                for it in fb.get("items") or []:
                    if it not in seen_it:
                        existing_items.append(it)
                        seen_it.add(it)
                if not target.get("displayId") and fb.get("displayId"):
                    target["displayId"] = fb["displayId"]
                if not target.get("level") and fb.get("level"):
                    target["level"] = fb["level"]

            # Apply summon/faction/spawn metadata
            if fb.get("factionOnly"):
                target["factionOnly"] = fb["factionOnly"]
            if fb.get("summonItem"):
                target["summonItem"] = fb["summonItem"]
            if fb.get("spawnQuest"):
                target["spawnQuest"] = fb["spawnQuest"]
            if fb.get("summonChain"):
                target["summonChain"] = fb["summonChain"]
            if is_trash:
                target["isTrash"] = True

        # Keep Trash Drops at the very end of the boss list
        non_trash = [b for b in bosses if not b.get("isTrash")]
        trash_list = [b for b in bosses if b.get("isTrash")]
        sd["bosses"] = non_trash + trash_list

        # Merge quests
        quests = sd.setdefault("quests", [])
        q_by_id = {q["id"]: q for q in quests if q.get("id")}
        for fq in fd.get("quests") or []:
            qid = fq.get("id")
            if not qid:
                continue
            xp_val = fq.get("xp") or fdj["xpFallback"].get(str(qid))
            bc_raw = fdj["breadcrumbs"].get(str(qid)) or []
            bc_list = [[int(x["id"]), str(x.get("name") or "").lower()] for x in bc_raw if x.get("id")]
            note_val = lc_str(fq.get("note"))
            minimap_val = QUEST_MINIMAP_TEX.get(qid)

            sq = q_by_id.get(qid)
            if sq is None:
                # Only append if not already matched under Stratholme Living/Undead or valid new quest
                new_q = {
                    "id": qid,
                    "name": fq.get("name"),
                    "level": fq.get("level"),
                    "minLevel": fq.get("minLevel"),
                    "faction": fq.get("faction"),
                    "pickup": fq.get("pickup"),
                    "turnin": fq.get("turnin"),
                    "pickedUpInDungeon": fq.get("pickedUpInDungeon"),
                    "shareable": fq.get("shareable") if fq.get("shareable") is not None else fdj["shareability"].get(str(qid)),
                    "objective": fq.get("objective"),
                    "rewardItems": fq.get("rewardItems") or [],
                    "rewardSummary": fq.get("rewardSummary"),
                    "hasPrereq": bool(fq.get("prereqId")) or None,
                    "prereqId": fq.get("prereqId"),
                    "races": fq.get("races"),
                    "note": note_val,
                    "xp": int(xp_val) if xp_val else None,
                    "breadcrumbs": bc_list or None,
                    "minimapTex": minimap_val,
                }
                quests.append(new_q)
                q_by_id[qid] = new_q
            else:
                if note_val and not sq.get("note"):
                    sq["note"] = note_val
                if xp_val and not sq.get("xp"):
                    sq["xp"] = int(xp_val)
                if bc_list and not sq.get("breadcrumbs"):
                    sq["breadcrumbs"] = bc_list
                if minimap_val:
                    sq["minimapTex"] = minimap_val

    # Merge questCoords
    qcoords = sfui["questCoords"]
    for qid_s, qc in fdj["questStartMaps"].items():
        if qid_s not in qcoords and isinstance(qc, dict) and qc.get("mapID"):
            qcoords[qid_s] = {
                "mapID": int(qc["mapID"]),
                "x": round(float(qc["x"]), 4),
                "y": round(float(qc["y"]), 4),
                "label": lc_str(qc.get("label")),
                "detail": lc_str(qc.get("detail")),
                "targetName": qc.get("targetName"),
            }

    # Build Tier 0.5 faction -> class -> chain data
    t05_by_faction = {"Alliance": {}, "Horde": {}}
    for faction, cls_map in (fdj.get("tier05Last") or {}).items():
        if faction not in t05_by_faction or not isinstance(cls_map, dict):
            continue
        for cls_name, final_qid in cls_map.items():
            c_data = fdj["tier05Chains"].get(str(final_qid))
            if not c_data:
                continue
            steps_out = []
            for st in c_data.get("steps") or []:
                sc = st.get("coords")
                steps_out.append({
                    "id": st.get("id"),
                    "name": lc_str(st.get("name")),
                    "pickup": lc_str(st.get("pickup")),
                    "turnin": lc_str(st.get("turnin")),
                    "objective": lc_str(st.get("objective")),
                    "note": lc_str(st.get("note")),
                    "minLevel": st.get("minLevel"),
                    "mapID": int(sc["mapID"]) if sc and sc.get("mapID") else None,
                    "x": round(float(sc["x"]), 4) if sc and sc.get("x") is not None else None,
                    "y": round(float(sc["y"]), 4) if sc and sc.get("y") is not None else None,
                    "targetName": sc.get("targetName") if sc else None,
                })
            t05_by_faction[faction][cls_name] = {
                "finalQuestID": c_data.get("finalQuestID"),
                "steps": steps_out,
            }

    # Build Mallet of Zul'Farrak chain steps
    mallet_steps = [
        {
            "id": 9241,
            "kind": "item",
            "name": "loot sacred mallet from qiaga the keeper",
            "location": "altar of zul, the hinterlands",
            "note": "qiaga the keeper and morta'gya the keeper are level 50 elites at the top of altar of zul; everyone in the group can loot a sacred mallet.",
            "mapID": 1425,
            "x": 0.486,
            "y": 0.680,
            "targetName": "Qiaga the Keeper",
        },
        {
            "id": 9240,
            "kind": "item",
            "name": "forge mallet of zul'farrak at jintha'alor altar",
            "location": "top altar of jintha'alor, the hinterlands",
            "note": "use the sacred mallet at the altar at the very top of jintha'alor (can be used in combat). one mallet in the group summons gahz'rilla forever.",
            "mapID": 1425,
            "x": 0.585,
            "y": 0.775,
            "targetName": "Altar of Jintha'Alor",
        },
        {
            "id": 2770,
            "kind": "quest",
            "name": "summon gahz'rilla inside zul'farrak",
            "location": "gong of zul'farrak, gahz'rilla's pool",
            "note": "ring the gong with the mallet of zul'farrak to summon gahz'rilla.",
            "dungeon": "zulfarrak",
        },
    ]

    sleeping_bag_out = []
    for st in fdj.get("sleepingBagSteps") or []:
        sc = st.get("coords")
        sleeping_bag_out.append({
            "id": st.get("id"),
            "name": lc_str(st.get("name")),
            "pickup": lc_str(st.get("pickup")),
            "objective": lc_str(st.get("objective")),
            "note": lc_str(st.get("note")),
            "mapID": int(sc["mapID"]) if sc and sc.get("mapID") else None,
            "x": round(float(sc["x"]), 4) if sc and sc.get("x") is not None else None,
            "y": round(float(sc["y"]), 4) if sc and sc.get("y") is not None else None,
        })

    return {
        "dungeons": sfui["dungeons"],
        "raids": sfui["raids"],
        "questCoords": qcoords,
        "encounterBosses": sfui["encounterBosses"],
        "boxContents": {str(k): v for k, v in (fdj.get("boxContents") or {}).items()},
        "bossSummonHowto": fdj.get("bossSummonHowto") or {},
        "sharedLoot": fdj.get("sharedLoot") or {},
        "questChains": {
            "tier05": t05_by_faction,
            "mallet_zf": mallet_steps,
            "sleeping_bag": sleeping_bag_out,
        },
    }


def lua_lit(v) -> str:
    return pack_dj_camelot.lua_val(v)


def merge_dj_maps_camelot(data: dict) -> None:
    """Update data/dj_maps_camelot.lua preserving RAW_ROUTES, instanceToDungeon, and sfui exclusives."""
    fdj = data["fdj"]
    sfui_maps = data["sfui"]["maps"]
    sfui_qpins = data["sfui"]["mapQuestPins"]

    # Build quick boss npc/display lookup from merged dj_camelot
    boss_info_by_did = {}
    for lst in (data["sfui"]["dungeons"], data["sfui"]["raids"]):
        for d in lst:
            m = {}
            for b in d.get("bosses") or []:
                m[norm_boss_name(b.get("name"))] = b
            boss_info_by_did[d["id"]] = m

    # Group FDJ dungeon names by SFUI dungeon ID (e.g. Stratholme Living + Undead -> stratholme_main)
    did_to_fdj_names = {}
    for fdj_name, did in FDJ_TO_SFUI_ID.items():
        did_to_fdj_names.setdefault(did, []).append(fdj_name)

    # Merge FDJ.DUNGEON_MAPS into sfui_maps
    for did, fdj_names in did_to_fdj_names.items():
        sm = sfui_maps.get(did)
        if not sm:
            continue

        # Boss pins
        sb_list = sm.setdefault("bosses", [])
        sb_norms = {norm_boss_name(b.get("name")) for b in sb_list}
        for fdj_name in fdj_names:
            fm = fdj["dungeonMaps"].get(fdj_name)
            if not fm:
                continue
            for fb in fm.get("bosses") or []:
                bname = fb.get("name") or ""
                bn = norm_boss_name(bname)
                if bn not in sb_norms:
                    bmeta = boss_info_by_did.get(did, {}).get(bn, {})
                    sb_list.append({
                        "floor": map_fdj_floor(fdj_name, int(fb.get("floor") or 1)),
                        "name": bname,
                        "x": round(float(fb["x"]), 4),
                        "y": round(float(fb["y"]), 4),
                        "level": bmeta.get("level") or fb.get("level"),
                        "npcID": fb.get("npcID") or bmeta.get("npcID"),
                        "displayId": bmeta.get("displayId"),
                        "targetName": fb.get("npc") or False,
                        "quest": fb.get("quest"),
                        "alt": bool(fb.get("alt")) or None,
                    })
                    sb_norms.add(bn)

        # Transitions & gates: rebuild cleanly from FDJ while preserving existing sfui custom labels/captions/dirs/colors
        fdj_tr_all = []
        for fdj_name in fdj_names:
            fm = fdj["dungeonMaps"].get(fdj_name)
            if not fm:
                continue
            for tr in fm.get("transitions") or []:
                fdj_tr_all.append((fdj_name, tr))

        if fdj_tr_all:
            old_tr = sm.get("transitions") or []
            used_old = set()
            rebuilt_tr = []
            for fdj_name, tr in fdj_tr_all:
                fl = map_fdj_floor(fdj_name, int(tr.get("floor") or 1))
                to_fl = map_fdj_floor(fdj_name, int(tr["to"])) if tr.get("to") else None
                tx, ty = round(float(tr["x"]), 4), round(float(tr["y"]), 4)
                is_gate = isinstance(tr.get("icon"), str) and "MapGate" in tr["icon"]

                # Find closest unused existing sfui transition with matching (floor, to)
                best_idx, best_d = None, 0.25
                for oi, ot in enumerate(old_tr):
                    if oi in used_old:
                        continue
                    ofl = int(ot.get("floor") or 1)
                    oto = int(ot["to"]) if ot.get("to") else None
                    if ofl != fl or oto != to_fl:
                        continue
                    d = ((float(ot["x"]) - tx) ** 2 + (float(ot["y"]) - ty) ** 2) ** 0.5
                    if d < best_d:
                        best_d = d
                        best_idx = oi

                matched = old_tr[best_idx] if best_idx is not None else None
                if best_idx is not None:
                    used_old.add(best_idx)

                lbl = tr.get("label")
                if not lbl:
                    lbl = TRANSITION_KEY_LABELS.get(tr.get("labelKey")) or TRANSITION_KEY_LABELS.get(tr.get("tipKey"))
                if not lbl and matched and matched.get("label"):
                    lbl = matched.get("label")

                rebuilt_tr.append({
                    "floor": fl,
                    "x": tx,
                    "y": ty,
                    "dir": tr.get("dir") or (matched.get("dir") if matched else None),
                    "label": lc_str(lbl),
                    "to": to_fl,
                    "note": True if (tr.get("note") or is_gate) else None,
                    "color": tr.get("color") or (matched.get("color") if matched else None),
                    "caption": lc_str(tr.get("caption") or (matched.get("caption") if matched else None)),
                    "isGate": True if is_gate else None,
                })
            sm["transitions"] = rebuilt_tr

        # In-dungeon quest pins: rebuild cleanly from FDJ while preserving any sfui-exclusive spots
        fdj_qp_all = []
        for fdj_name in fdj_names:
            for qp in fdj["mapQuestPins"].get(fdj_name) or []:
                fdj_qp_all.append((fdj_name, qp))

        if fdj_qp_all:
            old_qp = sfui_qpins.get(did) or []
            rebuilt_qp = []
            fdj_spot_names = set()
            fdj_qids = set()
            spot_name_to_pin = {}

            for fdj_name, qp in fdj_qp_all:
                fl = map_fdj_floor(fdj_name, int(qp.get("floor") or 1))
                qx, qy = round(float(qp["x"]), 4), round(float(qp["y"]), 4)
                spots_out = []
                for sp in qp.get("spots") or []:
                    qs_out = []
                    for qit in sp.get("quests") or []:
                        if qit.get("id"):
                            fdj_qids.add(qit["id"])
                        qs_out.append({
                            "id": qit.get("id"),
                            "name": qit.get("name"),
                            "main": qit.get("main"),
                            "acts": qit.get("acts"),
                            "dungeon": did,
                            "item": qit.get("item"),
                            "itemName": qit.get("itemName"),
                            "textKey": qit.get("textKey"),
                        })
                    sp_name = sp.get("name")
                    if sp_name:
                        fdj_spot_names.add(sp_name)
                    spots_out.append({"name": sp_name, "quests": qs_out})
                if not spots_out:
                    continue
                pin_obj = {"floor": fl, "x": qx, "y": qy, "spots": spots_out}
                rebuilt_qp.append(pin_obj)
                for sp in spots_out:
                    if sp.get("name") and sp["name"] not in spot_name_to_pin:
                        spot_name_to_pin[sp["name"]] = pin_obj

            # Preserve sfui-exclusive spots (e.g. Core Fragment, Private Rocknot in BRD)
            for op in old_qp:
                op_spots = op.get("spots") or []
                exclusive_spots = []
                colocated_target = None
                for sp in op_spots:
                    sp_name = sp.get("name")
                    sp_qids = [q.get("id") for q in (sp.get("quests") or []) if q.get("id")]
                    if sp_name and sp_name in spot_name_to_pin:
                        colocated_target = spot_name_to_pin[sp_name]
                        continue
                    if (sp_name and sp_name in fdj_spot_names) or (sp_qids and all(q in fdj_qids for q in sp_qids)):
                        continue
                    if sp_qids:
                        exclusive_spots.append(sp)
                if exclusive_spots:
                    if colocated_target is not None:
                        existing_names = {s.get("name") for s in colocated_target["spots"]}
                        for esp in exclusive_spots:
                            if esp.get("name") not in existing_names:
                                colocated_target["spots"].append(esp)
                                existing_names.add(esp.get("name"))
                    else:
                        rebuilt_qp.append({
                            "floor": int(op.get("floor") or 1),
                            "x": round(float(op["x"]), 4),
                            "y": round(float(op["y"]), 4),
                            "spots": exclusive_spots,
                        })

            sfui_qpins[did] = rebuilt_qp

    # Read existing dj_maps_camelot.lua and replace RAW_MAPS, RAW_QUEST_PINS, decode_map transitions line, and turninSpots
    orig_txt = DJ_MAPS_PATH.read_text(encoding="utf-8")

    def serialize_map_tex(t: str | None) -> str | None:
        if not t:
            return None
        prefix = "Interface\\AddOns\\sfui_dungeon_maps\\media\\"
        if t.startswith(prefix):
            return "@" + t[len(prefix):]
        return t

    # Format RAW_MAPS
    raw_maps_lines = ["local RAW_MAPS = {"]
    for did in sorted(sfui_maps):
        m = sfui_maps[did]
        raw_maps_lines.append(f"    {did} = {{")
        if m.get("spreadPins"):
            raw_maps_lines.append("        sp = true,")
        # floors
        f_items = []
        for fl in m.get("floors") or []:
            arr = [serialize_map_tex(fl.get("texture")), fl.get("texRight"), fl.get("texBottom"), lc_str(fl.get("name")), fl.get("uiMapID"), fl.get("tiles")]
            while arr and arr[-1] is None:
                arr.pop()
            f_items.append("{ " + ", ".join(lua_lit(x) for x in arr) + " }")
        raw_maps_lines.append("        f = { " + ", ".join(f_items) + " },")
        # entrances
        if m.get("entrances"):
            e_items = []
            for e in m["entrances"]:
                arr = [e.get("floor"), e.get("x"), e.get("y"), e.get("angle"), lc_str(e.get("label")), e.get("color")]
                while arr and arr[-1] is None:
                    arr.pop()
                e_items.append("{ " + ", ".join(lua_lit(x) for x in arr) + " }")
            raw_maps_lines.append("        e = { " + ", ".join(e_items) + " },")
        # transitions
        if m.get("transitions"):
            t_items = []
            for tr in m["transitions"]:
                arr = [tr.get("floor"), tr.get("x"), tr.get("y"), tr.get("dir"), lc_str(tr.get("label")), tr.get("to"), tr.get("note"), tr.get("color"), lc_str(tr.get("caption")), tr.get("isGate")]
                while arr and arr[-1] is None:
                    arr.pop()
                t_items.append("{ " + ", ".join(lua_lit(x) for x in arr) + " }")
            raw_maps_lines.append("        t = { " + ", ".join(t_items) + " },")
        # links
        if m.get("links"):
            l_items = []
            for lk in m["links"]:
                arr = [lk.get("floor"), lk.get("x"), lk.get("y"), lk.get("to"), lk.get("angle"), lk.get("color")]
                while arr and arr[-1] is None:
                    arr.pop()
                l_items.append("{ " + ", ".join(lua_lit(x) for x in arr) + " }")
            raw_maps_lines.append("        l = { " + ", ".join(l_items) + " },")
        # turnins
        if m.get("turnins"):
            ti_items = []
            for ti in m["turnins"]:
                arr = [ti.get("floor"), ti.get("x"), ti.get("y"), ti.get("npc")]
                while arr and arr[-1] is None:
                    arr.pop()
                ti_items.append("{ " + ", ".join(lua_lit(x) for x in arr) + " }")
            raw_maps_lines.append("        ti = { " + ", ".join(ti_items) + " },")
        # markers
        if m.get("markers"):
            m_items = []
            for mk in m["markers"]:
                arr = [mk.get("floor"), mk.get("n"), mk.get("x"), mk.get("y"), mk.get("statue"), mk.get("flip"), lc_str(mk.get("title")), lc_str(mk.get("body")), mk.get("boss")]
                while arr and arr[-1] is None:
                    arr.pop()
                m_items.append("{ " + ", ".join(lua_lit(x) for x in arr) + " }")
            raw_maps_lines.append("        m = { " + ", ".join(m_items) + " },")
        # bosses
        if m.get("bosses"):
            raw_maps_lines.append("        b = {")
            for b in m["bosses"]:
                tn = b.get("targetName")
                if tn == b.get("name"):
                    tn = False
                arr = [b.get("floor"), b.get("name"), b.get("x"), b.get("y"), b.get("level"), b.get("npcID"), b.get("displayId"), tn, b.get("quest"), b.get("alt")]
                while arr and arr[-1] is None:
                    arr.pop()
                raw_maps_lines.append("            { " + ", ".join(lua_lit(x) for x in arr) + " },")
            raw_maps_lines.append("        },")
        raw_maps_lines.append("    },")
    raw_maps_lines.append("}")
    raw_maps_block = "\n".join(raw_maps_lines)

    # Format RAW_QUEST_PINS
    qpin_lines = ["local RAW_QUEST_PINS = {"]
    for did in sorted(sfui_qpins):
        qlist = sfui_qpins[did]
        if not qlist:
            continue
        qpin_lines.append(f"    {did} = {{")
        for p in qlist:
            spots_s = []
            for sp in p.get("spots") or []:
                qs_s = []
                for qit in sp.get("quests") or []:
                    arr = [qit.get("id"), qit.get("name"), qit.get("main"), qit.get("acts"), qit.get("dungeon"), qit.get("item"), qit.get("itemName"), qit.get("textKey")]
                    while arr and arr[-1] is None:
                        arr.pop()
                    qs_s.append("{ " + ", ".join(lua_lit(x) for x in arr) + " }")
                spots_s.append(f"{{ {lua_lit(sp.get('name'))}, {{ {', '.join(qs_s)} }} }}")
            qpin_lines.append(f"        {{ {int(p.get('floor') or 1)}, {lua_lit(p.get('x'))}, {lua_lit(p.get('y'))}, {{ {', '.join(spots_s)} }} }},")
        qpin_lines.append("    },")
    qpin_lines.append("}")
    qpin_block = "\n".join(qpin_lines)

    # Format turninSpots
    turnin_lines = ["sfui.dj_camelot.turninSpots = {"]
    for ts in fdj.get("turninSpots") or []:
        lbl = lc_str(ts.get("label"))
        tname = ts.get("targetName")
        det = lc_str(ts.get("detail"))
        fields = [f"label = {lua_lit(lbl)}", f"mapID = {int(ts['mapID'])}", f"x = {lua_lit(round(float(ts['x']), 4))}", f"y = {lua_lit(round(float(ts['y']), 4))}"]
        if tname:
            fields.append(f"targetName = {lua_lit(tname)}")
        if det:
            fields.append(f"detail = {lua_lit(det)}")
        turnin_lines.append("    { " + ", ".join(fields) + " },")
    turnin_lines.append("}")
    turnin_block = "\n".join(turnin_lines)

    # Splice blocks cleanly into existing dj_maps_camelot.lua
    new_txt = re.sub(r"local RAW_MAPS = \{.*?\n\}", raw_maps_block, orig_txt, count=1, flags=re.S)
    new_txt = re.sub(r"local RAW_QUEST_PINS = \{.*?\n\}", qpin_block, new_txt, count=1, flags=re.S)
    new_txt = re.sub(r"sfui\.dj_camelot\.turninSpots = \{.*?\n\}", turnin_block, new_txt, count=1, flags=re.S)
    new_txt = new_txt.replace(
        "transitions[i] = { floor = tr[1], x = tr[2], y = tr[3], dir = tr[4], label = tr[5], to = tr[6], note = tr[7], color = tr[8], caption = tr[9] }",
        "transitions[i] = { floor = tr[1], x = tr[2], y = tr[3], dir = tr[4], label = tr[5], to = tr[6], note = tr[7], color = tr[8], caption = tr[9], isGate = tr[10] }",
    )
    DJ_MAPS_PATH.write_text(new_txt, encoding="utf-8")
    subprocess.run(["luac5.1", "-p", str(DJ_MAPS_PATH)], check=True)


def extract_dungeon_position_data() -> None:
    """Extract calibration tables from FDJ Systems/DungeonPosition.lua into sfui_dungeon_maps/data/dungeon_position_camelot.lua."""
    dp_path = FDJ_ROOT / "Systems" / "DungeonPosition.lua"
    src = dp_path.read_text(encoding="utf-8")

    # Extract each table block cleanly using regex from variable declaration to closing brace at column 0
    def grab_block(name: str) -> str:
        m = re.search(rf"^local {name}\s*=\s*\{{(.*?)\n\}}", src, re.M | re.S)
        assert m, f"Missing {name} in DungeonPosition.lua"
        return "{\n" + m.group(1) + "\n}"

    anchors = grab_block("ANCHORS")
    measured = grab_block("MEASURED")
    by_height = grab_block("BY_HEIGHT")
    part_area = grab_block("PART_AREA")
    level_by_place = grab_block("LEVEL_BY_PLACE")
    near = grab_block("NEAR")
    paths = grab_block("PATHS")

    # Remap FDJ display dungeon names in string keys to sfui dungeon IDs
    remap = {
        **FDJ_TO_SFUI_ID,
        "Stratholme": "stratholme_main",
    }

    def remap_names(txt: str) -> str:
        for fdj_n, sid in sorted(remap.items(), key=lambda kv: -len(kv[0])):
            txt = txt.replace(f'["{fdj_n}|', f'["{sid}|')
            txt = txt.replace(f'["{fdj_n}"]', f'["{sid}"]')
        return txt

    out = f"""-- Auto-generated by scripts/import_fdj_data.py from ForeverDungeonJournal/Systems/DungeonPosition.lua
sfui = sfui or {{}}

local ANCHORS = {anchors}

local MEASURED = {remap_names(measured)}

local BY_HEIGHT = {remap_names(by_height)}

local PART_AREA = {remap_names(part_area)}

local LEVEL_BY_PLACE = {remap_names(level_by_place)}

local NEAR = {remap_names(near)}

local PATHS = {remap_names(paths)}

sfui.dungeon_position_data = {{
    ANCHORS = ANCHORS,
    MEASURED = MEASURED,
    BY_HEIGHT = BY_HEIGHT,
    PART_AREA = PART_AREA,
    LEVEL_BY_PLACE = LEVEL_BY_PLACE,
    NEAR = NEAR,
    PATHS = PATHS,
}}
"""
    DM_POS_OUT.parent.mkdir(parents=True, exist_ok=True)
    DM_POS_OUT.write_text(out, encoding="utf-8")
    subprocess.run(["luac5.1", "-p", str(DM_POS_OUT)], check=True)


def extract_walknet_data() -> None:
    """Extract WalkNet graph + solver into sfui_dungeon_maps/data/walknet_camelot.lua under sfui.walknet."""
    wn_data = (FDJ_ROOT / "Data" / "WalkNet.lua").read_text(encoding="utf-8")
    wn_sys = (FDJ_ROOT / "Systems" / "WalkNet.lua").read_text(encoding="utf-8")

    # Strip FDJ header boilerplate from both files and bind to local WN = sfui.walknet
    wn_data_clean = re.sub(r"^.*?if not FDJ then return end\s*", "", wn_data, count=1, flags=re.S)
    wn_sys_clean = re.sub(r"^.*?if not FDJ then return end\s*", "", wn_sys, count=1, flags=re.S)

    wn_data_clean = wn_data_clean.replace("FDJ.", "WN.")
    wn_sys_clean = wn_sys_clean.replace("FDJ.", "WN.")

    header = """-- Auto-generated by scripts/import_fdj_data.py from ForeverDungeonJournal WalkNet
sfui = sfui or {}
sfui.walknet = sfui.walknet or {}
local WN = sfui.walknet
local issecretvalue = (sfui.safety and sfui.safety.issecretvalue) or _G.issecretvalue or function() return false end

"""
    out = header + wn_data_clean + "\n" + wn_sys_clean + "\n"
    # Normalize public aliases on sfui.walknet
    out += """
WN.Aim = WN.WalkNetAim
WN.Yards = WN.WalkNetYards
WN.PlaceZone = WN.WalkNetPlaceZone
WN.Clear = WN.WalkNetClear
WN.Ridge = WN.WalkNetRidge
WN.Water = WN.WalkNetWater
WN.Hostile = WN.WalkNetHostile
"""
    DM_WALKNET_OUT.parent.mkdir(parents=True, exist_ok=True)
    DM_WALKNET_OUT.write_text(out, encoding="utf-8")
    subprocess.run(["luac5.1", "-p", str(DM_WALKNET_OUT)], check=True)


def ensure_dungeon_maps_toc() -> None:
    toc = DM_TOC_PATH.read_text(encoding="utf-8")
    needed = [
        "data/dungeon_maps_camelot.lua [AllowLoadGameType camelot, classic]",
        "data/dungeon_position_camelot.lua [AllowLoadGameType camelot, classic]",
        "data/walknet_camelot.lua [AllowLoadGameType camelot, classic]",
    ]
    changed = False
    for line in needed:
        if line not in toc:
            toc = toc.rstrip() + "\n" + line + "\n"
            changed = True
    if changed:
        DM_TOC_PATH.write_text(toc, encoding="utf-8")


def main() -> None:
    parser = argparse.ArgumentParser(description="Import ForeverDungeonJournal data into SFUI")
    parser.add_argument("--diff-json", action="store_true", help="Print JSON diff summary without modifying files")
    args = parser.parse_args()

    data = load_extracted_data()
    summary = compute_diff_summary(data)

    if args.diff_json:
        print(json.dumps(summary, indent=2))
        return

    print("Diff summary before import:")
    print(f"  +boss items: {summary['new_boss_items']} | +trash items: {summary['new_trash_items']} | +quests: {len(summary['new_quests'])}")
    print(f"  +quest notes: {summary['updated_quest_notes']} | +quest xp: {summary['updated_quest_xp']} | +quest coords: {summary['new_quest_coords']}")
    print(f"  +map bosses: {len(summary['new_map_bosses'])} | +map transitions: {len(summary['new_map_transitions'])} | +turnin spots: {summary['new_turnin_spots']}")

    # 1. Merge & repack data/dj_camelot.lua
    merged_dj = merge_dj_camelot(data)
    out_dj = pack_dj_camelot.generate_lua(merged_dj)
    DJ_CAMELOT_PATH.write_text(out_dj, encoding="utf-8")
    subprocess.run(["luac5.1", "-p", str(DJ_CAMELOT_PATH)], check=True)
    print(f"Updated & packed {DJ_CAMELOT_PATH.relative_to(REPO_ROOT)}")

    # 2. Merge data/dj_maps_camelot.lua
    merge_dj_maps_camelot(data)
    print(f"Updated {DJ_MAPS_PATH.relative_to(REPO_ROOT)}")

    # 3. Extract LoD DungeonPosition & WalkNet into sfui_dungeon_maps/
    extract_dungeon_position_data()
    print(f"Generated {DM_POS_OUT.relative_to(REPO_ROOT)}")
    extract_walknet_data()
    print(f"Generated {DM_WALKNET_OUT.relative_to(REPO_ROOT)}")
    ensure_dungeon_maps_toc()
    print(f"Verified {DM_TOC_PATH.relative_to(REPO_ROOT)}")


if __name__ == "__main__":
    main()
