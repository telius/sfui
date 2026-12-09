local addonName, addon = ...
sfui = sfui or {}
sfui.options = sfui.options or {}

local _G = _G
local ipairs = _G.ipairs
local pairs = _G.pairs
local CreateFrame = _G.CreateFrame
local UIParent = _G.UIParent
local C_Timer = _G.C_Timer

sfui.options.RegisterTab({
    id = "buffs",
    name = "buffs",
    icon = "Interface\\Icons\\Spell_Shadow_AbyssalProtection",
    build = function(p, tab_button, options_frame)
        local ui = sfui.options.ui
        local COL2_X = ui.COL2_X
        local isRetail = sfui.isRetail == true
        local activeSubTab = isRetail and "buckets" or "reminders"
        local subTabButtons = {}
        local update_button_labels = nil
        local SelectSubTab

        -- ── Top Sub-Tab Bar ──────────────────────────────────────────────────
        local remindersTabBtn = nil
        if not isRetail then
            remindersTabBtn = ui.subtab(p, "buff reminders", function()
                SelectSubTab("reminders")
            end)
            remindersTabBtn:SetPoint("TOPLEFT", p, "TOPLEFT", ui.PAD_X, -12)
            subTabButtons["reminders"] = remindersTabBtn
        end

        local bucketsTabBtn = ui.subtab(p, "buffs & debuffs", function()
            SelectSubTab("buckets")
        end)
        if remindersTabBtn then
            bucketsTabBtn:SetPoint("LEFT", remindersTabBtn, "RIGHT", 6, 0)
        else
            bucketsTabBtn:SetPoint("TOPLEFT", p, "TOPLEFT", ui.PAD_X, -12)
        end
        subTabButtons["buckets"] = bucketsTabBtn

        local barAnchor = remindersTabBtn or bucketsTabBtn
        local tabSep = ui.divider(p, barAnchor, -6)

        -- ── Sub-Tab Containers ───────────────────────────────────────────────
        local function CreateSubPanel()
            local sub = CreateFrame("Frame", nil, p)
            sub:SetPoint("TOPLEFT", tabSep, "BOTTOMLEFT", 0, -10)
            sub:SetPoint("RIGHT", p, "RIGHT", -ui.PAD_X, 0)
            sub:SetHeight(1)
            sub:Hide()
            return sub
        end

        local remindersPanel = (not isRetail) and CreateSubPanel() or nil
        local bucketsPanel = CreateSubPanel()

        -- ── Tab 1: Buff Reminders (Camelot & Classic) ────────────────────────
        if remindersPanel then
            local rp = remindersPanel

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

            local header = ui.title(rp, "buff reminders")
            header:ClearAllPoints()
            header:SetPoint("TOPLEFT", rp, "TOPLEFT", 0, 0)

            local move_btn = ui.button(rp, "unlock / move", "md")
            move_btn:SetPoint("LEFT", header, "RIGHT", 16, 0)

            local test_btn = ui.button(rp, "test preview", "sm")
            test_btn:SetPoint("LEFT", move_btn, "RIGHT", ui.GAP_INLINE, 0)

            local reset_btn = ui.button(rp, "reset position", "md")
            reset_btn:SetPoint("LEFT", test_btn, "RIGHT", ui.GAP_INLINE, 0)

            update_button_labels = function()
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

            -- Section 1: General Settings
            local general_header = ui.section(rp, "general settings", header, ui.GAP_SECTION)

            local enable_cb = ui.checkbox(rp, "enable buff reminders", function()
                return SfuiDB.buffReminders.enabled ~= false
            end, function(checked)
                SfuiDB.buffReminders.enabled = checked
                if sfui.buffs and sfui.buffs.UpdateDisplay then
                    sfui.buffs.UpdateDisplay()
                end
            end, "toggles the buff reminder icons on or off.")
            enable_cb:SetPoint("TOPLEFT", general_header, "BOTTOMLEFT", 0, ui.GAP_ROW)

            local expiring_cb = ui.checkbox(rp, "show expiring warnings", function()
                return SfuiDB.buffReminders.showExpiring ~= false
            end, function(checked)
                SfuiDB.buffReminders.showExpiring = checked
                if sfui.buffs and sfui.buffs.scan then
                    sfui.buffs.scan.RequestScan()
                end
            end, "shows icons when a buff or weapon enchant has less than threshold time remaining.")
            expiring_cb:SetPoint("LEFT", enable_cb, "LEFT", COL2_X, 0)

            local mounted_cb = ui.checkbox(rp, "hide while mounted / taxi", function()
                return SfuiDB.buffReminders.hideMounted ~= false
            end, function(checked)
                SfuiDB.buffReminders.hideMounted = checked
                if sfui.buffs and sfui.buffs.UpdateDisplay then
                    sfui.buffs.UpdateDisplay()
                end
            end, "suppresses reminder icons while riding a mount, flying, or on a flight path.")
            mounted_cb:SetPoint("TOPLEFT", enable_cb, "BOTTOMLEFT", 0, ui.GAP_ROW)

            local rested_cb = ui.checkbox(rp, "hide in rested areas", function()
                return SfuiDB.buffReminders.hideRested == true
            end, function(checked)
                SfuiDB.buffReminders.hideRested = checked
                if sfui.buffs and sfui.buffs.UpdateDisplay then
                    sfui.buffs.UpdateDisplay()
                end
            end, "suppresses reminder icons while resting in an inn or major city.")
            rested_cb:SetPoint("LEFT", mounted_cb, "LEFT", COL2_X, 0)

            local click_cb = ui.checkbox(rp, "click to cast (out of combat)", function()
                return SfuiDB.buffReminders.clickToCast ~= false
            end, function(checked)
                SfuiDB.buffReminders.clickToCast = checked
                if sfui.buffs and sfui.buffs.UpdateDisplay then
                    sfui.buffs.UpdateDisplay()
                end
            end, "clicking a missing reminder icon out of combat casts the spell or activates the enchant.")
            click_cb:SetPoint("TOPLEFT", mounted_cb, "BOTTOMLEFT", 0, ui.GAP_ROW)

            local party_cb = ui.checkbox(rp, "party buff reminders", function()
                return SfuiDB.buffReminders.partyBuffs ~= false
            end, function(checked)
                SfuiDB.buffReminders.partyBuffs = checked
                if sfui.buffs and sfui.buffs.scan then
                    sfui.buffs.scan.RequestScan()
                end
            end, "reminds you when party members are missing single-target class buffs (power word: fortitude, divine spirit, arcane intellect, mark of the wild, and smart paladin blessings).")
            party_cb:SetPoint("LEFT", click_cb, "LEFT", COL2_X, 0)

            -- Section 2: Expiration Warning Thresholds
            local thresh_header = ui.section(rp, "warning thresholds", click_cb, ui.GAP_SECTION)

            local thresh_long_slider = ui.slider(rp, "long buffs warn (sec):", function()
                return SfuiDB.buffReminders.thresholdLong or 300
            end, 30, 900, 15, function(val)
                SfuiDB.buffReminders.thresholdLong = val
                if sfui.buffs and sfui.buffs.scan then
                    sfui.buffs.scan.RequestScan()
                end
            end, nil, "sm")
            thresh_long_slider:SetPoint("TOPLEFT", thresh_header, "BOTTOMLEFT", 0, ui.GAP_ROW)

            local thresh_short_slider = ui.slider(rp, "short buffs warn (sec):", function()
                return SfuiDB.buffReminders.thresholdShort or 60
            end, 10, 180, 5, function(val)
                SfuiDB.buffReminders.thresholdShort = val
                if sfui.buffs and sfui.buffs.scan then
                    sfui.buffs.scan.RequestScan()
                end
            end, nil, "sm")
            thresh_short_slider:SetPoint("TOPLEFT", thresh_long_slider, "TOPLEFT", COL2_X, 0)

            -- Section 3: Size & Layout
            local layout_header = ui.section(rp, "size & layout", thresh_long_slider, ui.GAP_SECTION)

            local size_slider = ui.slider(rp, "icon size:", function()
                return SfuiDB.buffReminders.iconSize or 36
            end, 20, 60, 1, function(val)
                SfuiDB.buffReminders.iconSize = val
                if sfui.buffs and sfui.buffs.UpdateDisplay then
                    sfui.buffs.UpdateDisplay()
                end
            end, nil, "sm")
            size_slider:SetPoint("TOPLEFT", layout_header, "BOTTOMLEFT", 0, ui.GAP_ROW)

            local spacing_slider = ui.slider(rp, "spacing:", function()
                return SfuiDB.buffReminders.spacing or 4
            end, 0, 20, 1, function(val)
                SfuiDB.buffReminders.spacing = val
                if sfui.buffs and sfui.buffs.UpdateDisplay then
                    sfui.buffs.UpdateDisplay()
                end
            end, nil, "sm")
            spacing_slider:SetPoint("TOPLEFT", size_slider, "TOPLEFT", COL2_X, 0)

            local pos_x_slider = ui.slider(rp, "pos x:", function()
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
            end, nil, "sm")
            pos_x_slider:SetPoint("TOPLEFT", size_slider, "BOTTOMLEFT", 0, -10)

            local pos_y_slider = ui.slider(rp, "pos y:", function()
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
            end, nil, "sm")
            pos_y_slider:SetPoint("TOPLEFT", pos_x_slider, "TOPLEFT", COL2_X, 0)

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

            -- Section 4: Consumables Tracking
            local cons_header = ui.section(rp, "consumables & items", pos_x_slider, ui.GAP_SECTION)

            local food_cb = ui.checkbox(rp, "track \"well fed\" (food)", function()
                return SfuiDB.buffReminders.trackFood == true
            end, function(checked)
                SfuiDB.buffReminders.trackFood = checked
                if sfui.buffs and sfui.buffs.scan then
                    sfui.buffs.scan.RefreshSpellKnowledge()
                    sfui.buffs.scan.RequestScan()
                end
            end, "reminds you when your food buff ('well fed') is missing.")
            food_cb:SetPoint("TOPLEFT", cons_header, "BOTTOMLEFT", 0, ui.GAP_ROW)

            local flask_cb = ui.checkbox(rp, "track flask / elixir", function()
                return SfuiDB.buffReminders.trackFlask == true
            end, function(checked)
                SfuiDB.buffReminders.trackFlask = checked
                if sfui.buffs and sfui.buffs.scan then
                    sfui.buffs.scan.RefreshSpellKnowledge()
                    sfui.buffs.scan.RequestScan()
                end
            end, "tracks combat flasks and elixirs in your bags, auto-advances across missing elixirs, and hides once all are active. right-click an icon to skip it (shift+right-click to restore).")
            flask_cb:SetPoint("LEFT", food_cb, "LEFT", COL2_X, 0)

            local stone_cb = ui.checkbox(rp, "track sharpening stones / oils", function()
                return SfuiDB.buffReminders.trackWeaponOil == true
            end, function(checked)
                SfuiDB.buffReminders.trackWeaponOil = checked
                if sfui.buffs and sfui.buffs.scan then
                    sfui.buffs.scan.RefreshSpellKnowledge()
                    sfui.buffs.scan.RequestScan()
                end
            end, "reminds you when equipped weapons lack a sharpening stone, weightstone, or wizard/mana oil.")
            stone_cb:SetPoint("TOPLEFT", food_cb, "BOTTOMLEFT", 0, ui.GAP_ROW)

            local lure_cb = ui.checkbox(rp, "track fishing lures (pole equipped)", function()
                return SfuiDB.buffReminders.trackFishingLure ~= false
            end, function(checked)
                SfuiDB.buffReminders.trackFishingLure = checked
                if sfui.buffs and sfui.buffs.scan then
                    sfui.buffs.scan.RefreshSpellKnowledge()
                    sfui.buffs.scan.RequestScan()
                end
            end, "reminds you when an equipped fishing pole has no active lure or is expiring.")
            lure_cb:SetPoint("LEFT", stone_cb, "LEFT", COL2_X, 0)

            -- Section 5: Resource Tracking
            local track_header = ui.section(rp, "tracking spells (gathering)", stone_cb, ui.GAP_SECTION)

            local min_cb = ui.checkbox(rp, "track \"find minerals\" (mining)", function()
                return SfuiDB.buffReminders.trackMinerals ~= false
            end, function(checked)
                SfuiDB.buffReminders.trackMinerals = checked
                if sfui.buffs and sfui.buffs.scan then
                    sfui.buffs.scan.RefreshSpellKnowledge()
                    sfui.buffs.scan.RequestScan()
                end
            end, "reminds you when 'find minerals' is not active (if mining is learned).")
            min_cb:SetPoint("TOPLEFT", track_header, "BOTTOMLEFT", 0, ui.GAP_ROW)

            local herb_cb = ui.checkbox(rp, "track \"find herbs\" (herbalism)", function()
                return SfuiDB.buffReminders.trackHerbs ~= false
            end, function(checked)
                SfuiDB.buffReminders.trackHerbs = checked
                if sfui.buffs and sfui.buffs.scan then
                    sfui.buffs.scan.RefreshSpellKnowledge()
                    sfui.buffs.scan.RequestScan()
                end
            end, "reminds you when 'find herbs' is not active (if herbalism is learned).")
            herb_cb:SetPoint("LEFT", min_cb, "LEFT", COL2_X, 0)

            -- Section 6: Tracked Class Buffs
            local playerClass = sfui.buffs and sfui.buffs.playerClass or "CLASS"
            local class_header = ui.section(rp, "tracked class buffs (" .. playerClass:lower() .. ")", min_cb, ui.GAP_SECTION)

            local entries = (sfui.buffs and sfui.buffs.data and sfui.buffs.data.GetClassEntries and sfui.buffs.data.GetClassEntries()) or {}
            local last_entry_anchor = class_header

            SfuiDB.buffReminders.disabledBuffs = SfuiDB.buffReminders.disabledBuffs or {}

            for _, entry in ipairs(entries) do
                local key = entry.key
                local labelText = entry.name or key

                local entry_cb = ui.checkbox(rp, labelText, function()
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

                entry_cb:SetPoint("TOPLEFT", last_entry_anchor, "BOTTOMLEFT", 0, ui.GAP_ROW)
                last_entry_anchor = entry_cb
            end

            if playerClass == "SHAMAN" then
                local shamanShieldOptions = {
                    { text = "auto (smart priority)", value = "auto" },
                    { text = "lightning shield",      value = "lightning" },
                    { text = "water shield",          value = "water" },
                }

                local shield_label = ui.label(rp, "preferred shaman shield:", last_entry_anchor, ui.GAP_CTRL)

                local curShield = (SfuiDB.buffReminders and SfuiDB.buffReminders.shamanShield) or "auto"
                if curShield == "earth" then
                    curShield = "auto"
                    if SfuiDB.buffReminders then
                        SfuiDB.buffReminders.shamanShield = "auto"
                    end
                end
                local shield_dropdown = ui.dropdown(rp, shamanShieldOptions, function(val)
                    SfuiDB.buffReminders = SfuiDB.buffReminders or {}
                    SfuiDB.buffReminders.shamanShield = val
                    if sfui.buffs and sfui.buffs.scan then
                        sfui.buffs.scan.RequestScan()
                    end
                    if sfui.buffs and sfui.buffs.UpdateDisplay then
                        sfui.buffs.UpdateDisplay()
                    end
                end, curShield, "md")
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

                local imbue_mh_label = ui.label(rp, "preferred weapon imbue (main hand):", last_entry_anchor, ui.GAP_CTRL)

                local curMH = (SfuiDB.buffReminders and SfuiDB.buffReminders.shamanImbueMH) or "auto"
                local mh_dropdown = ui.dropdown(rp, shamanImbueOptions, function(val)
                    SfuiDB.buffReminders = SfuiDB.buffReminders or {}
                    SfuiDB.buffReminders.shamanImbueMH = val
                    if sfui.buffs and sfui.buffs.scan then
                        sfui.buffs.scan.RequestScan()
                    end
                    if sfui.buffs and sfui.buffs.UpdateDisplay then
                        sfui.buffs.UpdateDisplay()
                    end
                end, curMH, "md")
                mh_dropdown:SetPoint("TOPLEFT", imbue_mh_label, "BOTTOMLEFT", 0, -4)
                mh_dropdown.tooltip = "selects the preferred weapon imbue to cast and remind for the main hand weapon."
                last_entry_anchor = mh_dropdown

                if not sfui.isCamelot and not sfui.isClassic then
                    local imbue_oh_label = ui.label(rp, "preferred weapon imbue (off hand):", mh_dropdown, -10)

                    local curOH = (SfuiDB.buffReminders and SfuiDB.buffReminders.shamanImbueOH) or "auto"
                    local oh_dropdown = ui.dropdown(rp, shamanImbueOptions, function(val)
                        SfuiDB.buffReminders = SfuiDB.buffReminders or {}
                        SfuiDB.buffReminders.shamanImbueOH = val
                        if sfui.buffs and sfui.buffs.scan then
                            sfui.buffs.scan.RequestScan()
                        end
                        if sfui.buffs and sfui.buffs.UpdateDisplay then
                            sfui.buffs.UpdateDisplay()
                        end
                    end, curOH, "md")
                    oh_dropdown:SetPoint("TOPLEFT", imbue_oh_label, "BOTTOMLEFT", 0, -4)
                    oh_dropdown.tooltip = "selects the preferred weapon imbue to cast and remind for the off hand weapon."
                    last_entry_anchor = oh_dropdown
                end
            end
        end

        -- ── Tab 2: Player Buffs & Debuffs Bucket Panels (All Clients) ────────
        do
            local bp = bucketsPanel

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

            local auras_header = ui.title(bp, "player buffs & debuffs")
            auras_header:ClearAllPoints()
            auras_header:SetPoint("TOPLEFT", bp, "TOPLEFT", 0, 0)

            local unlock_auras_btn = ui.button(bp, "unlock movers", "md", function()
                if sfui.movers and sfui.movers.Toggle then
                    sfui.movers.Toggle()
                end
            end)
            unlock_auras_btn:SetPoint("LEFT", auras_header, "RIGHT", 20, 0)

            local reset_auras_btn = ui.button(bp, "reset positions", "md", function()
                if sfui.playerauras and sfui.playerauras.ResetPositions then
                    sfui.playerauras.ResetPositions()
                end
            end)
            reset_auras_btn:SetPoint("LEFT", unlock_auras_btn, "RIGHT", ui.GAP_INLINE, 0)

            local skin_enable_cb = ui.checkbox(bp, "enable buff & debuff skinning", function()
                return getAuraDB().enabled ~= false
            end, function(checked)
                getAuraDB().enabled = checked
                refreshAuras()
            end, "skins blizzard buff and debuff buckets with sfui borders, fonts, and layout controls.")
            skin_enable_cb:SetPoint("TOPLEFT", auras_header, "BOTTOMLEFT", 0, -10)

            local sync_global_cb = ui.checkbox(bp, "sync global icon style", function()
                return getAuraDB().syncGlobalStyle ~= false
            end, function(checked)
                getAuraDB().syncGlobalStyle = checked
                refreshAuras()
            end, "inherits square icon cropping, border weight, and masque settings from tracking manager.")
            sync_global_cb:SetPoint("LEFT", skin_enable_cb, "LEFT", COL2_X, 0)

            local debuff_border_cb = ui.checkbox(bp, "color debuff & enchant borders", function()
                return getAuraDB().showDebuffBorderColor ~= false
            end, function(checked)
                getAuraDB().showDebuffBorderColor = checked
                refreshAuras()
            end, "tints debuff borders by dispel type and weapon enchants purple.")
            debuff_border_cb:SetPoint("TOPLEFT", skin_enable_cb, "BOTTOMLEFT", 0, ui.GAP_ROW)

            local hide_collapse_cb = ui.checkbox(bp, "hide buff collapse arrow", function()
                return getAuraDB().hideCollapseButton ~= false
            end, function(checked)
                getAuraDB().hideCollapseButton = checked
                refreshAuras("buffs")
            end, "hides blizzard's collapse and expand toggle button next to player buffs.")
            hide_collapse_cb:SetPoint("LEFT", debuff_border_cb, "LEFT", COL2_X, 0)

            local dur_font_slider = ui.slider(bp, "duration font size:", function()
                return getAuraDB().durationFontSize or 11
            end, 8, 20, 1, function(val)
                getAuraDB().durationFontSize = val
                refreshAuras()
            end, "sets the font size for remaining duration timers.", "sm")
            dur_font_slider:SetPoint("TOPLEFT", debuff_border_cb, "BOTTOMLEFT", 0, -10)

            local count_font_slider = ui.slider(bp, "stack count font size:", function()
                return getAuraDB().countFontSize or 12
            end, 8, 20, 1, function(val)
                getAuraDB().countFontSize = val
                refreshAuras()
            end, "sets the font size for aura stack counts.", "sm")
            count_font_slider:SetPoint("TOPLEFT", dur_font_slider, "TOPLEFT", COL2_X, 0)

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

                local bHeader = ui.section(bp, bDef.title, lastAuraWidget, ui.GAP_SECTION)

                local bEnable = ui.checkbox(bp, "enable", function()
                    return getBucket().enabled ~= false
                end, function(checked)
                    getBucket().enabled = checked
                    refreshAuras(key)
                end, "toggles sfui skinning and positioning for " .. bDef.title .. ".")
                bEnable:SetPoint("TOPLEFT", bHeader, "BOTTOMLEFT", 0, ui.GAP_ROW)

                local bCenter = ui.checkbox(bp, "center rows", function()
                    return getBucket().center == true
                end, function(checked)
                    getBucket().center = checked
                    refreshAuras(key)
                end, "centers active aura rows horizontally (or columns vertically) within the bucket.")
                bCenter:SetPoint("LEFT", bEnable, "LEFT", 140, 0)

                local bOverride = ui.checkbox(bp, "override size & layout", function()
                    return getBucket().overrideLayout == true
                end, function(checked)
                    getBucket().overrideLayout = checked
                    refreshAuras(key)
                end, "overrides edit mode icon size, spacing, icons per row, and growth direction.")
                bOverride:SetPoint("LEFT", bEnable, "LEFT", 280, 0)

                local bGrowUp = ui.checkbox(bp, "grow up", function()
                    return getBucket().growUp == true
                end, function(checked)
                    getBucket().growUp = checked
                    refreshAuras(key)
                end, "grows new rows upward (requires override size & layout).")
                bGrowUp:SetPoint("TOPLEFT", bEnable, "BOTTOMLEFT", 0, ui.GAP_ROW)

                local bGrowRight = ui.checkbox(bp, "grow right", function()
                    return getBucket().growRight == true
                end, function(checked)
                    getBucket().growRight = checked
                    refreshAuras(key)
                end, "grows icons left-to-right when not centered (requires override size & layout).")
                bGrowRight:SetPoint("LEFT", bGrowUp, "LEFT", 140, 0)

                local bSizeSlider = ui.slider(bp, "icon size:", function()
                    return getBucket().iconSize or 36
                end, 18, 64, 1, function(val)
                    getBucket().iconSize = val
                    refreshAuras(key)
                end, "icon width and height in pixels when override size & layout is enabled.", 155)
                bSizeSlider:SetPoint("TOPLEFT", bGrowUp, "BOTTOMLEFT", 0, -10)

                local bSpaceSlider = ui.slider(bp, "spacing:", function()
                    return getBucket().spacing or 4
                end, 0, 20, 1, function(val)
                    getBucket().spacing = val
                    refreshAuras(key)
                end, "gap between icons in pixels when override size & layout is enabled.", 155)
                bSpaceSlider:SetPoint("LEFT", bSizeSlider, "RIGHT", 12, 0)

                local bRowSlider = ui.slider(bp, "icons per row:", function()
                    return getBucket().perRow or 12
                end, 1, 24, 1, function(val)
                    getBucket().perRow = val
                    refreshAuras(key)
                end, "maximum icons per row when override size & layout is enabled.", 155)
                bRowSlider:SetPoint("LEFT", bSpaceSlider, "RIGHT", 12, 0)

                lastAuraWidget = bSizeSlider
            end
        end

        -- ── Sub-Tab Switching ────────────────────────────────────────────────
        SelectSubTab = function(tabKey)
            if isRetail or not remindersPanel then
                tabKey = "buckets"
            elseif tabKey ~= "buckets" then
                tabKey = "reminders"
            end
            activeSubTab = tabKey

            if remindersPanel then
                remindersPanel:SetShown(tabKey == "reminders")
            end
            bucketsPanel:SetShown(tabKey == "buckets")
            for key, btn in pairs(subTabButtons) do
                btn:SetActive(key == activeSubTab)
            end

            if tabKey == "reminders" and update_button_labels then
                update_button_labels()
            end

            local scrollFrame = p.GetParent and p:GetParent()
            if scrollFrame then
                if scrollFrame.ScrollBar and scrollFrame.ScrollBar.SetValue then
                    scrollFrame.ScrollBar:SetValue(0)
                elseif scrollFrame.SetVerticalScroll then
                    scrollFrame:SetVerticalScroll(0)
                end
            end

            if p.update_scroll_height then
                p.update_scroll_height()
                if C_Timer and C_Timer.After then
                    C_Timer.After(0.01, p.update_scroll_height)
                end
            end
        end

        p.SelectSubTab = SelectSubTab
        SelectSubTab(isRetail and "buckets" or "reminders")

        p:SetScript("OnShow", function()
            if update_button_labels then
                update_button_labels()
            end
            if p.update_scroll_height then
                p.update_scroll_height()
            end
        end)
    end,
})
