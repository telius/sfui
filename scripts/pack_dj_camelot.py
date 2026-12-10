#!/usr/bin/env python3
"""Pack data/dj_camelot.lua into compact positional tables with lazy metatable decoding."""

import json
import subprocess
import tempfile
from pathlib import Path

TARGET = Path("/home/james/projects/sfui/sfui_camelot_data/data/dj_camelot.lua")

EXTRACT_LUA = r"""
dofile("__TARGET__")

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

local function to_json(v)
    local tv = type(v)
    if v == nil then return "null"
    elseif tv == "boolean" then return v and "true" or "false"
    elseif tv == "number" then return tostring(v)
    elseif tv == "string" then return json_str(v)
    elseif tv == "table" then
        if next(v) == nil then return "[]" end
        if is_array(v) then
            local p = {}
            for i = 1, #v do p[i] = to_json(v[i]) end
            return "[" .. table.concat(p, ",") .. "]"
        else
            local keys = {}
            for k in pairs(v) do keys[#keys + 1] = tostring(k) end
            table.sort(keys)
            local p = {}
            for _, k in ipairs(keys) do
                local val = v[k]
                if val == nil then val = v[tonumber(k)] end
                p[#p + 1] = json_str(k) .. ":" .. to_json(val)
            end
            return "{" .. table.concat(p, ",") .. "}"
        end
    end
    return "null"
end

print(to_json((function()
    local function force_lazy(tbl)
        if type(tbl) ~= "table" then return tbl end
        local mt = getmetatable(tbl)
        if mt and type(mt.__index) == "function" and debug and debug.getupvalue then
            for idx = 1, 5 do
                local uname, uval = debug.getupvalue(mt.__index, idx)
                if not uname then break end
                if type(uval) == "table" then
                    local ks = {}
                    for k in pairs(uval) do ks[#ks + 1] = k end
                    for _, k in ipairs(ks) do local _ = tbl[k] end
                end
            end
        end
        return tbl
    end
    for _, listName in ipairs({ "dungeons", "raids" }) do
        for _, d in ipairs(sfui.dj_camelot[listName] or {}) do
            local _ = d.entrance
            local __ = d.extraEntrances
            local ___ = d.bosses
            local ____ = d.quests
        end
    end
    return {
        dungeons = sfui.dj_camelot.dungeons,
        raids = sfui.dj_camelot.raids,
        questCoords = force_lazy(sfui.dj_camelot.questCoords),
        encounterBosses = sfui.dj_camelot.encounterBosses,
        boxContents = force_lazy(sfui.dj_camelot.boxContents),
        bossSummonHowto = force_lazy(sfui.dj_camelot.bossSummonHowto),
        sharedLoot = force_lazy(sfui.dj_camelot.sharedLoot),
        questChains = force_lazy(sfui.dj_camelot.questChains),
    }
end)()))
"""


def lua_str(s: str) -> str:
    s = s.replace("\\", "\\\\").replace('"', '\\"').replace("\r", "\\r").replace("\n", "\\n")
    return f'"{s}"'


def lua_val(v) -> str:
    if v is None:
        return "nil"
    if isinstance(v, bool):
        return "true" if v else "false"
    if isinstance(v, int):
        return str(v)
    if isinstance(v, float):
        return f"{v:.6g}" if abs(v) >= 1 else f"{v:g}"
    if isinstance(v, str):
        return lua_str(v)
    if isinstance(v, list):
        return "{ " + ", ".join(lua_val(x) for x in v) + " }" if v else "{}"
    if isinstance(v, dict):
        items = []
        for k, val in v.items():
            if k.isdigit() or (k.startswith("-") and k[1:].isdigit()):
                items.append(f"[{int(k)}] = {lua_val(val)}")
            elif k.isidentifier():
                items.append(f"{k} = {lua_val(val)}")
            else:
                items.append(f"[{lua_str(k)}] = {lua_val(val)}")
        return "{ " + ", ".join(items) + " }" if items else "{}"
    raise TypeError(f"unsupported type: {type(v)}")


def pack_coords(c) -> str:
    if not c:
        return "nil"
    return f"{{ {int(c['mapID'])}, {c['x']}, {c['y']} }}"


def pack_chain_step(s: dict) -> str:
    # { id, name, pickup, minLevel, coordsTuple, isDungeonQuest, acceptOnly, entranceCoordsTuple, pickedUpInDungeon }
    arr = [
        s.get("id"),
        s.get("name"),
        s.get("pickup"),
        s.get("minLevel"),
        "COORDS" if s.get("coords") else None,
        s.get("isDungeonQuest"),
        s.get("acceptOnly"),
        "ECOORDS" if s.get("entranceCoords") else None,
        s.get("pickedUpInDungeon"),
    ]
    while arr and arr[-1] is None:
        arr.pop()
    out = []
    for x in arr:
        if x == "COORDS":
            out.append(pack_coords(s["coords"]))
        elif x == "ECOORDS":
            out.append(pack_coords(s["entranceCoords"]))
        else:
            out.append(lua_val(x))
    return "{ " + ", ".join(out) + " }"


def pack_chain_start(cs) -> str:
    if not cs:
        return "nil"
    # { id, name, pickup, minLevel, faction, coordsTuple }
    arr = [
        cs.get("id"),
        cs.get("name"),
        cs.get("pickup"),
        cs.get("minLevel"),
        cs.get("faction"),
        "COORDS" if cs.get("coords") else None,
    ]
    while arr and arr[-1] is None:
        arr.pop()
    out = []
    for x in arr:
        if x == "COORDS":
            out.append(pack_coords(cs["coords"]))
        else:
            out.append(lua_val(x))
    return "{ " + ", ".join(out) + " }"


def pack_entrance(e: dict) -> str:
    if not e:
        return "nil"
    # { mapID, x, y, label, detail }
    arr = [e.get("mapID"), e.get("x"), e.get("y"), e.get("label"), e.get("detail")]
    while arr and arr[-1] is None:
        arr.pop()
    return "{ " + ", ".join(lua_val(x) for x in arr) + " }"


def pack_boss(b: dict) -> str:
    # { name, displayId, npcID, level, items, dropRates, rare, isTrash, factionOnly, summonItem, spawnQuest, summonChain }
    dr = b.get("dropRates")
    if isinstance(dr, list) and not dr:
        dr = None
    arr = [
        b.get("name"),
        b.get("displayId"),
        b.get("npcID"),
        b.get("level"),
        b.get("items") or [],
        dr,
        b.get("rare"),
        b.get("isTrash") or None,
        b.get("factionOnly"),
        b.get("summonItem"),
        b.get("spawnQuest"),
        b.get("summonChain"),
    ]
    while arr and arr[-1] is None:
        arr.pop()
    return "{ " + ", ".join(lua_val(x) for x in arr) + " }"


def pack_quest(q: dict) -> str:
    # 1..22 positional:
    # 1:id, 2:name, 3:level, 4:minLevel, 5:faction, 6:pickup, 7:turnin,
    # 8:pickedUpInDungeon, 9:shareable, 10:objective, 11:rewardItems, 12:rewardSummary,
    # 13:hasPrereq, 14:prereqId, 15:prereqText, 16:chain, 17:chainStart, 18:races,
    # 19:note, 20:xp, 21:breadcrumbs, 22:minimapTex
    bc = q.get("breadcrumbs")
    if isinstance(bc, list) and not bc:
        bc = None
    arr = [
        q.get("id"),
        q.get("name"),
        q.get("level"),
        q.get("minLevel"),
        q.get("faction"),
        q.get("pickup"),
        q.get("turnin"),
        q.get("pickedUpInDungeon"),
        q.get("shareable"),
        q.get("objective"),
        q.get("rewardItems") or [],
        q.get("rewardSummary"),
        q.get("hasPrereq"),
        q.get("prereqId"),
        q.get("prereqText"),
        "CHAIN" if q.get("chain") else None,
        "CHAINSTART" if q.get("chainStart") else None,
        q.get("races"),
        q.get("note"),
        q.get("xp"),
        bc,
        q.get("minimapTex"),
    ]
    while arr and arr[-1] is None:
        arr.pop()
    out = []
    for x in arr:
        if x == "CHAIN":
            steps = ", ".join(pack_chain_step(st) for st in q["chain"])
            out.append("{ " + steps + " }")
        elif x == "CHAINSTART":
            out.append(pack_chain_start(q["chainStart"]))
        else:
            out.append(lua_val(x))
    return "{ " + ", ".join(out) + " }"


def generate_lua(data: dict) -> str:
    lines = [
        "local addonName, addon = ...",
        "---@diagnostic disable: undefined-global, undefined-field",
        "sfui = sfui or {}",
        "",
        "-- ══════════════════════════════════════════════════════════════════════════════",
        "--  sfui/data/dj_camelot.lua",
        "--  Authoritative Dungeon Journal database for Camelot / Classic Forever client.",
        "--  Packed via scripts/pack_dj_camelot.py with lazy metatable decoding so",
        "--  cold boss/quest/coordinate hash tables allocate only when accessed.",
        "-- ══════════════════════════════════════════════════════════════════════════════",
        "",
        "sfui.dj_camelot = sfui.dj_camelot or {}",
        "",
        "local ipairs, pairs, tonumber, type, rawset, setmetatable = _G.ipairs, _G.pairs, _G.tonumber, _G.type, _G.rawset, _G.setmetatable",
        "",
        "local RAW_DETAILS = {",
    ]

    for lst_name in ("dungeons", "raids"):
        for d in data[lst_name]:
            did = d["id"]
            ent = pack_entrance(d.get("entrance"))
            ext = d.get("extraEntrances")
            if ext:
                ext_s = "{ " + ", ".join(pack_entrance(e) for e in ext) + " }"
            else:
                ext_s = "nil"
            lines.append(f"    [{lua_str(did)}] = {{")
            lines.append(f"        e = {ent},")
            if ext:
                lines.append(f"        ee = {ext_s},")
            bosses = d.get("bosses") or []
            if bosses:
                lines.append("        b = {")
                for b in bosses:
                    lines.append(f"            {pack_boss(b)},")
                lines.append("        },")
            else:
                lines.append("        b = {},")
            quests = d.get("quests") or []
            if quests:
                lines.append("        q = {")
                for q in quests:
                    lines.append(f"            {pack_quest(q)},")
                lines.append("        },")
            else:
                lines.append("        q = {},")
            lines.append("    },")
    lines.append("}")
    lines.append("")

    # Decode functions
    lines.extend([
        "local function decode_coords(c)",
        "    if not c then return nil end",
        "    return { mapID = c[1], x = c[2], y = c[3] }",
        "end",
        "",
        "local function decode_entrance(e)",
        "    if not e then return nil end",
        "    return { mapID = e[1], x = e[2], y = e[3], label = e[4], detail = e[5] }",
        "end",
        "",
        "local function decode_chain_step(s)",
        "    return {",
        "        id                = s[1],",
        "        name              = s[2],",
        "        pickup            = s[3],",
        "        minLevel          = s[4],",
        "        coords            = decode_coords(s[5]),",
        "        isDungeonQuest    = s[6],",
        "        acceptOnly        = s[7],",
        "        entranceCoords    = decode_coords(s[8]),",
        "        pickedUpInDungeon = s[9],",
        "    }",
        "end",
        "",
        "local function decode_chain_start(cs)",
        "    if not cs then return nil end",
        "    return {",
        "        id       = cs[1],",
        "        name     = cs[2],",
        "        pickup   = cs[3],",
        "        minLevel = cs[4],",
        "        faction  = cs[5],",
        "        coords   = decode_coords(cs[6]),",
        "    }",
        "end",
        "",
        "local function decode_boss(b)",
        "    return {",
        "        name        = b[1],",
        "        displayId   = b[2],",
        "        npcID       = b[3],",
        "        level       = b[4],",
        "        items       = b[5],",
        "        dropRates   = b[6],",
        "        rare        = b[7],",
        "        isTrash     = b[8],",
        "        factionOnly = b[9],",
        "        summonItem  = b[10],",
        "        spawnQuest  = b[11],",
        "        summonChain = b[12],",
        "    }",
        "end",
        "",
        "local function decode_quest(q)",
        "    local chain = nil",
        "    if q[16] then",
        "        chain = {}",
        "        for i = 1, #q[16] do",
        "            chain[i] = decode_chain_step(q[16][i])",
        "        end",
        "    end",
        "    return {",
        "        id                = q[1],",
        "        name              = q[2],",
        "        level             = q[3],",
        "        minLevel          = q[4],",
        "        faction           = q[5],",
        "        pickup            = q[6],",
        "        turnin            = q[7],",
        "        pickedUpInDungeon = q[8],",
        "        shareable         = q[9],",
        "        objective         = q[10],",
        "        rewardItems       = q[11],",
        "        rewardSummary     = q[12],",
        "        hasPrereq         = q[13],",
        "        prereqId          = q[14],",
        "        prereqText        = q[15],",
        "        chain             = chain,",
        "        chainStart        = decode_chain_start(q[17]),",
        "        races             = q[18],",
        "        note              = q[19],",
        "        xp                = q[20],",
        "        breadcrumbs       = q[21],",
        "        minimapTex        = q[22],",
        "    }",
        "end",
        "",
        "local DUNGEON_MT = {",
        "    __index = function(self, key)",
        "        if key ~= 'entrance' and key ~= 'extraEntrances' and key ~= 'bosses' and key ~= 'quests' then",
        "            return nil",
        "        end",
        "        local raw = RAW_DETAILS[self.id]",
        "        if not raw then return nil end",
        "        rawset(self, 'entrance', decode_entrance(raw.e))",
        "        if raw.ee then",
        "            local ext = {}",
        "            for i = 1, #raw.ee do ext[i] = decode_entrance(raw.ee[i]) end",
        "            rawset(self, 'extraEntrances', ext)",
        "        end",
        "        local bosses = {}",
        "        for i = 1, #(raw.b or {}) do bosses[i] = decode_boss(raw.b[i]) end",
        "        rawset(self, 'bosses', bosses)",
        "        local quests = {}",
        "        for i = 1, #(raw.q or {}) do quests[i] = decode_quest(raw.q[i]) end",
        "        rawset(self, 'quests', quests)",
        "        RAW_DETAILS[self.id] = nil",
        "        if key == 'entrance' then return self.entrance",
        "        elseif key == 'extraEntrances' then return self.extraEntrances",
        "        elseif key == 'bosses' then return bosses",
        "        else return quests end",
        "    end",
        "}",
        "",
        "local function make_stubs(list)",
        "    for i = 1, #list do setmetatable(list[i], DUNGEON_MT) end",
        "    return list",
        "end",
        "",
    ])

    def emit_stub_list(var_name: str, items: list[dict]) -> None:
        lines.append(f"{var_name} = make_stubs({{")
        for d in items:
            parts = [
                f"id = {lua_val(d['id'])}",
                f"name = {lua_val(d['name'])}",
                f"level = {lua_val(d['level'])}",
            ]
            if d.get("minLevel") is not None:
                parts.append(f"minLevel = {int(d['minLevel'])}")
            if d.get("maxLevel") is not None:
                parts.append(f"maxLevel = {int(d['maxLevel'])}")
            if d.get("zone") is not None:
                parts.append(f"zone = {lua_val(d['zone'])}")
            if d.get("icon") is not None:
                parts.append(f"icon = {lua_val(d['icon'])}")
            if d.get("iconStr") is not None:
                parts.append(f"iconStr = {lua_val(d['iconStr'])}")
            if d.get("category") is not None:
                parts.append(f"category = {lua_val(d['category'])}")
            lines.append("    { " + ", ".join(parts) + " },")
        lines.append("})")
        lines.append("")

    emit_stub_list("sfui.dj_camelot.dungeons", data["dungeons"])
    emit_stub_list("sfui.dj_camelot.raids", data["raids"])

    # Lazy questCoords
    lines.append("-- Packed Quest Coordinates { mapID, x, y, label, detail, targetName } decoded lazily")
    lines.append("local RAW_QUEST_COORDS = {")
    for qid_s in sorted(data["questCoords"].keys(), key=lambda x: int(x)):
        qc = data["questCoords"][qid_s]
        arr = [qc.get("mapID"), qc.get("x"), qc.get("y"), qc.get("label"), qc.get("detail"), qc.get("targetName")]
        while arr and arr[-1] is None:
            arr.pop()
        lines.append(f"    [{int(qid_s)}] = {{ {', '.join(lua_val(x) for x in arr)} }},")
    lines.append("}")
    lines.append("")
    lines.extend([
        "local decodedQuestCoords = {}",
        "sfui.dj_camelot.questCoords = setmetatable(decodedQuestCoords, {",
        "    __index = function(t, k)",
        "        local raw = RAW_QUEST_COORDS[k]",
        "        if not raw then return nil end",
        "        local dec = { mapID = raw[1], x = raw[2], y = raw[3], label = raw[4], detail = raw[5], targetName = raw[6] }",
        "        t[k] = dec",
        "        RAW_QUEST_COORDS[k] = nil",
        "        return dec",
        "    end,",
        "})",
        "",
        "function sfui.dj_camelot.GetQuestCoords(questID)",
        "    if not questID then return nil end",
        "    local tbl = sfui.dj_camelot.questCoords",
        "    return tbl and tbl[questID]",
        "end",
        "",
    ])

    # encounterBosses
    lines.append("sfui.dj_camelot.encounterBosses = {")
    for eid_s in sorted(data["encounterBosses"].keys(), key=lambda x: int(x)):
        pair = data["encounterBosses"][eid_s]
        lines.append(f"    [{int(eid_s)}] = {{ {lua_val(pair[0])}, {lua_val(pair[1])} }},")
    lines.append("}")
    lines.append("")

    # Extra lazy-loaded FDJ tables (boxContents, bossSummonHowto, sharedLoot, questChains)
    def emit_lazy_table(key_name: str, val_dict) -> None:
        if not val_dict:
            lines.append(f"sfui.dj_camelot.{key_name} = {{}}")
            lines.append("")
            return
        raw_name = f"RAW_{key_name.upper()}"
        lines.append(f"local {raw_name} = {lua_val(val_dict)}")
        lines.extend([
            f"sfui.dj_camelot.{key_name} = setmetatable({{}}, {{",
            "    __index = function(t, k)",
            f"        local v = {raw_name}[k]",
            "        if v == nil then return nil end",
            "        rawset(t, k, v)",
            f"        {raw_name}[k] = nil",
            "        return v",
            "    end,",
            "})",
            "",
        ])

    emit_lazy_table("boxContents", data.get("boxContents") or {})
    emit_lazy_table("bossSummonHowto", data.get("bossSummonHowto") or {})
    emit_lazy_table("sharedLoot", data.get("sharedLoot") or {})
    emit_lazy_table("questChains", data.get("questChains") or {})

    # Reverse Lookup & Query Helpers (scan RAW_DETAILS without forcing full dungeon decoding until needed!)
    lines.extend([
        "-- ══════════════════════════════════════════════════════════════════════════════",
        "--  Reverse Lookup & Query Helpers",
        "-- ══════════════════════════════════════════════════════════════════════════════",
        "",
        "local dungeonNameCache  = nil",
        "local itemDungeonIndex  = nil",
        "local itemSourceCache   = {}",
        "local questIDIndex      = nil",
        "local questDungeonCache = {}",
        "local dungeonByIDCache  = nil",
        "",
        "local function NormalizeName(str)",
        "    if not str then return \"\" end",
        "    return str:lower():gsub(\"[^%a%d]\", \"\")",
        "end",
        "",
        "local function EnsureDungeonByID()",
        "    if dungeonByIDCache then return end",
        "    dungeonByIDCache = {}",
        "    for i = 1, 2 do",
        "        local list = (i == 1) and sfui.dj_camelot.dungeons or sfui.dj_camelot.raids or {}",
        "        for _, dungeon in ipairs(list) do",
        "            if dungeon.id then dungeonByIDCache[dungeon.id] = dungeon end",
        "        end",
        "    end",
        "end",
        "",
        "local function BuildDungeonNameCache()",
        "    if dungeonNameCache then return end",
        "    dungeonNameCache = {}",
        "    local dungeons = sfui.dj_camelot.dungeons or {}",
        "    local raids = sfui.dj_camelot.raids or {}",
        "    for i = 1, 2 do",
        "        local list = (i == 1) and dungeons or raids",
        "        for _, dungeon in ipairs(list) do",
        "            if dungeon.id then",
        "                dungeonNameCache[dungeon.id:lower()] = dungeon",
        "                local normID = NormalizeName(dungeon.id)",
        "                if normID ~= \"\" then",
        "                    dungeonNameCache[normID] = dungeon",
        "                end",
        "            end",
        "            if dungeon.name then",
        "                dungeonNameCache[NormalizeName(dungeon.name)] = dungeon",
        "            end",
        "        end",
        "    end",
        "end",
        "",
        "local function BuildItemSourceIndex()",
        "    if itemDungeonIndex then return end",
        "    itemDungeonIndex = {}",
        "    for i = 1, 2 do",
        "        local list = (i == 1) and (sfui.dj_camelot.dungeons or {}) or (sfui.dj_camelot.raids or {})",
        "        for _, dungeon in ipairs(list) do",
        "            local did = dungeon.id",
        "            local raw = RAW_DETAILS[did]",
        "            if raw and raw.b then",
        "                for bIdx = 1, #raw.b do",
        "                    local isTrash = raw.b[bIdx][8] == true",
        "                    local items = raw.b[bIdx][5]",
        "                    if items then",
        "                        for k = 1, #items do",
        "                            local itemID = items[k]",
        "                            local rawID = type(itemID) == 'table' and (itemID.id or itemID[1]) or itemID",
        "                            local numID = tonumber(rawID)",
        "                            if numID and (not itemDungeonIndex[numID] or (not isTrash and itemDungeonIndex[numID][3])) then",
        "                                itemDungeonIndex[numID] = { did, bIdx, isTrash }",
        "                            end",
        "                        end",
        "                    end",
        "                end",
        "            else",
        "                local bosses = rawget(dungeon, 'bosses') or {}",
        "                for bIdx = 1, #bosses do",
        "                    local isTrash = bosses[bIdx].isTrash == true",
        "                    local items = bosses[bIdx].items or {}",
        "                    for k = 1, #items do",
        "                        local itemID = items[k]",
        "                        local rawID = type(itemID) == 'table' and (itemID.id or itemID[1]) or itemID",
        "                        local numID = tonumber(rawID)",
        "                        if numID and (not itemDungeonIndex[numID] or (not isTrash and itemDungeonIndex[numID][3])) then",
        "                            itemDungeonIndex[numID] = { did, bIdx, isTrash }",
        "                        end",
        "                    end",
        "                end",
        "            end",
        "        end",
        "    end",
        "end",
        "",
        "local SOURCE_MT = {",
        "    __index = function(self, k)",
        "        if k == 'boss' then",
        "            local d = self.dungeon",
        "            local b = d and d.bosses and d.bosses[self._bIdx] or nil",
        "            rawset(self, 'boss', b)",
        "            return b",
        "        end",
        "    end",
        "}",
        "",
        "function sfui.dj_camelot.GetItemSource(itemID)",
        "    if not itemID then return nil end",
        "    local id = tonumber(itemID)",
        "    if not id then return nil end",
        "    local cached = itemSourceCache[id]",
        "    if cached ~= nil then return cached or nil end",
        "    BuildItemSourceIndex()",
        "    local ref = itemDungeonIndex[id]",
        "    if not ref then",
        "        itemSourceCache[id] = false",
        "        return nil",
        "    end",
        "    EnsureDungeonByID()",
        "    local did, bIdx = ref[1], ref[2]",
        "    local d = dungeonByIDCache[did]",
        "    if not d then",
        "        itemSourceCache[id] = false",
        "        return nil",
        "    end",
        "    local raw = RAW_DETAILS[did]",
        "    local bName, bDisp",
        "    if raw and raw.b and raw.b[bIdx] then",
        "        bName = raw.b[bIdx][1]",
        "        bDisp = raw.b[bIdx][2]",
        "    else",
        "        local b = d.bosses and d.bosses[bIdx]",
        "        bName = b and b.name",
        "        bDisp = b and b.displayId",
        "    end",
        "    local entry = setmetatable({",
        "        dungeonID     = d.id,",
        "        dungeonName   = d.name,",
        "        bossName      = bName,",
        "        bossDisplayId = bDisp,",
        "        dungeon       = d,",
        "        _bIdx         = bIdx,",
        "    }, SOURCE_MT)",
        "    itemSourceCache[id] = entry",
        "    return entry",
        "end",
        "",
        "function sfui.dj_camelot.GetDungeonByName(name)",
        "    if not name or name == \"\" then return nil end",
        "    BuildDungeonNameCache()",
        "    local low = name:lower()",
        "    if dungeonNameCache[low] then",
        "        return dungeonNameCache[low]",
        "    end",
        "    local norm = NormalizeName(name)",
        "    if dungeonNameCache[norm] then",
        "        return dungeonNameCache[norm]",
        "    end",
        "    for key, d in pairs(dungeonNameCache) do",
        "        if key:find(norm, 1, true) or norm:find(key, 1, true) then",
        "            return d",
        "        end",
        "    end",
        "    return nil",
        "end",
        "",
        "local function BuildQuestIDIndex()",
        "    if questIDIndex then return end",
        "    questIDIndex = {}",
        "    for i = 1, 2 do",
        "        local list = (i == 1) and (sfui.dj_camelot.dungeons or {}) or (sfui.dj_camelot.raids or {})",
        "        for _, dungeon in ipairs(list) do",
        "            local did = dungeon.id",
        "            local raw = RAW_DETAILS[did]",
        "            if raw and raw.q then",
        "                for qIdx = 1, #raw.q do",
        "                    local rq = raw.q[qIdx]",
        "                    local qID = tonumber(rq[1])",
        "                    if qID and not questIDIndex[qID] then questIDIndex[qID] = { did, qIdx } end",
        "                    local ch = rq[16]",
        "                    if ch then",
        "                        for sIdx = 1, #ch do",
        "                            local sID = tonumber(ch[sIdx][1])",
        "                            if sID and not questIDIndex[sID] then questIDIndex[sID] = { did, qIdx, sIdx } end",
        "                        end",
        "                    end",
        "                    local cs = rq[17]",
        "                    if cs and cs[1] then",
        "                        local csID = tonumber(cs[1])",
        "                        if csID and not questIDIndex[csID] then questIDIndex[csID] = { did, qIdx, -1 } end",
        "                    end",
        "                end",
        "            else",
        "                local qs = rawget(dungeon, 'quests') or {}",
        "                for qIdx = 1, #qs do",
        "                    local q = qs[qIdx]",
        "                    local qID = tonumber(q.id)",
        "                    if qID and not questIDIndex[qID] then questIDIndex[qID] = { did, qIdx } end",
        "                    if q.chain then",
        "                        for sIdx = 1, #q.chain do",
        "                            local sID = tonumber(q.chain[sIdx].id)",
        "                            if sID and not questIDIndex[sID] then questIDIndex[sID] = { did, qIdx, sIdx } end",
        "                        end",
        "                    end",
        "                    if q.chainStart and q.chainStart.id then",
        "                        local csID = tonumber(q.chainStart.id)",
        "                        if csID and not questIDIndex[csID] then questIDIndex[csID] = { did, qIdx, -1 } end",
        "                    end",
        "                end",
        "            end",
        "        end",
        "    end",
        "end",
        "",
        "function sfui.dj_camelot.GetQuestDungeon(questID)",
        "    if not questID then return nil end",
        "    local id = tonumber(questID)",
        "    if not id then return nil end",
        "    local cached = questDungeonCache[id]",
        "    if cached ~= nil then return cached or nil end",
        "    BuildQuestIDIndex()",
        "    local ref = questIDIndex[id]",
        "    if not ref then",
        "        questDungeonCache[id] = false",
        "        return nil",
        "    end",
        "    EnsureDungeonByID()",
        "    local d = dungeonByIDCache[ref[1]]",
        "    local q = d and d.quests and d.quests[ref[2]]",
        "    if not (d and q) then",
        "        questDungeonCache[id] = false",
        "        return nil",
        "    end",
        "    local s = nil",
        "    if ref[3] then",
        "        s = (ref[3] == -1) and q.chainStart or (q.chain and q.chain[ref[3]])",
        "    end",
        "    local entry = { dungeon = d, quest = q, step = s }",
        "    questDungeonCache[id] = entry",
        "    return entry",
        "end",
        "",
        "function sfui.dj_camelot.IsDungeonQuest(questID)",
        "    if not questID then return false end",
        "    local id = tonumber(questID)",
        "    if not id then return false end",
        "    BuildQuestIDIndex()",
        "    return questIDIndex[id] ~= nil",
        "end",
        "",
    ])

    return "\n".join(lines)


def measure_heap(path: Path) -> float:
    code = f"""
_G.sfui = nil
collectgarbage("collect"); collectgarbage("collect")
local b = collectgarbage("count")
dofile({json.dumps(str(path))})
collectgarbage("collect"); collectgarbage("collect")
local a = collectgarbage("count")
print(string.format("%.2f", a - b))
"""
    with tempfile.NamedTemporaryFile("w", suffix=".lua", delete=False) as tf:
        tf.write(code)
        p = tf.name
    return float(subprocess.run(["lua5.1", p], capture_output=True, text=True, check=True).stdout.strip())


def main() -> None:
    before_kb = measure_heap(TARGET)
    ext = EXTRACT_LUA.replace("__TARGET__", str(TARGET))
    with tempfile.NamedTemporaryFile("w", suffix=".lua", delete=False) as tf:
        tf.write(ext)
        ep = tf.name
    res = subprocess.run(["lua5.1", ep], capture_output=True, text=True, check=True)
    data = json.loads(res.stdout)

    # Save baseline verification dump via lua comparison script against backup text
    orig_text = TARGET.read_text(encoding="utf-8")
    with tempfile.NamedTemporaryFile("w", suffix=".lua", delete=False) as bf:
        bf.write(orig_text)
        backup_path = bf.name

    out_text = generate_lua(data)
    TARGET.write_text(out_text, encoding="utf-8")
    subprocess.run(["luac5.1", "-p", str(TARGET)], check=True)

    # Full field-by-field equivalence verification in lua5.1 comparing backup vs packed
    verify_lua = f"""
_G.sfui = nil
dofile({json.dumps(backup_path)})
local orig = _G.sfui.dj_camelot

_G.sfui = nil
dofile({json.dumps(str(TARGET))})
local packed = _G.sfui.dj_camelot

local function eq(a, b, ctx)
    if type(a) ~= type(b) then
        -- Note: empty table vs nil check where empty rewardItems/items exists
        error("type mismatch at " .. ctx .. ": " .. type(a) .. " vs " .. type(b))
    end
    if type(a) ~= "table" then
        if a ~= b then error("value mismatch at " .. ctx .. ": " .. tostring(a) .. " vs " .. tostring(b)) end
        return
    end
    for k, v in pairs(a) do
        eq(v, b[k], ctx .. "." .. tostring(k))
    end
    for k, v in pairs(b) do
        if a[k] == nil then error("extra key at " .. ctx .. "." .. tostring(k)) end
    end
end

-- Check helper behavior BEFORE full decoding triggers
for qid in pairs(orig.questCoords) do
    eq(orig.GetQuestCoords(qid), packed.GetQuestCoords(qid), "questCoords["..qid.."]")
end
if debug and debug.getupvalue then
    local function check_lazy(name)
        local t = orig[name]
        local mt = t and getmetatable(t)
        if mt and type(mt.__index) == "function" then
            local _, raw = debug.getupvalue(mt.__index, 1)
            if type(raw) == "table" then
                local ks = {{}}
                for k in pairs(raw) do ks[#ks + 1] = k end
                for _, k in ipairs(ks) do eq(t[k], packed[name][k], name.."["..tostring(k).."]") end
            end
        elseif type(t) == "table" then
            eq(t, packed[name], name)
        end
    end
    check_lazy("boxContents")
    check_lazy("bossSummonHowto")
    check_lazy("sharedLoot")
    check_lazy("questChains")
end
assert(packed.IsDungeonQuest(96395) == true, "IsDungeonQuest should match 96395")
assert(packed.IsDungeonQuest(99999999) == false, "IsDungeonQuest false check")
local qd = packed.GetQuestDungeon(96395)
assert(qd and qd.dungeon.id == "hall_of_thanes" and qd.quest.id == 96395, "GetQuestDungeon check")
local isrc = packed.GetItemSource(270227)
assert(isrc and isrc.bossName == "Faldrim Anvilmar" and isrc.boss and isrc.boss.dropRates[270227] == 34, "GetItemSource lazy boss check")
assert(packed.GetDungeonByName("Hall of Thanes").id == "hall_of_thanes", "GetDungeonByName check")
eq(orig.encounterBosses, packed.encounterBosses, "encounterBosses")

assert(#orig.dungeons == #packed.dungeons, "dungeon count mismatch")
assert(#orig.raids == #packed.raids, "raid count mismatch")
for i = 1, #orig.dungeons do
    local od, pd = orig.dungeons[i], packed.dungeons[i]
    for k, v in pairs(od) do
        eq(v, pd[k], "dungeons["..i.."]."..tostring(k))
    end
end
for i = 1, #orig.raids do
    local od, pd = orig.raids[i], packed.raids[i]
    for k, v in pairs(od) do
        eq(v, pd[k], "raids["..i.."]."..tostring(k))
    end
end
print("EQUIV_OK")
"""
    with tempfile.NamedTemporaryFile("w", suffix=".lua", delete=False) as vf:
        vf.write(verify_lua)
        vp = vf.name
    vres = subprocess.run(["lua5.1", vp], capture_output=True, text=True)
    if vres.returncode != 0:
        TARGET.write_text(orig_text, encoding="utf-8")
        raise RuntimeError(f"Equivalence check failed! Restored original.\n{vres.stderr}\n{vres.stdout}")

    after_kb = measure_heap(TARGET)
    print(f"PACKED {TARGET.name}: size {len(orig_text)/1024:.1f} KB -> {len(out_text)/1024:.1f} KB | Lua heap {before_kb:.1f} KB -> {after_kb:.1f} KB (saved {before_kb - after_kb:.1f} KB) | {vres.stdout.strip()}")


if __name__ == "__main__":
    main()
