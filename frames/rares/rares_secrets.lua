local addonName, addon = ...
---@diagnostic disable: undefined-global, undefined-field
sfui = sfui or {}
sfui.rares = sfui.rares or {}
sfui.rares.secrets = sfui.rares.secrets or {}

-- ══════════════════════════════════════════════════════════════════════════════
--  sfui/frames/rares/rares_secrets.lua
--  Secret Questline State Engine (Quest Log, Completed, Bag/Equipped & Marks)
-- ══════════════════════════════════════════════════════════════════════════════

if not sfui.isCamelot then return end

local R = sfui.rares
local S = R.secrets
local _G = _G
local pairs, ipairs, type = _G.pairs, _G.ipairs, _G.type

local progressCache = {}
local secretsRev = 1

local function get_player_faction()
    if sfui.common and sfui.common.get_player_faction then
        return sfui.common.get_player_faction() or "Alliance"
    end
    if _G.UnitFactionGroup then
        return _G.UnitFactionGroup("player") or "Alliance"
    end
    return "Alliance"
end

local function get_char_store()
    local chars = R.GetStore("chars")
    local key = (sfui.common and sfui.common.get_player_unique_key and sfui.common.get_player_unique_key())
        or (_G.UnitName and _G.UnitName("player"))
        or "default"
    local c = chars[key]
    if type(c) ~= "table" then
        c = { marks = {}, held = {} }
        chars[key] = c
    end
    c.marks = c.marks or {}
    c.held = c.held or {}
    return c
end

local function is_quest_done(questID)
    if not questID then return false end
    if sfui.common and sfui.common.is_quest_completed then
        return sfui.common.is_quest_completed(questID) == true
    end
    return false
end

local function is_quest_active(questID)
    if not questID then return false end
    if sfui.queststate and sfui.queststate.IsActive then
        return sfui.queststate.IsActive(questID) == true
    end
    return false
end

local function owns_item(itemID, need)
    if not itemID then return false end
    need = need or 1
    local count = 0
    if sfui.items and sfui.items.get_item_count then
        count = sfui.items.get_item_count(itemID, true) or 0
    elseif _G.GetItemCount then
        count = _G.GetItemCount(itemID, true) or 0
    end
    if count >= need then return true end
    if need == 1 and _G.IsEquippedItem and _G.IsEquippedItem(itemID) then
        return true
    end
    return false
end

function S.GetVisiblePins(step)
    local out = {}
    if not (step and step.pins) then return out end
    local f = get_player_faction()
    for _, p in ipairs(step.pins) do
        if not p.faction or p.faction == f then
            out[#out + 1] = p
        end
    end
    return out
end

local function step_auto_done(chain, step, charDB, recordHeld)
    local repeats = (chain.repeats == true)

    -- 1. questDone (ignored for repeating chains)
    if not repeats and step.questDone then
        if type(step.questDone) == "table" then
            for _, qid in ipairs(step.questDone) do
                if is_quest_done(qid) then return true end
            end
        elseif is_quest_done(step.questDone) then
            return true
        end
    end

    -- 2. quest (step field) and visible pin .quest
    if step.quest then
        if is_quest_active(step.quest) or (not repeats and is_quest_done(step.quest)) then
            return true
        end
    end
    for _, p in ipairs(S.GetVisiblePins(step)) do
        if p.quest then
            if is_quest_active(p.quest) or (not repeats and is_quest_done(p.quest)) then
                return true
            end
        end
    end

    -- 3. item ownership + remembered held (held ignored for repeats)
    if step.item then
        if owns_item(step.item, step.count) then
            if recordHeld and not repeats then
                charDB.held[step.item] = true
            end
            return true
        end
        if not repeats and charDB.held[step.item] then
            return true
        end
    end

    return false
end

function S.IsStepMarked(chainID, idx)
    local c = get_char_store()
    return (c.marks[chainID] and c.marks[chainID][idx]) == true
end

function S.ToggleStepMark(chainID, idx)
    if not chainID or not idx then return false end
    local c = get_char_store()
    c.marks[chainID] = c.marks[chainID] or {}
    local newVal = not c.marks[chainID][idx]
    if newVal then
        c.marks[chainID][idx] = true
    else
        c.marks[chainID][idx] = nil
    end
    S.Invalidate()
    R.Bump("secret_mark")
    return newVal
end

function S.GetChains()
    local src = sfui.rares_secrets and sfui.rares_secrets.chains or {}
    local f = get_player_faction()
    local out = {}
    for _, ch in ipairs(src) do
        if not ch.faction or ch.faction == f then
            out[#out + 1] = ch
        end
    end
    return out
end

function S.FindChain(chainID)
    if not chainID then return nil end
    local src = sfui.rares_secrets and sfui.rares_secrets.chains or {}
    for _, ch in ipairs(src) do
        if ch.id == chainID then return ch end
    end
    return nil
end

function S.GetProgress(chain)
    if type(chain) == "string" then
        chain = S.FindChain(chain)
    end
    if not chain then return 0, 0, nil, {} end

    local cached = progressCache[chain.id]
    if cached and cached.rev == secretsRev then
        return cached.done, cached.total, cached.current, cached.statuses
    end

    local charDB = get_char_store()
    local steps = chain.steps or {}
    local total = #steps
    local statuses = {}
    local chainMarks = charDB.marks[chain.id]
    local rawDone = {}
    local highestDone = 0

    local rewardDone = false
    if not chain.repeats and chain.rewardItem then
        if owns_item(chain.rewardItem, 1) then
            charDB.held[chain.rewardItem] = true
            rewardDone = true
        elseif charDB.held[chain.rewardItem] then
            rewardDone = true
        end
    end

    for i = 1, total do
        local isDone = rewardDone
            or (chainMarks and chainMarks[i] == true)
            or step_auto_done(chain, steps[i], charDB, true)
        rawDone[i] = isDone and true or false
        if isDone then
            highestDone = i
        end
    end

    local linear = (chain.linear ~= false)
    local doneCount = 0
    local currentIndex = nil
    for i = 1, total do
        local isDone = rawDone[i] or (linear and i < highestDone)
        if isDone then
            statuses[i] = "done"
            doneCount = doneCount + 1
        elseif not currentIndex then
            statuses[i] = "current"
            currentIndex = i
        else
            statuses[i] = "upcoming"
        end
    end

    progressCache[chain.id] = {
        rev      = secretsRev,
        done     = doneCount,
        total    = total,
        current  = currentIndex,
        statuses = statuses,
    }
    return doneCount, total, currentIndex, statuses
end

function S.GetSummary()
    local chains = S.GetChains()
    local doneChains, totalChains = 0, #chains
    for _, ch in ipairs(chains) do
        local d, t = S.GetProgress(ch)
        if t > 0 and d >= t then
            doneChains = doneChains + 1
        end
    end
    return doneChains, totalChains
end

function S.Invalidate()
    secretsRev = secretsRev + 1
end

local function on_secrets_dirty()
    S.Invalidate()
    R.Bump("secrets")
end

local function schedule_secrets_dirty()
    if sfui.common and sfui.common.debounce then
        sfui.common.debounce("sfui_rares_secrets", 0.2, on_secrets_dirty)
    else
        on_secrets_dirty()
    end
end

function S.Enable(mod)
    if not mod or S._enabled then return end
    S._enabled = true
    mod:RegisterMessage("SFUI_QUEST_STATE_UPDATED", schedule_secrets_dirty)
    mod:RegisterMessage("SFUI_INVENTORY_DELTA", schedule_secrets_dirty)
    mod:RegisterMessage("SFUI_EQUIPMENT_DELTA", schedule_secrets_dirty)
    mod:RegisterEvent("QUEST_TURNED_IN", schedule_secrets_dirty)
    -- Re-evaluate once at login so owned items get remembered immediately
    schedule_secrets_dirty()
end
