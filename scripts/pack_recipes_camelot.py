#!/usr/bin/env python3
"""Pack data/recipes_camelot.lua: lazy-decode SRC_POOL and lazy-build items/outputs indexes."""

import json
import re
import subprocess
import tempfile
from pathlib import Path

TARGET = Path("/home/james/projects/sfui/sfui_camelot_data/data/recipes_camelot.lua")

SRC_EXTRACT_LUA = r"""
local txt = io.open(__TARGET_JSON__, "r"):read("*a")
local s_pos = assert(txt:find("local SRC_POOL = {"))
local c_pos = assert(txt:find("local COLOR_POOL = {"))
local src_chunk = txt:sub(s_pos, c_pos - 1) .. "\nreturn SRC_POOL"
local SRC_POOL = assert(loadstring(src_chunk))()

_G.sfui = {}
dofile(__TARGET_JSON__)
local rc = sfui.recipes_camelot

-- Find deterministic lowest-sid overrides vs existing outputs / items tables
local min_items, min_outputs = {}, {}
for sid, r in pairs(rc._raw) do
    local iid = r[6]
    if iid and iid > 0 then
        if not min_items[iid] or sid < min_items[iid] then min_items[iid] = sid end
    end
    local oid = r[5]
    if oid and oid > 0 then
        if not min_outputs[oid] or sid < min_outputs[oid] then min_outputs[oid] = sid end
    end
end
local item_ov, output_ov = {}, {}
for k, v in pairs(rc.items) do
    if min_items[k] ~= v then item_ov[tostring(k)] = v end
end
for k, v in pairs(rc.outputs) do
    if min_outputs[k] ~= v then output_ov[tostring(k)] = v end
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

print(to_json({
    src_pool = SRC_POOL,
    item_overrides = item_ov,
    output_overrides = output_ov,
    num_recipes = rc.num_recipes,
}))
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
        for k in sorted(v.keys(), key=lambda x: (0, int(x)) if x.isdigit() else (1, x)):
            val = v[k]
            if k.isdigit():
                items.append(f"[{int(k)}] = {lua_val(val)}")
            elif k.isidentifier():
                items.append(f"{k} = {lua_val(val)}")
            else:
                items.append(f"[{lua_str(k)}] = {lua_val(val)}")
        return "{ " + ", ".join(items) + " }" if items else "{}"
    raise TypeError(f"unsupported: {type(v)}")


# Field order: type, name, npcID, zone, mapID, x, y, faction, cost, desc, questID, standing, tokens
SRC_KEYS = ["type", "name", "npcID", "zone", "mapID", "x", "y", "faction", "cost", "desc", "questID", "standing", "tokens"]


def pack_src_entry(e: dict) -> str:
    arr = [e.get(k) for k in SRC_KEYS]
    while arr and arr[-1] is None:
        arr.pop()
    return "{ " + ", ".join(lua_val(x) for x in arr) + " }"


def build_packed_src_block(src_pool) -> str:
    lines = [
        "-- Shared source tuples (packed positional arrays; decoded lazily on first access)",
        "local RAW_SRC_POOL = {",
    ]
    items_iter = enumerate(src_pool, 1) if isinstance(src_pool, list) else (
        (int(k), v) for k, v in sorted(src_pool.items(), key=lambda kv: int(kv[0]))
    )
    for idx, entries in items_iter:
        if isinstance(entries, list) and len(entries) == 1:
            lines.append(f"    [{idx}] = {{ {pack_src_entry(entries[0])} }},")
        else:
            packed = ", ".join(pack_src_entry(e) for e in entries)
            lines.append(f"    [{idx}] = {{ {packed} }},")
    lines.append("}")
    lines.extend([
        "local SRC_CACHE = {}",
        "local SRC_POOL = setmetatable(SRC_CACHE, {",
        "    __index = function(t, idx)",
        "        local raw = RAW_SRC_POOL[idx]",
        "        if not raw then return nil end",
        "        local dec = {}",
        "        for i = 1, #raw do",
        "            local r = raw[i]",
        "            dec[i] = {",
        "                type = r[1], name = r[2], npcID = r[3], zone = r[4],",
        "                mapID = r[5], x = r[6], y = r[7], faction = r[8],",
        "                cost = r[9], desc = r[10], questID = r[11], standing = r[12], tokens = r[13],",
        "            }",
        "        end",
        "        t[idx] = dec",
        "        RAW_SRC_POOL[idx] = nil",
        "        return dec",
        "    end,",
        "})",
    ])
    return "\n".join(lines) + "\n"


def build_lazy_indexes_block(item_ov, output_ov) -> str:
    item_ov = item_ov if isinstance(item_ov, dict) else {}
    output_ov = output_ov if isinstance(output_ov, dict) else {}
    iov_parts = [f"[{int(k)}] = {int(v)}" for k, v in sorted(item_ov.items(), key=lambda kv: int(kv[0]))]
    oov_parts = [f"[{int(k)}] = {int(v)}" for k, v in sorted(output_ov.items(), key=lambda kv: int(kv[0]))]
    lines = [
        "local ITEM_OVERRIDES = { " + ", ".join(iov_parts) + " }",
        "local OUTPUT_OVERRIDES = { " + ", ".join(oov_parts) + " }",
        "local itemsBuilt, outputsBuilt = false, false",
        "local itemsCache, outputsCache = {}, {}",
        "",
        "local function BuildItemsIndex()",
        "    if itemsBuilt then return end",
        "    itemsBuilt = true",
        "    for sid, r in pairs(RAW) do",
        "        local iid = r[6]",
        "        if iid and iid > 0 then",
        "            local cur = itemsCache[iid]",
        "            if not cur or sid < cur then itemsCache[iid] = sid end",
        "        end",
        "    end",
        "    for iid, sid in pairs(ITEM_OVERRIDES) do itemsCache[iid] = sid end",
        "end",
        "",
        "local function BuildOutputsIndex()",
        "    if outputsBuilt then return end",
        "    outputsBuilt = true",
        "    for sid, r in pairs(RAW) do",
        "        local oid = r[5]",
        "        if oid and oid > 0 then",
        "            local cur = outputsCache[oid]",
        "            if not cur or sid < cur then outputsCache[oid] = sid end",
        "        end",
        "    end",
        "    for oid, sid in pairs(OUTPUT_OVERRIDES) do outputsCache[oid] = sid end",
        "end",
        "",
        "sfui.recipes_camelot.items = setmetatable(itemsCache, {",
        "    __index = function(_, id)",
        "        if not itemsBuilt then",
        "            BuildItemsIndex()",
        "            return itemsCache[id]",
        "        end",
        "        return nil",
        "    end,",
        "})",
        "",
        "sfui.recipes_camelot.outputs = setmetatable(outputsCache, {",
        "    __index = function(_, id)",
        "        if not outputsBuilt then",
        "            BuildOutputsIndex()",
        "            return outputsCache[id]",
        "        end",
        "        return nil",
        "    end,",
        "})",
    ]
    return "\n".join(lines) + "\n"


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
    orig_text = TARGET.read_text(encoding="utf-8")
    before_kb = measure_heap(TARGET)

    ext = SRC_EXTRACT_LUA.replace("__TARGET_JSON__", json.dumps(str(TARGET)))
    with tempfile.NamedTemporaryFile("w", suffix=".lua", delete=False) as tf:
        tf.write(ext)
        ep = tf.name
    res = subprocess.run(["lua5.1", ep], capture_output=True, text=True, check=True)
    info = json.loads(res.stdout)

    # Replace SRC_POOL block and items/outputs blocks cleanly
    src_start = orig_text.index("-- Shared source tables pool")
    src_end = orig_text.index("local COLOR_POOL = {")
    items_start = orig_text.index("sfui.recipes_camelot.items = {")
    byskill_start = orig_text.index("sfui.recipes_camelot.by_skill = {")

    new_text = (
        orig_text[:src_start]
        + build_packed_src_block(info["src_pool"])
        + "\n"
        + orig_text[src_end:items_start]
        + build_lazy_indexes_block(info["item_overrides"], info["output_overrides"])
        + "\n"
        + orig_text[byskill_start:]
    )

    with tempfile.NamedTemporaryFile("w", suffix=".lua", delete=False) as bf:
        bf.write(orig_text)
        backup_path = bf.name

    TARGET.write_text(new_text, encoding="utf-8")
    subprocess.run(["luac5.1", "-p", str(TARGET)], check=True)

    verify_lua = f"""
_G.sfui = nil
dofile({json.dumps(backup_path)})
local orig = _G.sfui.recipes_camelot
local orig_items, orig_outputs = orig.items, orig.outputs
local orig_recipes = {{}}
for sid, rec in orig.IterateRecipes() do orig_recipes[sid] = rec end

_G.sfui = nil
dofile({json.dumps(str(TARGET))})
local packed = _G.sfui.recipes_camelot

local function eq(a, b, ctx)
    if type(a) ~= type(b) then error("type mismatch " .. ctx) end
    if type(a) ~= "table" then
        if a ~= b then error("value mismatch " .. ctx .. ": " .. tostring(a) .. " vs " .. tostring(b)) end
        return
    end
    for k, v in pairs(a) do eq(v, b[k], ctx .. "." .. tostring(k)) end
    for k in pairs(b) do if a[k] == nil then error("extra key " .. ctx .. "." .. tostring(k)) end end
end

for k, v in pairs(orig_items) do
    assert(packed.items[k] == v, "items mismatch at " .. tostring(k))
end
for k, v in pairs(orig_outputs) do
    assert(packed.outputs[k] == v, "outputs mismatch at " .. tostring(k))
end
assert(packed.num_recipes == orig.num_recipes, "num_recipes mismatch")
for sid, orec in pairs(orig_recipes) do
    eq(orec, packed.recipes[sid], "recipes["..sid.."]")
end
for sk, arr in pairs(orig.by_skill) do
    eq(arr, packed.by_skill[sk], "by_skill["..sk.."]")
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
    print(f"PACKED {TARGET.name}: size {len(orig_text)/1024:.1f} KB -> {len(new_text)/1024:.1f} KB | Lua heap {before_kb:.1f} KB -> {after_kb:.1f} KB (saved {before_kb - after_kb:.1f} KB) | {vres.stdout.strip()}")


if __name__ == "__main__":
    main()
