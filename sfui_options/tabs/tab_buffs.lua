local addonName, addon = ...
sfui = sfui or {}
sfui.options = sfui.options or {}

local g = sfui.config
local common = sfui.common

local _G = _G
local ipairs = _G.ipairs
local UIParent = _G.UIParent

sfui.options.RegisterTab({
    id = "buffs",
    name = "buffs",
    icon = "Interface\\Icons\\Spell_Shadow_AbyssalProtection",
    build = function(p, tab_button, options_frame)
        local CreateFlatButton = common.create_flat_button
        local create_checkbox = common.create_checkbox
        local create_slider_input = common.create_slider_input
        local white = sfui.config.colors.white

        local SECTION_GAP = 18
        local COL_OFFSET_X = 260

        -- ── Player Buffs & Debuffs (All Clients) ──────────────────────────────
        local function getAuraDB()
            if sfui.playerauras and sfui.playerauras.GetDB then
                return sfui.playerauras.GetDB()
            end
            SfuiDB = SfuiDB or {}
            SfuiDB.playerAuras = SfuiDB.playerAuras or {}
            return SfuiDB.playerAuras
        end

        local function refreshAuras(bucketKey)
            if sfui.playerauras then
                if bucketKey and sfui.playerauras.RefreshBucket then
                    sfui.playerauras.RefreshBucket(bucketKey)
                elseif sfui.playerauras.RefreshAll then
                    sfui.playerauras.RefreshAll()
                end
            end
        end

        local auras_header = p:CreateFontString(nil, "OVERLAY", g.font_large)
        auras_header:SetPoint("TOPLEFT", 15, -15)
        auras_header:SetTextColor(white[1], white[2], white[3])
        auras_header:SetText("player buffs & debuffs")

        local unlock_auras_btn = CreateFlatButton(p, "unlock movers", 120, 22)
        unlock_auras_btn:SetPoint("LEFT", auras_header, "RIGHT", 20, 0)
        unlock_auras_btn:SetScript("OnClick", function()
            if sfui.movers and sfui.movers.Toggle then
                sfui.movers.Toggle()
            end
        end)

        local reset_auras_btn = CreateFlatButton(p, "reset positions", 120, 22)
        reset_auras_btn:SetPoint("LEFT", unlock_auras_btn, "RIGHT", 8, 0)
        reset_auras_btn:SetScript("OnClick", function()
            if sfui.playerauras and sfui.playerauras.ResetPositions then
                sfui.playerauras.ResetPositions()
            end
        end)

        local skin_enable_cb = create_checkbox(p, "enable buff & debuff skinning", function()
            return getAuraDB().enabled ~= false
        end, function(checked)
            getAuraDB().enabled = checked
            refreshAuras()
        end, "skins blizzard buff and debuff buckets with sfui borders, fonts, and layout controls.")
        skin_enable_cb:SetPoint("TOPLEFT", auras_header, "BOTTOMLEFT", 0, -10)

        local sync_global_cb = create_checkbox(p, "sync global icon style", function()
            return getAuraDB().syncGlobalStyle ~= false
        end, function(checked)
            getAuraDB().syncGlobalStyle = checked
            refreshAuras()
        end, "inherits square icon cropping, border weight, and masque settings from tracking manager.")
        sync_global_cb:SetPoint("LEFT", skin_enable_cb, "LEFT", COL_OFFSET_X, 0)

        local debuff_border_cb = create_checkbox(p, "color debuff & enchant borders", function()
            return getAuraDB().showDebuffBorderColor ~= false
        end, function(checked)
            getAuraDB().showDebuffBorderColor = checked
            refreshAuras()
        end, "tints debuff borders by dispel type and weapon enchants purple.")
        debuff_border_cb:SetPoint("TOPLEFT", skin_enable_cb, "BOTTOMLEFT", 0, -8)

        local hide_collapse_cb = create_checkbox(p, "hide buff collapse arrow", function()
            return getAuraDB().hideCollapseButton ~= false
        end, function(checked)
            getAuraDB().hideCollapseButton = checked
            refreshAuras("buffs")
        end, "hides blizzard's collapse and expand toggle button next to player buffs.")
        hide_collapse_cb:SetPoint("LEFT", debuff_border_cb, "LEFT", COL_OFFSET_X, 0)

        local dur_font_slider = create_slider_input(p, "duration font size:", function()
            return getAuraDB().durationFontSize or 11
        end, 8, 20, 1, function(val)
            getAuraDB().durationFontSize = val
            refreshAuras()
        end, "sets the font size for remaining duration timers.")
        dur_font_slider:SetPoint("TOPLEFT", debuff_border_cb, "BOTTOMLEFT", 0, -10)

        local count_font_slider = create_slider_input(p, "stack count font size:", function()
            return getAuraDB().countFontSize or 12
        end, 8, 20, 1, function(val)
            getAuraDB().countFontSize = val
            refreshAuras()
        end, "sets the font size for aura stack counts.")
        count_font_slider:SetPoint("LEFT", dur_font_slider, "RIGHT", 15, 0)

        local bucketDefs = {
            { key = "buffs", title = "player buffs" },
            { key = "debuffs", title = "player debuffs" },
        }
        if _G.ExternalDefensivesFrame then
            bucketDefs[#bucketDefs + 1] = { key = "externalDefensives", title = "external defensives" }
        end

        local lastAuraWidget = dur_font_slider
        for _, bDef in ipairs(bucketDefs) do
            local key = bDef.key
            local function getBucket()
                if sfui.playerauras and sfui.playerauras.GetBucketDB then
                    return sfui.playerauras.GetBucketDB(key)
                end
                local adb = getAuraDB()
                adb[key] = adb[key] or {}
                return adb[key]
            end

            local bHeader = p:CreateFontString(nil, "OVERLAY", g.font)
            bHeader:SetPoint("TOPLEFT", lastAuraWidget, "BOTTOMLEFT", 0, -SECTION_GAP)
            bHeader:SetTextColor(0, 1, 1, 1)
            bHeader:SetText(bDef.title)

            local bEnable = create_checkbox(p, "enable", function()
                return getBucket().enabled ~= false
            end, function(checked)
                getBucket().enabled = checked
                refreshAuras(key)
            end, "toggles sfui skinning and positioning for " .. bDef.title .. ".")
            bEnable:SetPoint("TOPLEFT", bHeader, "BOTTOMLEFT", 0, -8)

            local bCenter = create_checkbox(p, "center rows", function()
                return getBucket().center == true
            end, function(checked)
                getBucket().center = checked
                refreshAuras(key)
            end, "centers active aura rows horizontally (or columns vertically) within the bucket.")
            bCenter:SetPoint("LEFT", bEnable, "LEFT", 140, 0)

            local bOverride = create_checkbox(p, "override size & layout", function()
                return getBucket().overrideLayout == true
            end, function(checked)
                getBucket().overrideLayout = checked
                refreshAuras(key)
            end, "overrides edit mode icon size, spacing, icons per row, and growth direction.")
            bOverride:SetPoint("LEFT", bEnable, "LEFT", 280, 0)

            local bGrowUp = create_checkbox(p, "grow up", function()
                return getBucket().growUp == true
            end, function(checked)
                getBucket().growUp = checked
                refreshAuras(key)
            end, "grows new rows upward (requires override size & layout).")
            bGrowUp:SetPoint("TOPLEFT", bEnable, "BOTTOMLEFT", 0, -8)

            local bGrowRight = create_checkbox(p, "grow right", function()
                return getBucket().growRight == true
            end, function(checked)
                getBucket().growRight = checked
                refreshAuras(key)
            end, "grows icons left-to-right when not centered (requires override size & layout).")
            bGrowRight:SetPoint("LEFT", bGrowUp, "LEFT", 140, 0)

            local bSizeSlider = create_slider_input(p, "icon size:", function()
                return getBucket().iconSize or 36
            end, 18, 64, 1, function(val)
                getBucket().iconSize = val
                refreshAuras(key)
            end, "icon width and height in pixels when override size & layout is enabled.", 155)
            bSizeSlider:SetPoint("TOPLEFT", bGrowUp, "BOTTOMLEFT", 0, -10)

            local bSpaceSlider = create_slider_input(p, "spacing:", function()
                return getBucket().spacing or 4
            end, 0, 20, 1, function(val)
                getBucket().spacing = val
                refreshAuras(key)
            end, "gap between icons in pixels when override size & layout is enabled.", 155)
            bSpaceSlider:SetPoint("LEFT", bSizeSlider, "RIGHT", 12, 0)

            local bRowSlider = create_slider_input(p, "icons per row:", function()
                return getBucket().perRow or 12
            end, 1, 24, 1, function(val)
                getBucket().perRow = val
                refreshAuras(key)
            end, "maximum icons per row when override size & layout is enabled.", 155)
            bRowSlider:SetPoint("LEFT", bSpaceSlider, "RIGHT", 12, 0)

            lastAuraWidget = bSizeSlider
        end

        if sfui.isRetail then
            return
        end

        -- Ensure DB initialization for Buff Reminders (Camelot & Classic)
        SfuiDB = SfuiDB or {}
        SfuiDB.buffReminders = SfuiDB.buffReminders or {
            enabled = true,
            clickToCast = true,
            thresholdLong = 300,
            thresholdShort = 60,
            iconSize = 36,
            spacing = 4,
            hideMounted = true,
            hideRested = false,
            showExpiring = true,
            trackFood = false,
            trackFlask = false,
            trackWeaponOil = false,
            trackFishingLure = true,
            trackMinerals = true,
            trackHerbs = true,
            shamanShield = "auto",
            shamanImbueMH = "auto",
            shamanImbueOH = "auto",
            selectedPet = {},
            disabledBuffs = {},
        }
        SfuiDB.buffRemindersPos = SfuiDB.buffRemindersPos or {
            point = "BOTTOM",
            relPoint = "BOTTOM",
            x = 0,
            y = 42,
        }

        -- ── Header & Action Buttons ──────────────────────────────────────────
        local header = p:CreateFontString(nil, "OVERLAY", g.font_large)
        header:SetPoint("TOPLEFT", lastAuraWidget, "BOTTOMLEFT", 0, -24)
        header:SetTextColor(white[1], white[2], white[3])
        header:SetText("buff reminders (camelot)")

        local move_btn = CreateFlatButton(p, "unlock / move", 120, 22)
        move_btn:SetPoint("LEFT", header, "RIGHT", 20, 0)

        local test_btn = CreateFlatButton(p, "test preview", 110, 22)
        test_btn:SetPoint("LEFT", move_btn, "RIGHT", 8, 0)

        local reset_btn = CreateFlatButton(p, "reset position", 110, 22)
        reset_btn:SetPoint("LEFT", test_btn, "RIGHT", 8, 0)

        local function update_button_labels()
            local unlocked = sfui.buffs and sfui.buffs.IsUnlocked and sfui.buffs.IsUnlocked()
            move_btn:SetText(unlocked and "|cff00ff00lock|r" or "unlock / move")

            local testing = sfui.buffs and sfui.buffs.IsTestMode and sfui.buffs.IsTestMode()
            test_btn:SetText(testing and "|cff00ff00hide test|r" or "test preview")
        end

        move_btn:SetScript("OnClick", function()
            if sfui.buffs and sfui.buffs.ToggleLock then
                sfui.buffs.ToggleLock()
            end
            update_button_labels()
        end)

        test_btn:SetScript("OnClick", function()
            if sfui.buffs and sfui.buffs.ToggleTest then
                sfui.buffs.ToggleTest()
            end
            update_button_labels()
        end)

        -- ── Section 1: General Settings ──────────────────────────────────────
        local general_header = p:CreateFontString(nil, "OVERLAY", g.font)
        general_header:SetPoint("TOPLEFT", header, "BOTTOMLEFT", 0, -SECTION_GAP)
        general_header:SetTextColor(0, 1, 1, 1)
        general_header:SetText("general settings")

        local enable_cb = create_checkbox(p, "enable buff reminders", function()
            return SfuiDB.buffReminders.enabled ~= false
        end, function(checked)
            SfuiDB.buffReminders.enabled = checked
            if sfui.buffs and sfui.buffs.UpdateDisplay then
                sfui.buffs.UpdateDisplay()
            end
        end, "toggles the buff reminder icons on or off.")
        enable_cb:SetPoint("TOPLEFT", general_header, "BOTTOMLEFT", 0, -8)

        local expiring_cb = create_checkbox(p, "show expiring warnings", function()
            return SfuiDB.buffReminders.showExpiring ~= false
        end, function(checked)
            SfuiDB.buffReminders.showExpiring = checked
            if sfui.buffs and sfui.buffs.scan then
                sfui.buffs.scan.RequestScan()
            end
        end, "shows icons when a buff or weapon enchant has less than threshold time remaining.")
        expiring_cb:SetPoint("LEFT", enable_cb, "LEFT", COL_OFFSET_X, 0)

        local mounted_cb = create_checkbox(p, "hide while mounted / taxi", function()
            return SfuiDB.buffReminders.hideMounted ~= false
        end, function(checked)
            SfuiDB.buffReminders.hideMounted = checked
            if sfui.buffs and sfui.buffs.UpdateDisplay then
                sfui.buffs.UpdateDisplay()
            end
        end, "suppresses reminder icons while riding a mount, flying, or on a flight path.")
        mounted_cb:SetPoint("TOPLEFT", enable_cb, "BOTTOMLEFT", 0, -8)

        local rested_cb = create_checkbox(p, "hide in rested areas", function()
            return SfuiDB.buffReminders.hideRested == true
        end, function(checked)
            SfuiDB.buffReminders.hideRested = checked
            if sfui.buffs and sfui.buffs.UpdateDisplay then
                sfui.buffs.UpdateDisplay()
            end
        end, "suppresses reminder icons while resting in an inn or major city.")
        rested_cb:SetPoint("LEFT", mounted_cb, "LEFT", COL_OFFSET_X, 0)

        local click_cb = create_checkbox(p, "click to cast (out of combat)", function()
            return SfuiDB.buffReminders.clickToCast ~= false
        end, function(checked)
            SfuiDB.buffReminders.clickToCast = checked
            if sfui.buffs and sfui.buffs.UpdateDisplay then
                sfui.buffs.UpdateDisplay()
            end
        end, "clicking a missing reminder icon out of combat casts the spell or activates the enchant.")
        click_cb:SetPoint("TOPLEFT", mounted_cb, "BOTTOMLEFT", 0, -8)

        local party_cb = create_checkbox(p, "party buff reminders", function()
            return SfuiDB.buffReminders.partyBuffs ~= false
        end, function(checked)
            SfuiDB.buffReminders.partyBuffs = checked
            if sfui.buffs and sfui.buffs.scan then
                sfui.buffs.scan.RequestScan()
            end
        end, "reminds you when party members are missing single-target class buffs (power word: fortitude, divine spirit, arcane intellect, mark of the wild, and smart paladin blessings).")
        party_cb:SetPoint("LEFT", click_cb, "LEFT", COL_OFFSET_X, 0)

        -- ── Section 2: Expiration Warning Thresholds ─────────────────────────
        local thresh_header = p:CreateFontString(nil, "OVERLAY", g.font)
        thresh_header:SetPoint("TOPLEFT", click_cb, "BOTTOMLEFT", 0, -SECTION_GAP)
        thresh_header:SetTextColor(0, 1, 1, 1)
        thresh_header:SetText("warning thresholds")

        local thresh_long_slider = create_slider_input(p, "long buffs warn (sec):", function()
            return SfuiDB.buffReminders.thresholdLong or 300
        end, 30, 900, 15, function(val)
            SfuiDB.buffReminders.thresholdLong = val
            if sfui.buffs and sfui.buffs.scan then
                sfui.buffs.scan.RequestScan()
            end
        end)
        thresh_long_slider:SetPoint("TOPLEFT", thresh_header, "BOTTOMLEFT", 0, -8)

        local thresh_short_slider = create_slider_input(p, "short buffs warn (sec):", function()
            return SfuiDB.buffReminders.thresholdShort or 60
        end, 10, 180, 5, function(val)
            SfuiDB.buffReminders.thresholdShort = val
            if sfui.buffs and sfui.buffs.scan then
                sfui.buffs.scan.RequestScan()
            end
        end)
        thresh_short_slider:SetPoint("LEFT", thresh_long_slider, "RIGHT", 15, 0)

        -- ── Section 3: Size & Layout ─────────────────────────────────────────
        local layout_header = p:CreateFontString(nil, "OVERLAY", g.font)
        layout_header:SetPoint("TOPLEFT", thresh_long_slider, "BOTTOMLEFT", 0, -SECTION_GAP)
        layout_header:SetTextColor(0, 1, 1, 1)
        layout_header:SetText("size & layout")

        local size_slider = create_slider_input(p, "icon size:", function()
            return SfuiDB.buffReminders.iconSize or 36
        end, 20, 60, 1, function(val)
            SfuiDB.buffReminders.iconSize = val
            if sfui.buffs and sfui.buffs.UpdateDisplay then
                sfui.buffs.UpdateDisplay()
            end
        end)
        size_slider:SetPoint("TOPLEFT", layout_header, "BOTTOMLEFT", 0, -8)

        local spacing_slider = create_slider_input(p, "spacing:", function()
            return SfuiDB.buffReminders.spacing or 4
        end, 0, 20, 1, function(val)
            SfuiDB.buffReminders.spacing = val
            if sfui.buffs and sfui.buffs.UpdateDisplay then
                sfui.buffs.UpdateDisplay()
            end
        end)
        spacing_slider:SetPoint("LEFT", size_slider, "RIGHT", 15, 0)

        local pos_x_slider = create_slider_input(p, "pos x:", function()
            return (SfuiDB.buffRemindersPos and SfuiDB.buffRemindersPos.x) or 0
        end, -1000, 1000, 1, function(val)
            SfuiDB.buffRemindersPos = SfuiDB.buffRemindersPos or {}
            SfuiDB.buffRemindersPos.x = val
            local c = sfui.buffs and sfui.buffs.container
            if c then
                local pt = SfuiDB.buffRemindersPos.point or "BOTTOM"
                local rel = SfuiDB.buffRemindersPos.relPoint or "BOTTOM"
                local y = SfuiDB.buffRemindersPos.y or 20
                c:ClearAllPoints()
                c:SetPoint(pt, UIParent, rel, val, y)
            end
        end)
        pos_x_slider:SetPoint("TOPLEFT", size_slider, "BOTTOMLEFT", 0, -10)

        local pos_y_slider = create_slider_input(p, "pos y:", function()
            return (SfuiDB.buffRemindersPos and SfuiDB.buffRemindersPos.y) or 20
        end, -1000, 1000, 1, function(val)
            SfuiDB.buffRemindersPos = SfuiDB.buffRemindersPos or {}
            SfuiDB.buffRemindersPos.y = val
            local c = sfui.buffs and sfui.buffs.container
            if c then
                local pt = SfuiDB.buffRemindersPos.point or "BOTTOM"
                local rel = SfuiDB.buffRemindersPos.relPoint or "BOTTOM"
                local x = SfuiDB.buffRemindersPos.x or 0
                c:ClearAllPoints()
                c:SetPoint(pt, UIParent, rel, x, val)
            end
        end)
        pos_y_slider:SetPoint("LEFT", pos_x_slider, "RIGHT", 15, 0)

        reset_btn:SetScript("OnClick", function()
            if sfui.buffs and sfui.buffs.ResetPosition then
                sfui.buffs.ResetPosition()
            end
            if pos_x_slider.SetSliderValue then
                pos_x_slider:SetSliderValue(0)
            end
            if pos_y_slider.SetSliderValue then
                pos_y_slider:SetSliderValue(20)
            end
        end)

        -- ── Section 4: Consumables Tracking ──────────────────────────────────
        local cons_header = p:CreateFontString(nil, "OVERLAY", g.font)
        cons_header:SetPoint("TOPLEFT", pos_x_slider, "BOTTOMLEFT", 0, -SECTION_GAP)
        cons_header:SetTextColor(0, 1, 1, 1)
        cons_header:SetText("consumables & items")

        local food_cb = create_checkbox(p, "track \"well fed\" (food)", function()
            return SfuiDB.buffReminders.trackFood == true
        end, function(checked)
            SfuiDB.buffReminders.trackFood = checked
            if sfui.buffs and sfui.buffs.scan then
                sfui.buffs.scan.RefreshSpellKnowledge()
                sfui.buffs.scan.RequestScan()
            end
        end, "reminds you when your food buff ('well fed') is missing.")
        food_cb:SetPoint("TOPLEFT", cons_header, "BOTTOMLEFT", 0, -8)

        local flask_cb = create_checkbox(p, "track flask / elixir", function()
            return SfuiDB.buffReminders.trackFlask == true
        end, function(checked)
            SfuiDB.buffReminders.trackFlask = checked
            if sfui.buffs and sfui.buffs.scan then
                sfui.buffs.scan.RefreshSpellKnowledge()
                sfui.buffs.scan.RequestScan()
            end
        end, "tracks combat flasks and elixirs in your bags, auto-advances across missing elixirs, and hides once all are active. right-click an icon to skip it (shift+right-click to restore).")
        flask_cb:SetPoint("LEFT", food_cb, "LEFT", COL_OFFSET_X, 0)

        local stone_cb = create_checkbox(p, "track sharpening stones / oils", function()
            return SfuiDB.buffReminders.trackWeaponOil == true
        end, function(checked)
            SfuiDB.buffReminders.trackWeaponOil = checked
            if sfui.buffs and sfui.buffs.scan then
                sfui.buffs.scan.RefreshSpellKnowledge()
                sfui.buffs.scan.RequestScan()
            end
        end, "reminds you when equipped weapons lack a sharpening stone, weightstone, or wizard/mana oil.")
        stone_cb:SetPoint("TOPLEFT", food_cb, "BOTTOMLEFT", 0, -8)

        local lure_cb = create_checkbox(p, "track fishing lures (pole equipped)", function()
            return SfuiDB.buffReminders.trackFishingLure ~= false
        end, function(checked)
            SfuiDB.buffReminders.trackFishingLure = checked
            if sfui.buffs and sfui.buffs.scan then
                sfui.buffs.scan.RefreshSpellKnowledge()
                sfui.buffs.scan.RequestScan()
            end
        end, "reminds you when an equipped fishing pole has no active lure or is expiring.")
        lure_cb:SetPoint("LEFT", stone_cb, "LEFT", COL_OFFSET_X, 0)

        -- ── Section 5: Resource Tracking ─────────────────────────────────────
        local track_header = p:CreateFontString(nil, "OVERLAY", g.font)
        track_header:SetPoint("TOPLEFT", stone_cb, "BOTTOMLEFT", 0, -SECTION_GAP)
        track_header:SetTextColor(0, 1, 1, 1)
        track_header:SetText("tracking spells (gathering)")

        local min_cb = create_checkbox(p, "track \"find minerals\" (mining)", function()
            return SfuiDB.buffReminders.trackMinerals ~= false
        end, function(checked)
            SfuiDB.buffReminders.trackMinerals = checked
            if sfui.buffs and sfui.buffs.scan then
                sfui.buffs.scan.RefreshSpellKnowledge()
                sfui.buffs.scan.RequestScan()
            end
        end, "reminds you when 'find minerals' is not active (if mining is learned).")
        min_cb:SetPoint("TOPLEFT", track_header, "BOTTOMLEFT", 0, -8)

        local herb_cb = create_checkbox(p, "track \"find herbs\" (herbalism)", function()
            return SfuiDB.buffReminders.trackHerbs ~= false
        end, function(checked)
            SfuiDB.buffReminders.trackHerbs = checked
            if sfui.buffs and sfui.buffs.scan then
                sfui.buffs.scan.RefreshSpellKnowledge()
                sfui.buffs.scan.RequestScan()
            end
        end, "reminds you when 'find herbs' is not active (if herbalism is learned).")
        herb_cb:SetPoint("LEFT", min_cb, "LEFT", COL_OFFSET_X, 0)

        -- ── Section 6: Tracked Class Buffs ───────────────────────────────────
        local class_header = p:CreateFontString(nil, "OVERLAY", g.font)
        class_header:SetPoint("TOPLEFT", min_cb, "BOTTOMLEFT", 0, -SECTION_GAP)
        class_header:SetTextColor(0, 1, 1, 1)

        local playerClass = sfui.buffs and sfui.buffs.playerClass or "CLASS"
        class_header:SetText("tracked class buffs (" .. playerClass:lower() .. ")")

        local entries = (sfui.buffs and sfui.buffs.data and sfui.buffs.data.GetClassEntries and sfui.buffs.data.GetClassEntries()) or {}
        local last_entry_anchor = class_header

        SfuiDB.buffReminders.disabledBuffs = SfuiDB.buffReminders.disabledBuffs or {}

        for i, entry in ipairs(entries) do
            local key = entry.key
            local labelText = entry.name or key

            local entry_cb = create_checkbox(p, labelText, function()
                local dataMod = sfui.buffs and sfui.buffs.data
                if dataMod and dataMod.IsEntryDisabled then
                    return not dataMod.IsEntryDisabled(entry, SfuiDB.buffReminders.disabledBuffs)
                end
                return not SfuiDB.buffReminders.disabledBuffs[key]
            end, function(checked)
                if checked then
                    SfuiDB.buffReminders.disabledBuffs[key] = (entry.isDefaultDisabled and false) or nil
                else
                    SfuiDB.buffReminders.disabledBuffs[key] = true
                end
                if sfui.buffs and sfui.buffs.scan then
                    sfui.buffs.scan.RequestScan()
                end
            end, "toggles reminders for " .. labelText .. ".")

            entry_cb:SetPoint("TOPLEFT", last_entry_anchor, "BOTTOMLEFT", 0, -8)
            last_entry_anchor = entry_cb
        end

        if playerClass == "SHAMAN" then
            local create_dropdown = common.create_dropdown

            local shamanShieldOptions = {
                { text = "auto (smart priority)", value = "auto" },
                { text = "lightning shield",      value = "lightning" },
                { text = "water shield",          value = "water" },
            }

            local shield_label = p:CreateFontString(nil, "OVERLAY", g.font)
            shield_label:SetPoint("TOPLEFT", last_entry_anchor, "BOTTOMLEFT", 0, -12)
            shield_label:SetTextColor(white[1], white[2], white[3])
            shield_label:SetText("preferred shaman shield:")

            local curShield = (SfuiDB.buffReminders and SfuiDB.buffReminders.shamanShield) or "auto"
            if curShield == "earth" then
                curShield = "auto"
                if SfuiDB.buffReminders then
                    SfuiDB.buffReminders.shamanShield = "auto"
                end
            end
            local shield_dropdown = create_dropdown(p, 200, shamanShieldOptions, function(val)
                SfuiDB.buffReminders = SfuiDB.buffReminders or {}
                SfuiDB.buffReminders.shamanShield = val
                if sfui.buffs and sfui.buffs.scan then
                    sfui.buffs.scan.RequestScan()
                end
                if sfui.buffs and sfui.buffs.UpdateDisplay then
                    sfui.buffs.UpdateDisplay()
                end
            end, curShield, nil, 200)
            shield_dropdown:SetPoint("TOPLEFT", shield_label, "BOTTOMLEFT", 0, -4)
            shield_dropdown.tooltip = "selects the preferred shield spell to cast and remind for your shaman."
            last_entry_anchor = shield_dropdown

            local shamanImbueOptions = {
                { text = "auto (smart priority)", value = "auto" },
                { text = "rockbiter weapon",      value = "rockbiter" },
                { text = "flametongue weapon",    value = "flametongue" },
                { text = "frostbrand weapon",     value = "frostbrand" },
                { text = "windfury weapon",       value = "windfury" },
                { text = "earthliving weapon",    value = "earthliving" },
            }

            local imbue_mh_label = p:CreateFontString(nil, "OVERLAY", g.font)
            imbue_mh_label:SetPoint("TOPLEFT", last_entry_anchor, "BOTTOMLEFT", 0, -12)
            imbue_mh_label:SetTextColor(white[1], white[2], white[3])
            imbue_mh_label:SetText("preferred weapon imbue (main hand):")

            local curMH = (SfuiDB.buffReminders and SfuiDB.buffReminders.shamanImbueMH) or "auto"
            local mh_dropdown = create_dropdown(p, 200, shamanImbueOptions, function(val)
                SfuiDB.buffReminders = SfuiDB.buffReminders or {}
                SfuiDB.buffReminders.shamanImbueMH = val
                if sfui.buffs and sfui.buffs.scan then
                    sfui.buffs.scan.RequestScan()
                end
                if sfui.buffs and sfui.buffs.UpdateDisplay then
                    sfui.buffs.UpdateDisplay()
                end
            end, curMH, nil, 200)
            mh_dropdown:SetPoint("TOPLEFT", imbue_mh_label, "BOTTOMLEFT", 0, -4)
            mh_dropdown.tooltip = "selects the preferred weapon imbue to cast and remind for the main hand weapon."
            last_entry_anchor = mh_dropdown

            if not sfui.isCamelot and not sfui.isClassic then
                local imbue_oh_label = p:CreateFontString(nil, "OVERLAY", g.font)
                imbue_oh_label:SetPoint("TOPLEFT", mh_dropdown, "BOTTOMLEFT", 0, -10)
                imbue_oh_label:SetTextColor(white[1], white[2], white[3])
                imbue_oh_label:SetText("preferred weapon imbue (off hand):")

                local curOH = (SfuiDB.buffReminders and SfuiDB.buffReminders.shamanImbueOH) or "auto"
                local oh_dropdown = create_dropdown(p, 200, shamanImbueOptions, function(val)
                    SfuiDB.buffReminders = SfuiDB.buffReminders or {}
                    SfuiDB.buffReminders.shamanImbueOH = val
                    if sfui.buffs and sfui.buffs.scan then
                        sfui.buffs.scan.RequestScan()
                    end
                    if sfui.buffs and sfui.buffs.UpdateDisplay then
                        sfui.buffs.UpdateDisplay()
                    end
                end, curOH, nil, 200)
                oh_dropdown:SetPoint("TOPLEFT", imbue_oh_label, "BOTTOMLEFT", 0, -4)
                oh_dropdown.tooltip = "selects the preferred weapon imbue to cast and remind for the off hand weapon."
                last_entry_anchor = oh_dropdown
            end
        end

        p:SetScript("OnShow", function()
            update_button_labels()
        end)
    end,
})
