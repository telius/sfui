local addonName, addon = ...
sfui = sfui or {}
sfui.options = sfui.options or {}

local common = sfui.common
local _G = _G
local CreateFrame = _G.CreateFrame
local GetCursorInfo = _G.GetCursorInfo
local ClearCursor = _G.ClearCursor
local InCombatLockdown = _G.InCombatLockdown
local Settings = _G.Settings
local KeyBindingFrame_LoadUI = _G.KeyBindingFrame_LoadUI
local ShowUIPanel = _G.ShowUIPanel
local KeyBindingFrame = _G.KeyBindingFrame
local tonumber = _G.tonumber
local tostring = _G.tostring
local pcall = _G.pcall

sfui.options.RegisterTab({
    id = "ring",
    name = "rings",
    icon = "Interface\\Icons\\Spell_Shadow_DeathPact",
    build = function(p, tab_button, options_frame)
        local ui = sfui.options.ui

        -- ── Header ──────────────────────────────────────────────────────────
        local main_header = ui.title(p, "radial action rings")

        local main_desc = ui.desc(p,
            "opie-style quickdraw action rings. hold key, flick toward slot, release to cast.",
            main_header, ui.GAP_TITLE_DESC)

        -- ── Section 1: Dedicated Hardware Keybinds ────────────────────────────
        local keybind_header = ui.section(p, "ring keybindings", main_desc, ui.GAP_SECTION)

        local keybind_desc = ui.desc(p,
            "assign hardware keybinds for each radial ring. click to bind, right-click to clear.",
            keybind_header, ui.GAP_TITLE_DESC)

        -- keybind rows
        local isCam = (sfui.isCamelot or (sfui.compat and sfui.compat.is_camelot))
        local pClass = common.get_player_class and common.get_player_class()
        local isHunterCamelot = not not (isCam and pClass == "HUNTER")
        local rows = {}
        if isHunterCamelot then
            rows[#rows + 1] = { id = "pet", label = "hunter pet:", title = "hunter pet ring keybind" }
        end
        if sfui.isRetail then
            rows[#rows + 1] = { id = "specs", label = "specializations:", title = "specializations ring keybind" }
        else
            rows[#rows + 1] = { id = "specs", label = "consumables & buffs:", title = "consumables & missing buffs ring keybind" }
        end
        rows[#rows + 1] = { id = "utility",       label = "class & custom:",    title = "class utility & custom ring keybind" }
        rows[#rows + 1] = { id = "tracking",      label = "minimap tracking:", title = "minimap tracking keybind" }
        rows[#rows + 1] = { id = "professions",   label = "professions:",       title = "professions keybind" }
        rows[#rows + 1] = { id = "questitems",    label = "quest items:",       title = "quest items keybind" }
        rows[#rows + 1] = { id = "targetmarkers", label = "target markers:",    title = "target markers keybind" }
        rows[#rows + 1] = { id = "worldmarkers",  label = "world markers:",     title = "world markers keybind" }

        local keybindWidgets = {}
        local prevAnchor = keybind_desc
        for i = 1, #rows do
            local item = rows[i]
            local kw = common.create_keybind_input(
                p,
                item.label,
                function() return sfui.ring.get_binding(item.id) end,
                function(key) sfui.ring.set_binding(item.id, key) end,
                function() sfui.ring.unbind(item.id) end,
                item.title,
                "hold key to open radial ring, flick toward slice, release to cast.",
                380
            )
            kw:SetPoint("TOPLEFT", prevAnchor, "BOTTOMLEFT", 0, i == 1 and -10 or -6)
            prevAnchor = kw
            keybindWidgets[#keybindWidgets + 1] = kw
        end

        -- ── Section 2: Class Utility & Custom Drop Slots ──────────────────────
        local custom_header = ui.section(p, "custom ring actions (spec profile)", prevAnchor, ui.GAP_SECTION)

        local spec_info = ui.desc(p, "", custom_header, ui.GAP_TITLE_DESC)

        local custom_desc = ui.desc(p,
            "drag spells, abilities, items, toys, or macros onto any slot. right-click to clear.",
            spec_info, ui.GAP_TITLE_DESC)

        local slotButtons = {}
        local refresh_all_slots

        local function handle_slot_drop(slotIdx)
            local cursorType, val1, _, val3 = GetCursorInfo()
            if not cursorType then return end

            local util = sfui.ring.utility
            if not util then return end

            local is_toy = (common and common.is_item_toy) or function(id)
                if not id then return false end
                local num = tonumber(id)
                if not num then return false end
                if _G.PlayerHasToy and _G.PlayerHasToy(num) then return true end
                if _G.C_ToyBox and _G.C_ToyBox.GetToyInfo then
                    local ok, tid = pcall(_G.C_ToyBox.GetToyInfo, num)
                    if ok and tid then return true end
                end
                return false
            end

            local slotData = nil
            if cursorType == "spell" then
                local spellID = val3 or val1
                local name, icon = util.get_spell_details(spellID)
                slotData = {
                    type = "spell",
                    id   = tonumber(spellID) or spellID,
                    name = name or tostring(spellID),
                    icon = icon,
                }
            elseif cursorType == "item" then
                local itemID = tonumber(val1) or val1
                if is_toy(itemID) then
                    local name, icon = util.get_toy_details(itemID)
                    slotData = {
                        type = "toy",
                        id   = itemID,
                        name = name or tostring(itemID),
                        icon = icon,
                    }
                else
                    local name, icon = util.get_item_details(itemID)
                    slotData = {
                        type = "item",
                        id   = itemID,
                        name = name or tostring(itemID),
                        icon = icon,
                    }
                end
            elseif cursorType == "toy" then
                local toyID = tonumber(val1) or val1
                local name, icon = util.get_toy_details(toyID)
                slotData = {
                    type = "toy",
                    id   = toyID,
                    name = name or tostring(toyID),
                    icon = icon,
                }
            elseif cursorType == "action" then
                local actionSlot = val1
                if actionSlot and _G.GetActionInfo then
                    local aType, aId = _G.GetActionInfo(actionSlot)
                    if aType == "spell" then
                        local name, icon = util.get_spell_details(aId)
                        slotData = {
                            type = "spell",
                            id   = tonumber(aId) or aId,
                            name = name or tostring(aId),
                            icon = icon,
                        }
                    elseif aType == "item" then
                        local itemID = tonumber(aId) or aId
                        if is_toy(itemID) then
                            local name, icon = util.get_toy_details(itemID)
                            slotData = {
                                type = "toy",
                                id   = itemID,
                                name = name or tostring(itemID),
                                icon = icon,
                            }
                        else
                            local name, icon = util.get_item_details(itemID)
                            slotData = {
                                type = "item",
                                id   = itemID,
                                name = name or tostring(itemID),
                                icon = icon,
                            }
                        end
                    elseif aType == "macro" then
                        local name, icon = util.get_macro_details(aId)
                        slotData = {
                            type = "macro",
                            id   = aId,
                            name = name or ("macro " .. tostring(aId)),
                            icon = icon,
                        }
                    elseif aType == "companion" or aType == "mount" then
                        local mountID = aId
                        if _G.C_MountJournal and _G.C_MountJournal.GetMountInfoByID then
                            local mName, spellID, mIcon = _G.C_MountJournal.GetMountInfoByID(mountID)
                            if spellID then
                                slotData = {
                                    type = "spell",
                                    id   = spellID,
                                    name = mName or tostring(spellID),
                                    icon = mIcon,
                                }
                            end
                        end
                    end
                end
            elseif cursorType == "macro" then
                local macroIdx = val1
                local name, icon = util.get_macro_details(macroIdx)
                slotData = {
                    type = "macro",
                    id   = macroIdx,
                    name = name or ("macro " .. tostring(macroIdx)),
                    icon = icon,
                }
            elseif cursorType == "mount" then
                local mountID = val1
                if _G.C_MountJournal and _G.C_MountJournal.GetMountInfoByID then
                    local name, spellID, icon = _G.C_MountJournal.GetMountInfoByID(mountID)
                    if spellID then
                        slotData = {
                            type = "spell",
                            id   = spellID,
                            name = name or tostring(spellID),
                            icon = icon,
                        }
                    end
                end
            end

            if slotData then
                ClearCursor()
                local playerClass, specID = util.get_class_and_spec()
                util.set_spec_slot(playerClass, specID, slotIdx, slotData)
                if refresh_all_slots then
                    refresh_all_slots()
                end
            end
        end

        local function handle_slot_click(slotIdx, button)
            local util = sfui.ring.utility
            if not util then return end

            local playerClass, specID = util.get_class_and_spec()
            if button == "RightButton" then
                util.clear_spec_slot(playerClass, specID, slotIdx)
                if refresh_all_slots then
                    refresh_all_slots()
                end
                if common.hide_tooltip then
                    common.hide_tooltip()
                end
            elseif button == "LeftButton" then
                if GetCursorInfo() then
                    handle_slot_drop(slotIdx)
                end
            end
        end

        local function show_slot_tooltip(self, slotIdx)
            local tip = common.get_tooltip and common.get_tooltip()
            if not tip then return end
            local data = self._slotData
            tip:SetOwner(self, "ANCHOR_RIGHT")
            if data and data.type and data.id then
                if data.type == "spell" then
                    if tip.SetSpellByID and tonumber(data.id) then
                        tip:SetSpellByID(tonumber(data.id))
                    else
                        tip:AddLine(data.name or "spell", 1, 1, 1)
                    end
                elseif data.type == "item" then
                    if tip.SetItemByID and tonumber(data.id) then
                        tip:SetItemByID(tonumber(data.id))
                    else
                        tip:AddLine(data.name or "item", 1, 1, 1)
                    end
                elseif data.type == "toy" then
                    local toyID = tonumber(data.id)
                    if toyID and tip.SetToyByItemID then
                        tip:SetToyByItemID(toyID)
                    elseif toyID and tip.SetItemByID then
                        tip:SetItemByID(toyID)
                    else
                        tip:AddLine(data.name or "toy", 1, 1, 1)
                    end
                elseif data.type == "macro" then
                    tip:AddLine(data.name or ("macro " .. tostring(data.id)), 1, 1, 1)
                end
                tip:AddLine(" ")
                tip:AddLine("|cff00e5ffslot " .. slotIdx .. "|r  |cff888888(left-click to drop, right-click to remove)|r", 0.7, 0.7, 0.7)
            else
                tip:AddLine("custom slot " .. slotIdx, 1, 1, 1)
                tip:AddLine("empty slot", 0.6, 0.6, 0.6)
                tip:AddLine(" ")
                tip:AddLine("|cff888888drag and drop a spell, ability, item, toy, or macro here.|r", 0.7, 0.7, 0.7)
            end
            tip:Show()
        end

        -- create 12 interactive drop buttons (2 rows of 6)
        local slotSize = 40
        local slotSpacing = 8
        local slotsContainer = CreateFrame("Frame", nil, p)
        slotsContainer:SetSize(6 * slotSize + 5 * slotSpacing, 2 * slotSize + slotSpacing)
        slotsContainer:SetPoint("TOPLEFT", custom_desc, "BOTTOMLEFT", 0, -10)

        for i = 1, 12 do
            local row = (i <= 6) and 1 or 2
            local col = (i <= 6) and i or (i - 6)

            local btn = CreateFrame("Button", nil, slotsContainer)
            btn:SetSize(slotSize, slotSize)
            btn:SetPoint("TOPLEFT", slotsContainer, "TOPLEFT", (col - 1) * (slotSize + slotSpacing), -((row - 1) * (slotSize + slotSpacing)))
            btn:EnableMouse(true)
            btn:RegisterForClicks("LeftButtonUp", "RightButtonUp")
            btn:RegisterForDrag("LeftButton")

            local icon = btn:CreateTexture(nil, "ARTWORK")
            icon:SetAllPoints(btn)
            btn.icon = icon

            sfui.widgets.apply_round_icon_style(btn, icon, 1.5, { 0.2, 0.2, 0.2, 0.85 })

            local slotNum = btn:CreateFontString(nil, "OVERLAY", ui.FONTS.body)
            slotNum:SetPoint("CENTER", btn, "CENTER", 0, 0)
            ui.apply_color(slotNum, "muted")
            slotNum:SetText(tostring(i))
            btn.slotNum = slotNum

            btn:SetScript("OnReceiveDrag", function()
                handle_slot_drop(i)
            end)

            btn:SetScript("OnClick", function(self, button)
                handle_slot_click(i, button)
            end)

            btn:SetScript("OnEnter", function(self)
                if self.roundBorder then
                    self.roundBorder:SetColorTexture(0, 0.9, 1, 1)
                end
                show_slot_tooltip(self, i)
            end)

            btn:SetScript("OnLeave", function(self)
                if self.roundBorder then
                    if self._slotData and self._slotData.id then
                        self.roundBorder:SetColorTexture(0, 0, 0, 0.85)
                    else
                        self.roundBorder:SetColorTexture(0.2, 0.2, 0.2, 0.85)
                    end
                end
                if common.hide_tooltip then
                    common.hide_tooltip()
                end
            end)

            slotButtons[i] = btn
        end

        refresh_all_slots = function()
            local util = sfui.ring.utility
            if not util then return end

            local playerClass, specID = util.get_class_and_spec()
            local specName = (sfui.talents and sfui.talents.get_spec_name and sfui.talents.get_spec_name(specID))
            if not specName or specName == "" or specName:find("Spec ") then
                specName = "general profile"
            end
            spec_info:SetText("active specialization: |cffffffff" .. specName:lower() .. "|r  |cff888888(" .. playerClass:lower() .. ")|r")

            local slots = util.get_spec_slots(playerClass, specID)
            for i = 1, 12 do
                local btn = slotButtons[i]
                local data = slots[i]
                btn._slotData = data

                if data and data.type and data.id then
                    local icon = data.icon
                    if not icon then
                        if data.type == "spell" then
                            _, icon = util.get_spell_details(data.id)
                        elseif data.type == "item" then
                            _, icon = util.get_item_details(data.id)
                        elseif data.type == "toy" then
                            _, icon = util.get_toy_details(data.id)
                        elseif data.type == "macro" then
                            _, icon = util.get_macro_details(data.id)
                        end
                    end
                    btn.icon:SetTexture(icon or "Interface\\Icons\\INV_Misc_QuestionMark")
                    if sfui.widgets and sfui.widgets.set_round_icon_coords then
                        sfui.widgets.set_round_icon_coords(btn.icon, nil)
                    else
                        btn.icon:SetTexCoord(0.12, 0.88, 0.12, 0.88)
                    end
                    btn.icon:Show()
                    btn.slotNum:Hide()
                    if btn.roundBorder then
                        btn.roundBorder:SetColorTexture(0, 0, 0, 0.85)
                    end
                else
                    btn.icon:SetTexture(nil)
                    btn.icon:Hide()
                    btn.slotNum:SetText(tostring(i))
                    btn.slotNum:Show()
                    if btn.roundBorder then
                        btn.roundBorder:SetColorTexture(0.2, 0.2, 0.2, 0.85)
                    end
                end
            end
        end

        local slot_btns = ui.button_row(p, {
            {
                "reset spec to defaults",
                "lg",
                function()
                    local util = sfui.ring.utility
                    if not util then return end
                    local playerClass, specID = util.get_class_and_spec()
                    util.reset_spec_to_defaults(playerClass, specID)
                    refresh_all_slots()
                end,
            },
            {
                "clear all slots",
                "md",
                function()
                    local util = sfui.ring.utility
                    if not util then return end
                    local playerClass, specID = util.get_class_and_spec()
                    util.clear_all_spec_slots(playerClass, specID)
                    refresh_all_slots()
                end,
            },
        }, slotsContainer, -10, 10)
        local reset_btn = slot_btns[1]

        -- ── Section 3: General Settings ───────────────────────────────────────
        local settings_header = ui.section(p, "appearance & interaction", reset_btn, ui.GAP_SECTION)

        local cb_enabled = ui.db_checkbox(p, "ring", "enabled", "enable radial rings", true,
            "master toggle for the radial action rings module.")
        cb_enabled:SetPoint("TOPLEFT", settings_header, "BOTTOMLEFT", 0, ui.GAP_ROW)

        local cb_labels = ui.db_checkbox(p, "ring", "show_labels", "show slice labels", true,
            "display text labels below each radial slot icon.")
        cb_labels:SetPoint("TOPLEFT", cb_enabled, "BOTTOMLEFT", 0, -4)

        local cb_cooldowns = ui.db_checkbox(p, "ring", "show_cooldowns", "show cooldown numbers", true,
            "display digital cooldown countdown timers on radial slice icons.")
        cb_cooldowns:SetPoint("TOPLEFT", cb_labels, "BOTTOMLEFT", 0, -4)

        local cb_sounds = ui.db_checkbox(p, "ring", "sound_cues", "play sound cues on hover", true,
            "play a subtle click sound when cursor flicks to a new slot.")
        cb_sounds:SetPoint("TOPLEFT", cb_cooldowns, "BOTTOMLEFT", 0, -4)

        local cb_animations = ui.db_checkbox(p, "ring", "animations", "enable smooth animations", true,
            "smooth radial entrance expansion and hover scale transitions.")
        cb_animations:SetPoint("TOPLEFT", cb_sounds, "BOTTOMLEFT", 0, -4)

        local cb_remember_last = ui.db_checkbox(p, "ring", "remember_last", "remember last action (session)", true,
            "pre-selects the last used action when opening a ring again so tapping the keybind repeats it. resets on reload/logout.")
        cb_remember_last:SetPoint("TOPLEFT", cb_animations, "BOTTOMLEFT", 0, -4)

        local slider_radius = ui.slider(p, "ring radius",
            function() return sfui.db.Get("ring", "radius", 95) end,
            70, 180, 5,
            function(val) sfui.db.Set("ring", "radius", val) end,
            "distance of slot icons from the ring center.",
            "md")
        slider_radius:SetPoint("TOPLEFT", cb_remember_last, "BOTTOMLEFT", 0, ui.GAP_CTRL)

        local slider_deadzone = ui.slider(p, "deadzone radius",
            function() return sfui.db.Get("ring", "deadzone", 28) end,
            15, 60, 2,
            function(val) sfui.db.Set("ring", "deadzone", val) end,
            "minimum cursor travel before a slice is highlighted. releasing inside repeats the last action (or cancels if none).",
            "md")
        slider_deadzone:SetPoint("TOPLEFT", slider_radius, "BOTTOMLEFT", 0, ui.GAP_CTRL)

        local slider_size = ui.slider(p, "slot size",
            function() return sfui.db.Get("ring", "slot_size", 40) end,
            28, 64, 2,
            function(val) sfui.db.Set("ring", "slot_size", val) end,
            "pixel dimensions of each radial slot icon.",
            "md")
        slider_size:SetPoint("TOPLEFT", slider_deadzone, "BOTTOMLEFT", 0, ui.GAP_CTRL)

        -- ── Section 4: Quest & Inventory Items Ring ──────────────────────────
        local quest_header = ui.section(p, "quest & inventory ring", slider_size, ui.GAP_SECTION)

        local quest_desc = ui.desc(p,
            "auto-populate the quest items ring with openable containers, knowledge items, and collectibles.",
            quest_header, ui.GAP_TITLE_DESC)

        local cb_chests = ui.db_checkbox(p, "ring", "quest_include_chests", "include openable chests & caches", true,
            "include reward caches, lockboxes, paragon chests, and threshold bundles (e.g. 100 coffer key shards).",
            function()
                if sfui.ring and sfui.ring.request_rebuild then sfui.ring.request_rebuild("questitems") end
            end)
        cb_chests:SetPoint("TOPLEFT", quest_desc, "BOTTOMLEFT", 0, ui.GAP_ROW)

        local cb_knowledge = ui.db_checkbox(p, "ring", "quest_include_knowledge", "include profession knowledge & treatises", true,
            "include weekly inscription treatises (until completed for the week) and usable profession knowledge items.",
            function()
                if sfui.ring and sfui.ring.request_rebuild then sfui.ring.request_rebuild("questitems") end
            end)
        cb_knowledge:SetPoint("TOPLEFT", cb_chests, "BOTTOMLEFT", 0, -4)

        local cb_collectibles = ui.db_checkbox(p, "ring", "quest_include_collectibles", "include uncollected toys, mounts & pets", true,
            "include unlearned toys, mounts, and battle pet items sitting in bags ready to be added to your collection.",
            function()
                if sfui.ring and sfui.ring.request_rebuild then sfui.ring.request_rebuild("questitems") end
            end)
        cb_collectibles:SetPoint("TOPLEFT", cb_knowledge, "BOTTOMLEFT", 0, -4)

        local slider_max_items = ui.slider(p, "max items in ring",
            function() return sfui.db.Get("ring", "quest_max_slices", 14) end,
            8, 24, 1,
            function(val)
                sfui.db.Set("ring", "quest_max_slices", val)
                if sfui.ring and sfui.ring.request_rebuild then sfui.ring.request_rebuild("questitems") end
            end,
            "maximum number of items shown on the radial wheel (sorted by quest proximity and item priority).",
            "md")
        slider_max_items:SetPoint("TOPLEFT", cb_collectibles, "BOTTOMLEFT", 0, ui.GAP_CTRL)

        -- ── Section 5: Shortcuts & Hints ──────────────────────────────────────
        local blizz_btn = ui.button(p, "blizzard keybindings", "lg", function()
            if InCombatLockdown and InCombatLockdown() then return end
            if Settings and Settings.OpenToCategory and Settings.KEYBINDINGS_CATEGORY_ID then
                Settings.OpenToCategory(Settings.KEYBINDINGS_CATEGORY_ID)
            elseif KeyBindingFrame_LoadUI then
                KeyBindingFrame_LoadUI()
                ShowUIPanel(KeyBindingFrame)
            end
        end)
        blizz_btn:SetPoint("TOPLEFT", slider_max_items, "BOTTOMLEFT", 0, -16)

        ui.muted(p,
            "• |cffffffffhold & release|r: press and hold the key to open the ring at your cursor. flick toward any slice and let go of the key to cast.\n\n" ..
            "• |cffffffffrepeat last action|r: pressing the keybind again pre-selects your last action for the current session; quick-tap to repeat it (not saved between sessions).\n\n" ..
            "• |cffffffffescape cancel|r: press escape while holding a ring to cancel without performing an action.\n\n" ..
            "• |cffffffffcombat safe|r: bindings and slices are securely cached so the ring works seamlessly during combat.",
            blizz_btn, ui.GAP_CTRL)

        -- update displays on show or bindings change
        p:HookScript("OnShow", function()
            for i = 1, #keybindWidgets do
                if keybindWidgets[i].update_keybind_display then
                    keybindWidgets[i].update_keybind_display()
                end
            end
            if refresh_all_slots then
                refresh_all_slots()
            end
        end)

        sfui.events.RegisterEvent("UPDATE_BINDINGS", function()
            if p:IsVisible() then
                for i = 1, #keybindWidgets do
                    if keybindWidgets[i].update_keybind_display then
                        keybindWidgets[i].update_keybind_display()
                    end
                end
            end
        end)

        local function on_spec_or_spells_updated()
            if p:IsVisible() and refresh_all_slots then
                refresh_all_slots()
            end
        end

        local function on_item_asset_loaded()
            if not p:IsVisible() then return end
            if common and common.debounce then
                common.debounce("tab_ring_item_load", 0.1, on_spec_or_spells_updated)
            else
                on_spec_or_spells_updated()
            end
        end

        local _itemAssetListening = false
        local function sync_item_asset_listeners(active)
            local want = active == true
            if want == _itemAssetListening then return end
            _itemAssetListening = want
            if want then
                sfui.events.RegisterEvent("GET_ITEM_INFO_RECEIVED", on_item_asset_loaded)
                sfui.events.RegisterEvent("ITEM_DATA_LOAD_RESULT", on_item_asset_loaded)
            elseif sfui.events.UnregisterEvent then
                sfui.events.UnregisterEvent("GET_ITEM_INFO_RECEIVED", on_item_asset_loaded)
                sfui.events.UnregisterEvent("ITEM_DATA_LOAD_RESULT", on_item_asset_loaded)
            end
        end
        if p.HookScript then
            p:HookScript("OnShow", function() sync_item_asset_listeners(true) end)
            p:HookScript("OnHide", function() sync_item_asset_listeners(false) end)
        end
        if p:IsShown() then sync_item_asset_listeners(true) end

        sfui.events.RegisterEvent("SPELLS_CHANGED", on_spec_or_spells_updated)
        sfui.events.RegisterEvent("PLAYER_SPECIALIZATION_CHANGED", on_spec_or_spells_updated)
        sfui.events.RegisterEvent("TRAIT_CONFIG_UPDATED", on_spec_or_spells_updated)
        sfui.events.RegisterEvent("ACTIVE_TALENT_GROUP_CHANGED", on_spec_or_spells_updated)
        sfui.events.RegisterEvent("TOYS_UPDATED", on_spec_or_spells_updated)
        sfui.events.RegisterEvent("NEW_TOY_ADDED", on_spec_or_spells_updated)
        sfui.events.RegisterMessage("SFUI_SPEC_CHANGED", on_spec_or_spells_updated)
    end,
})
