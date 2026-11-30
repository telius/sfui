local addonName, addon = ...
sfui = sfui or {}
sfui.bars = {}
local cfg = sfui.config
local common = sfui.common
local issecretvalue = sfui.common.issecretvalue

do
    local bar_minus_1
    local bar1
    local bar0
    local vigor_bar
    local mount_speed_bar
    local rune_bar
    local get_bar0
    local get_bar_minus_1
    local get_bar1
    local get_vigor_bar
    local get_mount_speed_bar
    local get_rune_bar
    local get_stance_badge
    local update_mount_speed_bar_internal
    local update_bar_minus_1
    local update_bar0
    local update_bar1
    local update_rune_bar
    local update_vigor_bar
    local update_stance_badge
    local update_hunter_ammo_text
    local stance_badge

    -- 5-Second Rule (MP5 Regen Timer) for Vanilla / Classic / Camelot
    local fsrEndTime = 0
    local start_fsr_timer
    local stop_fsr_timer

    -- Throttling system for high-frequency events
    local tCfg = cfg.throttle
    local throttle = {
        bar0 = { lastUpdate = 0, interval = tCfg.health },
        bar_minus_1 = { lastUpdate = 0, interval = tCfg.power },
        absorb = { lastUpdate = 0, interval = tCfg.absorb },
        visibility = { lastUpdate = 0, interval = tCfg.visibility },
    }

    local function should_throttle(key)
        local now = GetTime()
        local t = throttle[key]
        if now - t.lastUpdate >= t.interval then
            t.lastUpdate = now
            return false
        end
        return true
    end

    local function is_camelot_or_classic()
        return not sfui.isRetail
            or sfui.isClassic
            or sfui.isCamelot
            or (sfui.compat and (sfui.compat.is_classic or sfui.compat.is_classic_era or sfui.compat.is_camelot))
            or sfui.theme.IsCamelotActive()
    end

    local function is_player_spell(id)
        if IsPlayerSpell then return IsPlayerSpell(id) end
        return (C_SpellBook and C_SpellBook.IsSpellKnown and C_SpellBook.IsSpellKnown(id, Enum.SpellBookSpellBank.Player)) or
            false
    end

    local function get_secondary_resource_value(resource)
        if not resource then return nil, nil end
        if resource == "STAGGER" then
            local stagger = UnitStagger("player") or 0
            local maxHealth = UnitHealthMax("player") or 1
            return maxHealth, stagger
        end
        if resource == Enum.PowerType.Runes then
            local current, max = 0, UnitPowerMax("player", resource)
            if not max or (not (issecretvalue and issecretvalue(max)) and max <= 0) then return nil, nil end
            if not (issecretvalue and issecretvalue(max)) then
                for i = 1, max do
                    local _, _, ready = GetRuneCooldown(i)
                    if ready then current = current + 1 end
                end
            end
            return max, current
        end
        if resource == "FURY" then
            local current = UnitPower("player", Enum.PowerType.Fury)
            local max = UnitPowerMax("player", Enum.PowerType.Fury)
            if not max or (not (issecretvalue and issecretvalue(max)) and max <= 0) then return nil, nil end
            return max, current
        end
        local current = UnitPower("player", resource)
        local max = UnitPowerMax("player", resource)
        if not max or (not (issecretvalue and issecretvalue(max)) and max <= 0) then return nil, nil end
        return max, current
    end

    local is_dragonflying = common.is_dragonflying
    local is_in_vehicle = common.is_in_vehicle
    local invalidate_dragonflying_cache = common.invalidate_dragonflying_cache

    local function update_bar_positions()
        local spacing = cfg.barLayout.spacing

        if bar0 and bar0.backdrop then
            bar0.backdrop:ClearAllPoints()
            local cfg = sfui.config.healthBar
            local pt = (SfuiDB and SfuiDB.healthBarPoint) or "BOTTOM"
            local relPt = (SfuiDB and SfuiDB.healthBarRelPoint) or pt
            local x = (SfuiDB and SfuiDB.healthBarX) or cfg.pos.x
            local y = (SfuiDB and SfuiDB.healthBarY) or cfg.pos.y
            bar0.backdrop:SetPoint(pt, UIParent, relPt, x, y)
        end

        if not sfui.isRetail and sfui.threat and sfui.threat.UpdatePosition then
            sfui.threat.UpdatePosition()
        end

        if is_dragonflying() then
            if mount_speed_bar and mount_speed_bar.backdrop and vigor_bar and vigor_bar.backdrop then
                mount_speed_bar.backdrop:ClearAllPoints()
                mount_speed_bar.backdrop:SetPoint("TOP", vigor_bar.backdrop, "BOTTOM", 0, -spacing) -- Stack under and center with vigor bar

                if vigor_bar.whirlingSurgeIcon and vigor_bar.secondWindIcon then
                    local iconCfg = cfg.vigorBar.icons
                    local gap = iconCfg.gap
                    vigor_bar.whirlingSurgeIcon:ClearAllPoints()
                    vigor_bar.whirlingSurgeIcon:SetPoint("TOPRIGHT", mount_speed_bar.backdrop, "BOTTOM", -gap / 2,
                        iconCfg.offsetY)
                    vigor_bar.secondWindIcon:ClearAllPoints()
                    vigor_bar.secondWindIcon:SetPoint("TOPLEFT", mount_speed_bar.backdrop, "BOTTOM", gap / 2,
                        iconCfg.offsetY)

                    if vigor_bar.staticChargeIcon then
                        vigor_bar.staticChargeIcon:ClearAllPoints()
                        vigor_bar.staticChargeIcon:SetPoint("LEFT", vigor_bar.backdrop, "RIGHT", iconCfg.sideOffset, 0)
                    end
                end
            end
            if vigor_bar and vigor_bar.backdrop and bar0 and bar0.backdrop then
                vigor_bar.backdrop:ClearAllPoints()
                vigor_bar.backdrop:SetPoint("BOTTOM", bar0.backdrop, "TOP", 0, spacing)
            end
        else
            if bar_minus_1 and bar_minus_1.backdrop and bar0 and bar0.backdrop then
                bar_minus_1.backdrop:ClearAllPoints()
                bar_minus_1.backdrop:SetPoint("TOP", bar0.backdrop, "BOTTOM", 0, -spacing)
            end
            if bar1 and bar1.backdrop and bar0 and bar0.backdrop then
                bar1.backdrop:ClearAllPoints()
                local topAnchor = (not sfui.isRetail and sfui.threat and sfui.threat.IsShown and sfui.threat.IsShown() and sfui.threat.GetAnchorFrame and sfui.threat.GetAnchorFrame()) or
                    bar0.backdrop
                bar1.backdrop:SetPoint("BOTTOM", topAnchor, "TOP", 0, spacing)
            end
            if rune_bar and bar0 and bar0.backdrop then
                rune_bar:ClearAllPoints()
                local topAnchor = (not sfui.isRetail and sfui.threat and sfui.threat.IsShown and sfui.threat.IsShown() and sfui.threat.GetAnchorFrame and sfui.threat.GetAnchorFrame()) or
                    bar0.backdrop
                rune_bar:SetPoint("BOTTOM", topAnchor, "TOP", 0, spacing)
            end

            -- Stance & Shapeshift Form Badge (Camelot only: halfway across top edge of health frame)
            if stance_badge and bar0 and bar0.backdrop then
                stance_badge:ClearAllPoints()
                stance_badge:SetPoint("CENTER", bar0.backdrop, "TOP", 0, 0)
            end

            -- Swing Timer Bars (slotting below power bar at -2, or below health at -1 if no power bar)
            if not sfui.isRetail and sfui.swing and sfui.swing.UpdatePositions then
                local anchor = (bar_minus_1 and bar_minus_1.backdrop and (bar_minus_1.backdrop:IsShown() or (SfuiDB == nil or SfuiDB.enablePowerBar ~= false))) and
                    bar_minus_1.backdrop or (bar0 and bar0.backdrop)
                sfui.swing.UpdatePositions(anchor, spacing)
            end
        end
        if sfui.isRetail then
            if sfui.soulfragments and sfui.soulfragments.UpdatePosition then
                sfui.soulfragments:UpdatePosition()
            end
        else
            if sfui.pet and sfui.pet.UpdatePosition then
                sfui.pet.UpdatePosition()
            end
            if sfui.pet and sfui.pet.UpdateVisibility then
                sfui.pet.UpdateVisibility()
            end
        end
        sfui.trackedbars.ForceLayoutUpdate()
        sfui.trackedicons.ForceLayoutUpdate()
    end

    local function is_player_health_missing()
        local curHp = UnitHealth("player")
        local maxHp = UnitHealthMax("player")
        if curHp and maxHp and not (issecretvalue and (issecretvalue(curHp) or issecretvalue(maxHp))) then
            if type(maxHp) == "number" and maxHp > 0 and type(curHp) == "number" and curHp < maxHp then
                return true
            end
        end
        if UnitExists("pet") then
            local petCur = UnitHealth("pet")
            local petMax = UnitHealthMax("pet")
            if petCur and petMax and not (issecretvalue and (issecretvalue(petCur) or issecretvalue(petMax))) then
                if type(petMax) == "number" and petMax > 0 and type(petCur) == "number" and petCur < petMax then
                    return true
                end
            end
        end
        return false
    end

    local function is_player_power_missing()
        local pType = UnitPowerType("player")
        local curPwr = UnitPower("player")
        local maxPwr = UnitPowerMax("player")
        if curPwr and maxPwr and not (issecretvalue and (issecretvalue(curPwr) or issecretvalue(maxPwr))) then
            if pType == Enum.PowerType.Rage or pType == Enum.PowerType.RunicPower then
                if type(curPwr) == "number" and curPwr > 0 then
                    return true
                end
            else
                if type(maxPwr) == "number" and maxPwr > 0 and type(curPwr) == "number" and curPwr < maxPwr then
                    return true
                end
            end
        end
        return false
    end

    local function is_player_casting_channeling()
        local isCasting = (UnitCastingInfo and UnitCastingInfo("player")) or
            (C_Spell and C_Spell.GetCastingInfo and C_Spell.GetCastingInfo("player"))
        local isChanneling = (UnitChannelInfo and UnitChannelInfo("player")) or
            (C_Spell and C_Spell.GetChannelInfo and C_Spell.GetChannelInfo("player"))
        return (isCasting ~= nil) or (isChanneling ~= nil)
    end

    local function update_bar_visibility()
        local isDragonflying = is_dragonflying()
        local inVehicle = is_in_vehicle()
        local inCombat = sfui.common.is_in_combat()
        local hasEnemyTarget = UnitCanAttack("player", "target")
        local hasAnyTarget = UnitExists("target")
        local isFsrActive = sfui.isClassic and (fsrEndTime and fsrEndTime > GetTime()) or false

        local vcfg = (sfui.config and sfui.config.barVisibility) or {}
        local alwaysShow = (SfuiDB and (SfuiDB.bars_oocAlways or SfuiDB.bars_alwaysShow)) or vcfg.oocAlways
        local showOnFriendly = ((SfuiDB and SfuiDB.bars_showFriendlyTarget) or (vcfg.showFriendlyTarget and (SfuiDB == nil or SfuiDB.bars_showFriendlyTarget ~= false))) and
            hasAnyTarget
        local showOnHealthMissing = ((SfuiDB == nil and vcfg.showHealthMissing ~= false) or (SfuiDB and SfuiDB.bars_showHealthMissing ~= false)) and
            is_player_health_missing()
        local showOnPowerMissing = ((SfuiDB and SfuiDB.bars_showPowerMissing) or (vcfg.showPowerMissing and (SfuiDB == nil or SfuiDB.bars_showPowerMissing ~= false))) and
            is_player_power_missing()
        local showOnCasting = ((SfuiDB and SfuiDB.bars_showCasting) or (vcfg.showCasting and (SfuiDB == nil or SfuiDB.bars_showCasting ~= false))) and
            is_player_casting_channeling()

        local showCoreBars = (not inVehicle) and (
            alwaysShow
            or inCombat
            or hasEnemyTarget
            or showOnFriendly
            or showOnHealthMissing
            or showOnPowerMissing
            or showOnCasting
            or isFsrActive
        )

        if isDragonflying then
            local showVigor = (SfuiDB == nil or SfuiDB.enableVigorBar ~= false)
            if showVigor then
                local bar = get_vigor_bar()
                bar.backdrop:Show()
            elseif vigor_bar then
                vigor_bar.backdrop:Hide()
            end

            local showSpeed = (SfuiDB == nil or SfuiDB.enableMountSpeedBar ~= false)
            if showSpeed then
                local bar = get_mount_speed_bar()
                bar.backdrop:Show()
            elseif mount_speed_bar then
                mount_speed_bar.backdrop:Hide()
            end
            if bar0 then bar0.backdrop:Hide() end
            if stance_badge then stance_badge:Hide() end
            if bar_minus_1 then bar_minus_1.backdrop:Hide() end
            if bar1 then bar1.backdrop:Hide() end
            if rune_bar then rune_bar:Hide() end
        elseif inVehicle then
            if vigor_bar then vigor_bar.backdrop:Hide() end
            if mount_speed_bar then mount_speed_bar.backdrop:Hide() end
            if bar0 then bar0.backdrop:Hide() end
            if stance_badge then stance_badge:Hide() end
            if bar_minus_1 then bar_minus_1.backdrop:Hide() end
            if bar1 then bar1.backdrop:Hide() end
            if rune_bar then rune_bar:Hide() end
        else
            local specID = common.get_current_spec_id()

            -- Core Bars Visibility (Health, Power, Secondary Power)
            if showCoreBars then
                -- Health Bar (bar0)
                if bar0 and (SfuiDB == nil or SfuiDB.enableHealthBar ~= false) then
                    bar0.backdrop:Show()
                elseif bar0 then
                    bar0.backdrop:Hide()
                    if stance_badge then stance_badge:Hide() end
                end

                -- Primary Power Bar (bar_minus_1)
                -- In Camelot / Classic, powerbar should never be hidden; hiddenSpecs is strictly a Retail feature.
                local isCamelotSpec = is_camelot_or_classic() or (specID and specID >= 1482 and specID <= 14913)
                local hidePower = sfui.isRetail and not isCamelotSpec and
                    common.is_spec_in_list(cfg.powerBar.hiddenSpecs, specID)
                local showPower = (SfuiDB == nil or SfuiDB.enablePowerBar ~= false) and not hidePower
                if showPower then
                    local bar = get_bar_minus_1()
                    bar.backdrop:Show()
                elseif bar_minus_1 then
                    bar_minus_1.backdrop:Hide()
                end

                -- Secondary Power Bar (bar1)
                local hideSecondary = sfui.isRetail and not isCamelotSpec and
                    common.is_spec_in_list(cfg.secondaryPowerBar.hiddenSpecs, specID)
                local secResource = common.get_secondary_resource()
                local showSecondary = (SfuiDB == nil or SfuiDB.enableSecondaryPowerBar ~= false) and not hideSecondary and
                    secResource and secResource ~= Enum.PowerType.Runes

                if showSecondary then
                    local bar = get_bar1()
                    bar.backdrop:Show()
                elseif bar1 then
                    bar1.backdrop:Hide()
                end

                -- Rune Bar
                local isRune = (secResource == Enum.PowerType.Runes)
                local showRune = (SfuiDB == nil or SfuiDB.enableSecondaryPowerBar ~= false) and isRune
                if showRune then
                    local bar = get_rune_bar()
                    bar:Show()
                    update_rune_bar()
                elseif rune_bar then
                    rune_bar:Hide()
                end

                -- Refresh shown bars so values are immediately accurate
                if bar0 and bar0.backdrop and bar0.backdrop:IsShown() then
                    local max, current = UnitHealthMax("player"), UnitHealth("player")
                    update_bar0(current, max)
                    update_stance_badge()
                end
                if bar_minus_1 and bar_minus_1.backdrop and bar_minus_1.backdrop:IsShown() then
                    update_bar_minus_1()
                end
                if bar1 and bar1.backdrop and bar1.backdrop:IsShown() then
                    update_bar1()
                end
            else
                if bar0 then bar0.backdrop:Hide() end
                if stance_badge then stance_badge:Hide() end
                if bar_minus_1 then bar_minus_1.backdrop:Hide() end
                if bar1 then bar1.backdrop:Hide() end
                if rune_bar then rune_bar:Hide() end
            end
        end

        if not sfui.isRetail and sfui.swing then
            sfui.swing.UpdateVisibility(inCombat, hasEnemyTarget, isDragonflying, inVehicle)
        end

        if not sfui.isRetail and sfui.threat and sfui.threat.UpdateVisibility then
            sfui.threat.UpdateVisibility()
        end

        if sfui.pet and sfui.pet.UpdateVisibility then
            sfui.pet.UpdateVisibility()
        end

        update_bar_positions()
    end

    function get_bar_minus_1()
        if bar_minus_1 then return bar_minus_1 end
        local bar = common.create_bar("bar_minus_1", "StatusBar", UIParent, nil, "powerBar")

        local marker = bar:CreateTexture(nil, "OVERLAY")
        marker:SetColorTexture(1, 1, 1, 0.8)
        marker:SetWidth(2)
        marker:SetPoint("TOP", bar, "TOP")
        marker:SetPoint("BOTTOM", bar, "BOTTOM")
        marker:Hide()
        bar.marker = marker

        -- Vanilla / Camelot: 5-Second Rule (MP5 regen) countdown timer (no outline, no shadow, 1 decimal)
        if sfui.isClassic then
            local fsrText = bar:CreateFontString(nil, "OVERLAY")
            local fontSize = (cfg.powerBar and cfg.powerBar.fontSize) or 10
            fsrText:SetFont(sfui.common.get_font_file(), fontSize, "")
            fsrText:SetShadowOffset(0, 0)
            fsrText:SetPoint("CENTER", bar, "CENTER", 0, 0)
            fsrText:SetTextColor(1, 1, 1, 0.9)
            fsrText:Hide()
            bar.fsrTimerText = fsrText
        end

        -- Vanilla / Camelot: Hunter Ammo Count Remaining (anchored to the left)
        local isClassicOrCamelot = sfui.isClassic or sfui.isCamelot or
            (sfui.compat and (sfui.compat.is_camelot or sfui.compat.is_classic or sfui.compat.is_classic_era))
        local pClass = (common.get_player_class and common.get_player_class()) or
            (UnitClass and select(2, UnitClass("player")))
        if isClassicOrCamelot and pClass == "HUNTER" then
            local ammoText = bar:CreateFontString(nil, "OVERLAY")
            local fontSize = (cfg.powerBar and cfg.powerBar.fontSize) or 10
            ammoText:SetFont(sfui.common.get_font_file(), fontSize, "")
            ammoText:SetShadowOffset(0, 0)
            ammoText:SetPoint("LEFT", bar, "LEFT", 4, 0)
            ammoText:SetTextColor(1, 1, 1, 0.9)
            ammoText:Hide()
            bar.ammoText = ammoText
        end

        bar_minus_1 = bar
        sfui.theme.RegisterBar(bar, "power")
        return bar
    end

    local function spell_costs_mana(spellID)
        if not spellID then return false end
        local getCost = (C_Spell and C_Spell.GetSpellPowerCost) or _G.GetSpellPowerCost
        if not getCost then return false end

        local costTable = getCost(spellID)
        if not costTable or type(costTable) ~= "table" then return false end

        for _, costInfo in pairs(costTable) do
            local costType = costInfo.type or costInfo.powerType
            local isMana = (costType == 0 or costType == Enum.PowerType.Mana or costInfo.name == "MANA")
            if isMana then
                local reqAura = costInfo.requiredAuraID
                local hasAura = costInfo.hasRequiredAura
                if not (reqAura and reqAura > 0 and hasAura == false) then
                    local cost = costInfo.cost or costInfo.minCost or costInfo.costPercent or costInfo.costPerSec or 0
                    if (common.issecretvalue and common.issecretvalue(cost)) or (type(cost) == "number" and cost > 0) then
                        return true
                    end
                end
            end
        end
        return false
    end

    function stop_fsr_timer()
        local wasActive = fsrEndTime > 0
        fsrEndTime = 0
        if bar_minus_1 then
            if bar_minus_1._fsrOnUpdateActive then
                bar_minus_1:SetScript("OnUpdate", nil)
                bar_minus_1._fsrOnUpdateActive = false
            end
            if bar_minus_1.fsrTimerText then
                bar_minus_1.fsrTimerText:SetText("")
                bar_minus_1.fsrTimerText:Hide()
            end
        end
        if wasActive then
            update_bar_visibility()
        end
    end

    local function on_fsr_update(self, elapsed)
        self._fsrThrottle = (self._fsrThrottle or 0) + elapsed
        if self._fsrThrottle < 0.1 then return end
        self._fsrThrottle = 0

        local now = GetTime()
        local remaining = fsrEndTime - now

        local isClassic = sfui.isClassic or sfui.isCamelot or
            (sfui.compat and (sfui.compat.has.camelot or sfui.compat.is_classic_era or sfui.compat.is_classic))
        local resource = common.get_primary_resource()
        if resource == nil and UnitPowerType then
            resource = UnitPowerType("player")
        end

        local isMana = (resource == 0 or resource == Enum.PowerType.Mana)

        if not isClassic or not isMana or remaining <= 0 then
            stop_fsr_timer()
            return
        end

        if self.fsrTimerText then
            self.fsrTimerText:SetFormattedText("%.1f", remaining)
            if not self.fsrTimerText:IsShown() then
                self.fsrTimerText:Show()
            end
        end
    end

    function start_fsr_timer()
        local isClassic = sfui.isClassic or sfui.isCamelot or
            (sfui.compat and (sfui.compat.has.camelot or sfui.compat.is_classic_era or sfui.compat.is_classic))
        if not isClassic then return end

        local resource = common.get_primary_resource()
        if resource == nil and UnitPowerType then
            resource = UnitPowerType("player")
        end
        local isMana = (resource == 0 or resource == Enum.PowerType.Mana)
        if not isMana then return end

        fsrEndTime = GetTime() + 5.0
        local bar = get_bar_minus_1()
        if bar then
            bar._fsrThrottle = 0
            if bar.fsrTimerText then
                bar.fsrTimerText:SetFormattedText("%.1f", 5.0)
                bar.fsrTimerText:Show()
            end
            if not bar._fsrOnUpdateActive then
                bar:SetScript("OnUpdate", on_fsr_update)
                bar._fsrOnUpdateActive = true
            end
            update_bar_visibility()
        end
    end

    function update_hunter_ammo_text()
        if not bar_minus_1 or not bar_minus_1.ammoText then return end
        if not bar_minus_1.backdrop or not bar_minus_1.backdrop:IsShown() then
            bar_minus_1.ammoText:Hide()
            return
        end

        local usesAmmo = (_G.UnitUsesAmmo and _G.UnitUsesAmmo("player"))
        if usesAmmo == nil then
            local rangedID = _G.GetInventoryItemID and _G.GetInventoryItemID("player", 18)
            usesAmmo = rangedID ~= nil
        end

        if not usesAmmo then
            bar_minus_1.ammoText:Hide()
            return
        end

        local ammoCount = _G.GetInventoryItemCount and _G.GetInventoryItemCount("player", 0) or 0
        if issecretvalue and issecretvalue(ammoCount) then
            bar_minus_1.ammoText:SetText("")
            bar_minus_1.ammoText:Show()
            return
        end
        if ammoCount <= 0 then
            bar_minus_1.ammoText:SetText("0")
            bar_minus_1.ammoText:SetTextColor(1.0, 0.3, 0.3, 0.9)
        else
            bar_minus_1.ammoText:SetText(tostring(ammoCount))
            if ammoCount <= 100 then
                bar_minus_1.ammoText:SetTextColor(1.0, 0.3, 0.3, 0.9)
            elseif ammoCount <= 500 then
                bar_minus_1.ammoText:SetTextColor(1.0, 0.82, 0.2, 0.9)
            else
                bar_minus_1.ammoText:SetTextColor(1, 1, 1, 0.9)
            end
        end
        bar_minus_1.ammoText:Show()
    end

    function update_bar_minus_1()
        local cfg = sfui.config.powerBar
        local specID = common.get_current_spec_id()
        local isCamelotSpec = is_camelot_or_classic() or (specID and specID >= 1482 and specID <= 14913)
        local hide = sfui.isRetail and not isCamelotSpec and common.is_spec_in_list(cfg.hiddenSpecs, specID)

        if not cfg.enabled or is_dragonflying() or hide then
            if bar_minus_1 and bar_minus_1.backdrop then bar_minus_1.backdrop:Hide() end
            if bar_minus_1 and bar_minus_1.ammoText then bar_minus_1.ammoText:Hide() end
            stop_fsr_timer()
            return
        end
        local bar = get_bar_minus_1()
        local resource = common.get_primary_resource()
        if resource == nil and UnitPowerType then
            resource = UnitPowerType("player")
        end
        resource = resource or 0
        if resource ~= 0 and resource ~= Enum.PowerType.Mana then
            stop_fsr_timer()
        end
        local max, current = UnitPowerMax("player", resource), UnitPower("player", resource)
        if not max or not current then return end
        bar:SetMinMaxValues(0, max)
        bar:SetValue(current)
        local color
        local pClass = common.get_player_class()
        if pClass == "DRUID" then
            local form = (GetShapeshiftFormID and GetShapeshiftFormID()) or 0
            if resource == Enum.PowerType.Rage or (common.is_druid_bear_form and common.is_druid_bear_form(form)) or form == 5 or form == 8 then
                color = common.get_spec_color_table(14844)
            elseif resource == Enum.PowerType.Energy or form == 1 then
                color = common.get_spec_color_table(14842)
            elseif resource == 0 or resource == Enum.PowerType.Mana then
                local sID = common.get_current_spec_id()
                if sID == 14841 or sID == 102 or sID == 14843 or sID == 105 then
                    color = common.get_spec_color_table(sID)
                else
                    color = common.get_spec_color_table(1484)
                end
            else
                color = common.get_class_or_spec_color()
            end
        elseif cfg.useClassColor then
            color = common.get_class_or_spec_color()
        else
            color = common.get_resource_color(resource)
        end
        if color then
            local r, g, b = common.unpack_color(color)
            bar:SetStatusBarColor(r, g, b)
        end

        -- Marker logic
        if specID == 258 then -- Shadow Priest (55% threshold)
            bar.marker:ClearAllPoints()
            bar.marker:SetPoint("LEFT", bar, "LEFT", bar:GetWidth() * 0.55, 0)
            bar.marker:SetHeight(bar:GetHeight())
            bar.marker:Show()
        elseif specID == 1480 and max and not (issecretvalue and issecretvalue(max)) and max > 99 then -- Devourer Demon Hunter (100 value)
            bar.marker:ClearAllPoints()
            local width = bar:GetWidth()
            local pct = 100 / max
            bar.marker:SetPoint("LEFT", bar, "LEFT", width * pct, 0)
            bar.marker:SetHeight(bar:GetHeight())
            bar.marker:Show()
        else
            bar.marker:Hide()
        end

        update_hunter_ammo_text()
    end

    -- UpdateFillPosition removed (Secret Values cannot be used in arithmetic).
    -- We rely on StatusBar:SetValue() to handle secure values internally.

    function get_bar0()
        if bar0 then return bar0 end
        local bar = common.create_bar("bar0", "StatusBar", UIParent, nil, "healthBar")
        bar0 = bar

        local texturePath = sfui.widgets.get_bar_texture()
        if not texturePath or texturePath == "" then
            local textureName = SfuiDB and SfuiDB.barTexture
            local LSM = LibStub("LibSharedMedia-3.0", true)
            if LSM and textureName then
                texturePath = LSM:Fetch("statusbar", textureName)
            end
        end
        if not texturePath or texturePath == "" then
            texturePath = cfg.barTexture
        end
        if texturePath and texturePath ~= "" then
            bar:SetStatusBarTexture(texturePath)
        end

        local healPredBar = CreateFrame("StatusBar", nil, bar)
        healPredBar:SetFrameLevel(bar:GetFrameLevel() + 1)
        healPredBar:SetStatusBarTexture(texturePath)
        healPredBar:SetStatusBarColor(0.0, 0.8, 0.6, 0.5)
        healPredBar:GetStatusBarTexture():SetBlendMode("ADD")
        healPredBar:EnableMouse(false)
        bar.healPredBar = healPredBar

        local absorbBar = CreateFrame("StatusBar", nil, bar)
        absorbBar:SetFrameLevel(bar:GetFrameLevel() + 2)
        absorbBar:SetStatusBarTexture(texturePath)
        absorbBar:GetStatusBarTexture():SetBlendMode("ADD")
        absorbBar:EnableMouse(false)
        bar.absorbBar = absorbBar

        bar:EnableMouse(false)

        -- configure healthbar backdrop mouse handling for player context menu
        local backdrop = bar.backdrop
        if backdrop then
            backdrop:EnableMouse(true)
            backdrop:SetClampedToScreen(true)
            backdrop:SetScript("OnMouseUp", function(self, button)
                if button == "RightButton" then
                    local unit = (UnitHasVehicleUI and UnitHasVehicleUI("player") and "vehicle") or "player"
                    local which = (unit == "vehicle") and "VEHICLE" or "SELF"
                    local contextData = {
                        unit = unit,
                        fromPlayerFrame = true,
                        ownerFrame = self,
                    }
                    if _G.UnitPopup_OpenMenu then
                        _G.UnitPopup_OpenMenu(which, contextData)
                    elseif _G.ToggleDropDownMenu and _G.PlayerFrameDropDown then
                        _G.ToggleDropDownMenu(1, nil, _G.PlayerFrameDropDown, "cursor")
                    end
                end
            end)
        end

        sfui.theme.RegisterBar(bar, "health")
        get_stance_badge()

        if sfui.movers and sfui.movers.Register and bar.backdrop then
            sfui.movers.Register(bar.backdrop, {
                key = "healthbar",
                label = "player health bar",
                preferredPoint = "BOTTOM",
                customSize = function()
                    return bar.backdrop:GetWidth(), bar.backdrop:GetHeight()
                end,
                getPoint = function()
                    local hCfg = sfui.config.healthBar
                    local pt = (SfuiDB and SfuiDB.healthBarPoint) or "BOTTOM"
                    local relPt = (SfuiDB and SfuiDB.healthBarRelPoint) or pt
                    local x = (SfuiDB and SfuiDB.healthBarX) or (hCfg and hCfg.pos and hCfg.pos.x) or 0
                    local y = (SfuiDB and SfuiDB.healthBarY) or (hCfg and hCfg.pos and hCfg.pos.y) or 150
                    return pt, UIParent, relPt, x, y
                end,
                setPoint = function(point, relTo, relPoint, x, y)
                    SfuiDB = SfuiDB or {}
                    SfuiDB.healthBarPoint = point
                    SfuiDB.healthBarRelPoint = relPoint
                    SfuiDB.healthBarX = x
                    SfuiDB.healthBarY = y
                    update_bar_positions()
                    if sfui.movers and sfui.movers.isUnlocked then
                        if sfui.trackedicons and sfui.trackedicons.SyncMovers then
                            sfui.trackedicons.SyncMovers()
                        end
                        if sfui.trackedbuffs and sfui.trackedbuffs.SyncMover then
                            sfui.trackedbuffs.SyncMover()
                        end
                    end
                end,
                resetPosition = function()
                    SfuiDB = SfuiDB or {}
                    local hCfg = sfui.config.healthBar
                    SfuiDB.healthBarPoint = "BOTTOM"
                    SfuiDB.healthBarRelPoint = "BOTTOM"
                    SfuiDB.healthBarX = (hCfg and hCfg.pos and hCfg.pos.x) or 0
                    SfuiDB.healthBarY = (hCfg and hCfg.pos and hCfg.pos.y) or 150
                    update_bar_positions()
                    if sfui.movers and sfui.movers.isUnlocked then
                        if sfui.trackedicons and sfui.trackedicons.SyncMovers then
                            sfui.trackedicons.SyncMovers()
                        end
                        if sfui.trackedbuffs and sfui.trackedbuffs.SyncMover then
                            sfui.trackedbuffs.SyncMover()
                        end
                    end
                end,
                isEnabled = function()
                    return bar.backdrop ~= nil and (sfui.config.healthBar and sfui.config.healthBar.enabled ~= false)
                end,
                onEnterEditMode = function()
                    bar.backdrop:Show()
                    bar.backdrop:SetAlpha(1)
                end,
                onExitEditMode = function()
                    update_bar_positions()
                end,
            })
        end

        return bar
    end

    function update_bar0(current, maxVal)
        local cfg = sfui.config.healthBar
        if not cfg.enabled then return end
        local bar = get_bar0()
        if not maxVal or not current then return end
        bar:SetMinMaxValues(0, maxVal)
        bar:SetValue(current)

        local fgColor = SfuiDB.healthBarColor or cfg.color
        if fgColor then
            bar:SetStatusBarColor(fgColor[1], fgColor[2], fgColor[3], fgColor[4] or 1)
        end

        local bgColor = SfuiDB.healthBarBackdropColor or cfg.backdrop.color
        if bgColor and bar.backdrop then
            bar.backdrop:SetBackdropColor(bgColor[1], bgColor[2], bgColor[3], bgColor[4] or 0.5)
        end

        local width, height = bar:GetSize()
        local healPred = bar.healPredBar
        healPred:SetSize(width, height)
        healPred:SetMinMaxValues(0, maxVal)
        healPred:ClearAllPoints()
        healPred:SetPoint("TOPLEFT", bar:GetStatusBarTexture(), "TOPRIGHT", 0, 0)

        local incomingHeals = (UnitGetIncomingHeals and UnitGetIncomingHeals("player")) or 0
        healPred:SetValue(incomingHeals)

        local absorbBar = bar.absorbBar
        absorbBar:SetSize(width, height); absorbBar:SetMinMaxValues(0, maxVal)
        absorbBar:ClearAllPoints()
        absorbBar:SetPoint("TOPLEFT", healPred:GetStatusBarTexture(), "TOPRIGHT", 0, 0)
        local absorbAmount = (UnitGetTotalAbsorbs and UnitGetTotalAbsorbs("player")) or 0
        absorbBar:SetValue(absorbAmount)
        local color = SfuiDB.absorbBarColor or (cfg and cfg.absorbBarColor)
        absorbBar:SetStatusBarColor(common.unpack_color(color))
    end

    local WARRIOR_STANCES = {
        [1] = { name = "battle stance", spellID = 2457, defaultIcon = 132349 },    -- Ability_Warrior_OffensiveStance
        [2] = { name = "defensive stance", spellID = 71, defaultIcon = 132341 },   -- Ability_Warrior_DefensiveStance
        [3] = { name = "berserker stance", spellID = 2458, defaultIcon = 132275 }, -- Ability_Warrior_InnerRage
    }

    local DRUID_FORMS = {
        [1066]  = 136034, -- Aquatic Form
        [768]   = 132115, -- Cat Form
        [5487]  = 132276, -- Bear Form
        [9634]  = 132276, -- Dire Bear Form
        [783]   = 132144, -- Travel Form
        [24858] = 136036, -- Moonkin Form
        [33891] = 132145, -- Tree of Life
        [33943] = 136077, -- Flight Form
        [40120] = 136078, -- Swift Flight Form
    }

    get_stance_badge = function()
        if stance_badge then return stance_badge end
        local isCamelot = sfui.isCamelot or (sfui.compat and sfui.compat.is_camelot)
        local playerClass = common.get_player_class()
        if not (isCamelot and (playerClass == "WARRIOR" or playerClass == "DRUID")) then return nil end

        local bar = get_bar0()
        if not bar or not bar.backdrop then return nil end

        local badge = CreateFrame("Frame", "sfui_StanceBadge", bar.backdrop)
        badge:SetSize(18, 18)
        badge:SetFrameStrata(bar.backdrop:GetFrameStrata() or "MEDIUM")
        badge:SetFrameLevel((bar.backdrop:GetFrameLevel() or 1) + 20)

        local icon = badge:CreateTexture(nil, "ARTWORK")
        badge.icon = icon
        if sfui.common and sfui.common.apply_round_icon_style then
            sfui.common.apply_round_icon_style(badge, icon, 1)
        end

        badge:EnableMouse(false)

        stance_badge = badge
        return badge
    end

    update_stance_badge = function()
        local isCamelot = sfui.isCamelot or (sfui.compat and sfui.compat.is_camelot)
        local playerClass = common.get_player_class()
        if not (isCamelot and (playerClass == "WARRIOR" or playerClass == "DRUID")) then
            if stance_badge then stance_badge:Hide() end
            return
        end

        local badge = get_stance_badge()
        if not badge or not bar0 or not bar0.backdrop then return end

        if not bar0.backdrop:IsShown() then
            badge:Hide()
            return
        end

        badge:ClearAllPoints()
        badge:SetPoint("CENTER", bar0.backdrop, "TOP", 0, 0)

        local form = (GetShapeshiftForm and GetShapeshiftForm()) or 0
        local texture, spellID

        if playerClass == "DRUID" then
            -- If GetShapeshiftForm() returned 0, verify whether any form button is currently active
            if form == 0 and GetNumShapeshiftForms and GetShapeshiftFormInfo then
                local num = GetNumShapeshiftForms()
                for i = 1, num do
                    local formTexture, isActive, _, formSpellID = GetShapeshiftFormInfo(i)
                    if isActive then
                        form = i
                        texture = formTexture
                        spellID = formSpellID
                        break
                    end
                end
            end

            -- Druid in caster (humanoid) form: hide stance/form badge
            if form == 0 then
                badge:Hide()
                return
            end

            if not texture and GetShapeshiftFormInfo then
                local formTexture, _, _, formSpellID = GetShapeshiftFormInfo(form)
                if formTexture and formTexture ~= "" then
                    texture = formTexture
                end
                if formSpellID and formSpellID > 0 then
                    spellID = formSpellID
                end
            end

            if not texture and spellID then
                texture = common.get_spell_icon(spellID) or DRUID_FORMS[spellID]
            end

            if texture then
                badge.icon:SetTexture(texture)
                badge:Show()
            else
                badge:Hide()
            end
        elseif playerClass == "WARRIOR" then
            -- Warrior is always in a stance in Classic / Camelot; default to Battle Stance (1)
            if form == 0 then form = 1 end
            local stanceInfo = WARRIOR_STANCES[form] or WARRIOR_STANCES[1]

            if GetShapeshiftFormInfo then
                local formTexture, _, _, formSpellID = GetShapeshiftFormInfo(form)
                if formTexture and formTexture ~= "" then
                    texture = formTexture
                end
                if formSpellID and formSpellID > 0 then
                    spellID = formSpellID
                end
            end

            if not spellID then spellID = stanceInfo.spellID end
            if not texture and spellID then
                texture = common.get_spell_icon(spellID)
            end
            if not texture then
                texture = stanceInfo.defaultIcon
            end

            if texture then
                badge.icon:SetTexture(texture)
                badge:Show()
            else
                badge:Hide()
            end
        end
    end

    function get_rune_bar()
        if rune_bar then return rune_bar end
        local container = CreateFrame("Frame", "sfui_runeBar", UIParent)
        container:SetHeight(20)

        container.runes = {}

        -- Resolve texture once
        local texturePath = sfui.widgets.get_bar_texture()
        if not texturePath or texturePath == "" then
            local textureName = SfuiDB and SfuiDB.barTexture
            local LSM = LibStub("LibSharedMedia-3.0", true)
            if LSM and textureName then
                texturePath = LSM:Fetch("statusbar", textureName)
            end
        end
        if not texturePath or texturePath == "" then
            texturePath = cfg.barTexture
        end

        for i = 1, 6 do
            local rune = CreateFrame("StatusBar", nil, container, "BackdropTemplate")
            rune:SetStatusBarTexture(texturePath)
            rune:SetStatusBarColor(1, 1, 1) -- Set later

            -- Default backdrop; overridden by theme block below if theme engine is loaded
            rune:SetBackdrop(sfui.widgets.FLAT_BACKDROP)
            rune:SetBackdropColor(0.1, 0.1, 0.1, 0.8)
            rune:SetBackdropBorderColor(0, 0, 0, 1)

            -- Theme engine: register rune bar so it automatically follows theme & barStyle
            rune.backdrop = rune
            sfui.theme.RegisterBar(rune, "rune")

            container.runes[i] = rune
        end

        -- Rune updates are handled by RUNE_POWER_UPDATE event (line 716, 737-740)
        -- OnUpdate removed to eliminate 20fps polling overhead

        rune_bar = container
        return rune_bar
    end

    -- Pre-allocated comparator to avoid closure allocation on every table.sort call
    local function runeInfoComparator(a, b)
        if a.ready and not b.ready then return true end
        if not a.ready and b.ready then return false end
        if not a.ready and not b.ready then
            if a.expiration ~= b.expiration then
                return a.expiration < b.expiration
            end
        end
        return a.id < b.id
    end

    local function rune_bar_on_update(self, elapsed)
        local acc = (self._elapsed or 0) + elapsed
        if acc < 0.02 then
            self._elapsed = acc
            return
        end
        self._elapsed = 0

        local now = GetTime()
        local anyRecharging = false
        local needsRefresh = false
        local runes = self.runes

        for i = 1, 6 do
            local rune = runes[i]
            if rune and not rune.ready then
                local dur = (rune.duration and rune.duration > 0) and rune.duration or 1
                local start = rune.start or 0
                if start > 0 then
                    local current = now - start
                    if current >= dur then
                        needsRefresh = true
                    else
                        anyRecharging = true
                        rune:SetValue(current > 0 and current or 0)
                    end
                end
            end
        end

        if needsRefresh then
            update_rune_bar()
        elseif not anyRecharging then
            self._onUpdateActive = false
            self:SetScript("OnUpdate", nil)
        end
    end

    function update_rune_bar()
        local secResource = common.get_secondary_resource()
        if secResource ~= Enum.PowerType.Runes then
            if rune_bar then
                if rune_bar._onUpdateActive then
                    rune_bar._onUpdateActive = false
                    rune_bar:SetScript("OnUpdate", nil)
                end
                rune_bar:Hide()
            end
            return
        end

        local bar = get_rune_bar()

        local healthWidth = cfg.healthBar.width
        local maxTotalWidth = healthWidth * 0.8
        local spacing = 2
        local numRunes = 6

        -- Integer division for perfect pixel alignment
        local runeWidth = math.floor((maxTotalWidth - (spacing * (numRunes - 1))) / numRunes)
        local usedWidth = (runeWidth * numRunes) + (spacing * (numRunes - 1))

        local runeHeight = 10

        if bar._lastUsedWidth ~= usedWidth or bar._lastRuneHeight ~= runeHeight then
            bar._lastUsedWidth = usedWidth
            bar._lastRuneHeight = runeHeight
            bar:SetSize(usedWidth, runeHeight)
            -- Update tracked bars layout to respect Rune Bar presence
            sfui.trackedbars.ForceLayoutUpdate()
        end

        -- Sorting Logic — reuse pre-allocated table to avoid GC pressure
        local runeInfo = bar._runeInfo
        if not runeInfo then
            runeInfo = {}
            for i = 1, 6 do runeInfo[i] = { id = i, ready = false, expiration = 0, start = 0, duration = 0 } end
            bar._runeInfo = runeInfo
        end
        for i = 1, 6 do
            local start, duration, ready = GetRuneCooldown(i)
            local entry = runeInfo[i]
            entry.id = i
            entry.ready = ready
            entry.start = start or 0
            entry.duration = duration or 0
            entry.expiration = (not ready and start and duration and duration > 0) and (start + duration) or 0
        end

        table.sort(runeInfo, runeInfoComparator)

        local specColor = common.get_class_or_spec_color()
        local now = GetTime()
        local anyRecharging = false

        -- Position frames according to sorted order
        for pos = 1, 6 do
            local info = runeInfo[pos]
            local rune = bar.runes[info.id] -- Get the actual frame for this rune ID

            rune:SetSize(runeWidth, runeHeight)
            rune:ClearAllPoints()
            if pos == 1 then
                rune:SetPoint("LEFT", bar, "LEFT", 0, 0)
            else
                -- Point to the previously positioned rune
                local prevInfo = runeInfo[pos - 1]
                local prevRune = bar.runes[prevInfo.id]
                rune:SetPoint("LEFT", prevRune, "RIGHT", spacing, 0)
            end

            -- Store state on the frame for OnUpdate
            rune.start = info.start
            rune.duration = info.duration
            rune.ready = info.ready

            -- Set Colors
            if info.ready then
                if specColor then
                    local r, g, b = common.unpack_color(specColor)
                    rune:SetStatusBarColor(r, g, b)
                else
                    rune:SetStatusBarColor(1, 0.2, 0.3)
                end
                rune:SetMinMaxValues(0, 1)
                rune:SetValue(1)
            else
                anyRecharging = true
                -- Charging: #444444 (Lighter Grey)
                rune:SetStatusBarColor(0.266, 0.266, 0.266)
                local dur = (info.duration and info.duration > 0) and info.duration or 1
                rune:SetMinMaxValues(0, dur)
                local current = (info.start and info.start > 0) and (now - info.start) or 0
                rune:SetValue(math.max(0, math.min(current, dur)))
            end
        end

        if anyRecharging then
            if not bar._onUpdateActive then
                bar._onUpdateActive = true
                bar._elapsed = 0
                bar:SetScript("OnUpdate", rune_bar_on_update)
            end
        elseif bar._onUpdateActive then
            bar._onUpdateActive = false
            bar:SetScript("OnUpdate", nil)
        end
    end

    function get_bar1()
        if bar1 then return bar1 end
        local cfg = sfui.config.secondaryPowerBar
        local bar = common.create_bar("bar1", "StatusBar", UIParent, nil, "secondaryPowerBar")
        local resource = common.get_secondary_resource()
        local isComboPoints = (resource == Enum.PowerType.ComboPoints)
        local targetH = isComboPoints and (cfg.comboPointHeight or 11) or (cfg.height or 15)
        bar._currentBarHeight = targetH
        local mult = sfui.pixelScale or 1
        local pad = (cfg.backdrop and cfg.backdrop.padding or 2) * mult
        bar:SetSize(cfg.width, targetH)
        if bar.backdrop then
            bar.backdrop:SetSize(cfg.width + pad * 2, targetH + pad * 2)
        end
        bar.TextValue = bar:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        bar.TextValue:SetFont(sfui.common.get_font_file(), cfg.fontSize or 18, "")
        bar.TextValue:SetShadowOffset(1, -1)
        bar.TextValue:SetPoint("CENTER")
        bar1 = bar
        sfui.theme.RegisterBar(bar, "secondary")
        return bar
    end

    function update_bar1()
        local cfg = sfui.config.secondaryPowerBar
        local specID = common.get_current_spec_id()
        local isCamelotSpec = is_camelot_or_classic() or (specID and specID >= 1482 and specID <= 14913)
        local hide = sfui.isRetail and not isCamelotSpec and common.is_spec_in_list(cfg.hiddenSpecs, specID)

        if not cfg.enabled or is_dragonflying() or hide then
            if bar1 and bar1.backdrop then bar1.backdrop:Hide() end
            return
        end

        local resource = common.get_secondary_resource()

        if resource == Enum.PowerType.Runes then
            if bar1 and bar1.backdrop then bar1.backdrop:Hide() end
            return
        end

        if not resource then
            if bar1 and bar1.backdrop then bar1.backdrop:Hide() end
            return
        end

        local max, current = get_secondary_resource_value(resource)
        if not max or (not (issecretvalue and issecretvalue(max)) and max <= 0) then
            if bar1 and bar1.backdrop then bar1.backdrop:Hide() end
            return
        end

        -- Note: secondary resource values (e.g. Fury, Stagger) may also be
        -- secret in some contexts. Always pass through to SetValue unconditionally.
        local bar = get_bar1()
        local isComboPoints = (resource == Enum.PowerType.ComboPoints)
        local targetH = isComboPoints and (cfg.comboPointHeight or 11) or (cfg.height or 15)
        if bar._currentBarHeight ~= targetH then
            bar._currentBarHeight = targetH
            local mult = sfui.pixelScale or 1
            local pad = (cfg.backdrop and cfg.backdrop.padding or 2) * mult
            bar:SetSize(cfg.width, targetH)
            if bar.backdrop then
                bar.backdrop:SetSize(cfg.width + pad * 2, targetH + pad * 2)
            end
            if sfui.trackedbars and sfui.trackedbars.ForceLayoutUpdate then
                sfui.trackedbars.ForceLayoutUpdate()
            end
        end

        if issecretvalue and issecretvalue(current) then
            bar._lastVal = nil
            bar.TextValue:SetText(current)
        elseif bar._lastVal ~= current then
            bar._lastVal = current
            if isComboPoints then
                bar.TextValue:SetText(current)
            else
                local fmt = (common.format_number and common.format_number(current)) or
                    (_G.BreakUpLargeNumbers and _G.BreakUpLargeNumbers(current)) or tostring(current)
                bar.TextValue:SetText(fmt)
            end
        end
        bar:SetMinMaxValues(0, max)
        bar:SetValue(current)

        local color
        local pClass = common.get_player_class()
        if pClass == "DRUID" then
            local form = (GetShapeshiftFormID and GetShapeshiftFormID()) or 0
            if resource == Enum.PowerType.ComboPoints or form == 1 then
                color = common.get_spec_color_table(14842)
            elseif resource == Enum.PowerType.Rage or (common.is_druid_bear_form and common.is_druid_bear_form(form)) or form == 5 or form == 8 then
                color = common.get_spec_color_table(14844)
            elseif resource == 0 or resource == Enum.PowerType.Mana then
                local sID = common.get_current_spec_id()
                if sID == 14841 or sID == 102 or sID == 14843 or sID == 105 then
                    color = common.get_spec_color_table(sID)
                else
                    color = common.get_spec_color_table(1484)
                end
            else
                color = common.get_class_or_spec_color()
            end
        elseif cfg.useClassColor then
            color = common.get_class_or_spec_color()
        else
            color = common.get_resource_color(resource)
        end
        if color then
            local r, g, b = common.unpack_color(color)
            bar:SetStatusBarColor(r, g, b)
        end
    end

    local function create_icon(parent, name, size, spellID)
        local frame = CreateFrame("Frame", name, parent)
        frame:SetSize(size, size)

        local texture = frame:CreateTexture(nil, "BACKGROUND")
        texture:SetAllPoints()
        local spellTexture = common.get_spell_icon(spellID)
        texture:SetTexture(spellTexture or "Interface\\Icons\\INV_Misc_QuestionMark")
        sfui.common.set_square_icon_coords(texture)
        frame.texture = texture

        local cd = CreateFrame("Cooldown", name .. "Cooldown", frame, "CooldownFrameTemplate")
        cd:SetAllPoints()
        frame.cooldown = cd

        local text = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        text:SetFont(sfui.common.get_font_file(), 10, "OUTLINE")
        text:SetPoint("TOP", frame, "BOTTOM", 0, -2)
        frame.countText = text

        return frame
    end

    get_vigor_bar = function()
        if vigor_bar then return vigor_bar end
        local bar = common.create_bar("vigorBar", "StatusBar", UIParent)
        bar.TextValue = bar:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        bar.TextValue:SetFont(sfui.common.get_font_file(), cfg.secondaryPowerBar.fontSize, "")
        bar.TextValue:SetShadowOffset(1, -1); bar.TextValue:SetPoint("CENTER")
        local iconSize = 40
        bar.whirlingSurgeIcon = create_icon(bar, "sfui_WhirlingSurgeIcon", iconSize, 361584)
        bar.secondWindIcon = create_icon(bar, "sfui_SecondWindIcon", iconSize, 425782)
        bar.staticChargeIcon = create_icon(bar, "sfui_StaticChargeIcon", iconSize, 418590)
        bar.staticChargeIcon.countText:ClearAllPoints()
        bar.staticChargeIcon.countText:SetPoint("CENTER", bar.staticChargeIcon, "CENTER", 0, 0)
        bar.staticChargeIcon:Hide()
        vigor_bar = bar
        sfui.theme.RegisterBar(bar, "vigor")
        return bar
    end

    function update_vigor_bar()
        local cfg = sfui.config.vigorBar
        if not cfg.enabled or not is_dragonflying() then
            if vigor_bar then
                vigor_bar.backdrop:Hide()
            end
            return
        end
        local bar = get_vigor_bar()
        local chargesInfo = C_Spell.GetSpellCharges(372608)
        if chargesInfo then
            bar:SetMinMaxValues(0, chargesInfo.maxCharges)
            bar:SetValue(chargesInfo.currentCharges)
            if issecretvalue and issecretvalue(chargesInfo.currentCharges) then
                bar._lastCharges = nil
                bar.TextValue:SetText(chargesInfo.currentCharges)
            elseif bar._lastCharges ~= chargesInfo.currentCharges then
                bar._lastCharges = chargesInfo.currentCharges
                bar.TextValue:SetFormattedText("%d", chargesInfo.currentCharges)
            end
        end

        if cfg.color then
            bar:SetStatusBarColor(cfg.color[1], cfg.color[2], cfg.color[3])
        end

        local surgeSpellID = is_player_spell(418592) and 418592 or 361584

        local surgeTexture = common.get_spell_icon(surgeSpellID)
        bar.whirlingSurgeIcon.texture:SetTexture(surgeTexture or "Interface\\Icons\\INV_Misc_QuestionMark")
        bar.whirlingSurgeIcon.texture:SetDesaturated(false)
        bar.whirlingSurgeIcon.countText:SetText("")

        local wsStart, wsDur = common.get_spell_cooldown(surgeSpellID)
        if wsStart and wsDur and not (issecretvalue and (issecretvalue(wsStart) or issecretvalue(wsDur))) and wsStart > 0 and wsDur > 0 then
            bar.whirlingSurgeIcon.cooldown:SetCooldown(wsStart, wsDur)
        else
            bar.whirlingSurgeIcon.cooldown:Clear()
        end

        local scAura = C_UnitAuras.GetPlayerAuraBySpellID(418590)
        if scAura and (issecretvalue(scAura.applications) or (type(scAura.applications) == "number" and scAura.applications > 0)) then
            bar.staticChargeIcon:Show(); bar.staticChargeIcon.countText:SetText(scAura.applications)
        else
            bar.staticChargeIcon:Hide()
        end

        local swStart, swDur = common.get_spell_cooldown(425782)
        local swCharges = C_Spell.GetSpellCharges(425782)
        if swStart and swDur and not (issecretvalue and (issecretvalue(swStart) or issecretvalue(swDur))) and swStart > 0 and swDur > 0 then
            bar.secondWindIcon.cooldown:SetCooldown(swStart, swDur)
        else
            bar.secondWindIcon.cooldown:Clear()
        end
        bar.secondWindIcon.countText:SetText(swCharges and swCharges.currentCharges or "")
    end

    get_mount_speed_bar = function()
        if mount_speed_bar then return mount_speed_bar end
        local bar = common.create_bar("mountSpeedBar", "StatusBar", UIParent)
        bar.TextValue = bar:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        bar.TextValue:SetFont(sfui.common.get_font_file(), 12, "")
        bar.TextValue:SetShadowOffset(1, -1)
        bar.TextValue:SetPoint("CENTER")
        bar.lastSpeed = 0 -- Cache for change detection
        bar:SetMinMaxValues(0, 1200)
        bar:SetValue(0)

        -- Speed requires polling as there is no gliding speed event.
        -- OnUpdate is installed/removed dynamically by update_mount_speed_bar_internal
        -- to avoid permanent 20fps polling when not dragonflying.
        bar._onUpdate = function(self, elapsed)
            self.timer = (self.timer or 0) + elapsed
            if self.timer > 0.05 then -- Throttled to 20fps
                self.timer = 0
                update_mount_speed_bar_internal()
            end
        end

        mount_speed_bar = bar
        sfui.theme.RegisterBar(bar, "mountspeed")
        return bar
    end

    update_mount_speed_bar_internal = function()
        local cfg = sfui.config.mountSpeedBar
        if not cfg.enabled or not is_dragonflying() then
            if mount_speed_bar then
                mount_speed_bar.backdrop:Hide()
                if mount_speed_bar._onUpdateActive then
                    sfui.events.UnregisterUpdate("MountSpeedBar")
                    mount_speed_bar:SetScript("OnUpdate", nil)
                    mount_speed_bar._onUpdateActive = false
                end
            end
            return
        end
        local bar = mount_speed_bar or get_mount_speed_bar()

        -- Install update loop only when actually dragonflying
        if not bar._onUpdateActive then
            sfui.events.RegisterUpdate("MountSpeedBar", 0.05, update_mount_speed_bar_internal)
            bar._onUpdateActive = true
        end

        local forwardSpeed
        if C_PlayerInfo and C_PlayerInfo.GetGlidingInfo then
            local _, _, fs = C_PlayerInfo.GetGlidingInfo()
            forwardSpeed = fs
        end

        if not forwardSpeed then
            bar:SetValue(0)
            if bar.lastSpeed ~= 0 then
                bar.TextValue:SetText("0")
                bar.lastSpeed = 0
            end
            return
        end

        if issecretvalue and issecretvalue(forwardSpeed) then
            bar:SetValue(forwardSpeed)
            return
        end

        local num = tonumber(forwardSpeed)
        if num and num == num and num >= -3.4e38 and num <= 3.4e38 then
            local speed = num * 14.286
            if speed == speed and speed >= -3.4e38 and speed <= 3.4e38 then
                bar:SetValue(speed)
                if math.abs(speed - (bar.lastSpeed or 0)) > 5 then
                    bar.TextValue:SetFormattedText("%d", speed)
                    bar.lastSpeed = speed
                end
            else
                bar:SetValue(0)
            end
        else
            bar:SetValue(0)
        end

        local aura = C_UnitAuras and C_UnitAuras.GetPlayerAuraBySpellID and C_UnitAuras.GetPlayerAuraBySpellID(377234)
        if aura then
            bar:SetStatusBarColor(1, 0, 1)
        else
            if cfg.color then
                bar:SetStatusBarColor(cfg.color[1], cfg.color[2], cfg.color[3])
            else
                bar:SetStatusBarColor(1, 1, 1) -- Default to White
            end
        end
    end


    sfui.bars.update_mount_speed_bar = update_mount_speed_bar_internal
    sfui.bars.get_bar0 = get_bar0
    sfui.bars.get_bar_minus_1 = get_bar_minus_1
    sfui.bars.get_bar1 = get_bar1
    sfui.bars.get_rune_bar = get_rune_bar
    sfui.bars.update_bar_positions = update_bar_positions
    sfui.bars.UpdatePositions = update_bar_positions
    sfui.bars.update_bar_visibility = update_bar_visibility
    sfui.bars.UpdateVisibility = update_bar_visibility
    sfui.bars.get_stance_badge = get_stance_badge
    sfui.bars.update_stance_badge = update_stance_badge
    sfui.bars.get_warrior_stance_badge = get_stance_badge
    sfui.bars.update_warrior_stance_badge = update_stance_badge

    function sfui.bars.set_bar_texture(arg1, arg2)
        local texturePath = (type(arg1) == "string") and arg1 or arg2
        if not texturePath or texturePath == "" then return end

        cfg.barTexture = texturePath
        if sfui.config then sfui.config.barTexture = texturePath end

        local function applyTexture(b)
            if not b then return end
            if b.SetStatusBarTexture then b:SetStatusBarTexture(texturePath) end
        end

        applyTexture(bar_minus_1)
        if bar0 then
            applyTexture(bar0)
            applyTexture(bar0.healPredBar)
            applyTexture(bar0.absorbBar)
            applyTexture(bar0.lossBar)
        end
        applyTexture(bar1)
        applyTexture(vigor_bar)
        applyTexture(mount_speed_bar)
        if rune_bar and rune_bar.runes then
            for _, rune in ipairs(rune_bar.runes) do
                applyTexture(rune)
            end
        end
        if not sfui.isRetail then
            if sfui.swing and sfui.swing.SetBarTexture then sfui.swing.SetBarTexture(texturePath) end
            if sfui.threat and sfui.threat.SetBarTexture then sfui.threat.SetBarTexture(texturePath) end
            if sfui.target and sfui.target.SetBarTexture then sfui.target.SetBarTexture(texturePath) end
            if sfui.pet and sfui.pet.SetBarTexture then sfui.pet.SetBarTexture(texturePath) end
        else
            if sfui.soulfragments and sfui.soulfragments.SetBarTexture then
                sfui.soulfragments.SetBarTexture(texturePath)
            end
        end

        if sfui.experience and sfui.experience.SetBarTexture then
            sfui.experience.SetBarTexture(texturePath)
        end

        sfui.bars:on_state_changed()
    end

    function sfui.bars:on_state_changed()
        update_bar_minus_1()
        local max, current = UnitHealthMax("player"), UnitHealth("player")
        update_bar0(current, max)
        update_bar1()
        update_vigor_bar()
        update_rune_bar()
        update_mount_speed_bar_internal()
        update_stance_badge()
        update_bar_visibility()
    end

    function sfui.bars.update_settings()
        sfui.bars:on_state_changed()
    end

    function sfui.bars:update_health_bar_position()
        update_bar_positions()
    end

    local talentStateTimer = nil
    local function debounced_talent_state_change()
        if talentStateTimer then
            talentStateTimer:Cancel()
            talentStateTimer = nil
        end
        local C_Timer = _G.C_Timer
        if C_Timer and C_Timer.NewTimer then
            talentStateTimer = C_Timer.NewTimer(0.15, function()
                talentStateTimer = nil
                invalidate_dragonflying_cache()
                sfui.bars:on_state_changed()
            end)
        else
            invalidate_dragonflying_cache()
            sfui.bars:on_state_changed()
        end
    end

    local function on_event(event, unit, ...)
        if (event == "CHARACTER_POINTS_CHANGED" or event == "TRAIT_TREE_CURRENCY_INFO_UPDATED") and sfui.isRetail then
            return
        end
        if event == "PLAYER_TALENT_UPDATE" or event == "CHARACTER_POINTS_CHANGED" or event == "TRAIT_CONFIG_UPDATED" or event == "TRAIT_TREE_CURRENCY_INFO_UPDATED" then
            debounced_talent_state_change()
        elseif event == "PLAYER_SPECIALIZATION_CHANGED" or event == "ACTIVE_TALENT_GROUP_CHANGED" or event == "UPDATE_SHAPESHIFT_FORM" or event == "UPDATE_SHAPESHIFT_FORMS" or event == "PLAYER_MOUNT_DISPLAY_CHANGED" or event == "PLAYER_ENTERING_WORLD" or event == "UNIT_ENTERED_VEHICLE" or event == "UNIT_EXITED_VEHICLE" or event == "VEHICLE_UPDATE" or event == "UPDATE_VEHICLE_ACTIONBAR" or event == "UPDATE_OVERRIDE_ACTIONBAR" or event == "UPDATE_POSSESS_BAR" or event == "UPDATE_BONUS_ACTIONBAR" then
            invalidate_dragonflying_cache()
            sfui.bars:on_state_changed()
        elseif event == "PLAYER_CAN_GLIDE_CHANGED" or event == "PLAYER_IS_GLIDING_CHANGED" then
            invalidate_dragonflying_cache()
            update_vigor_bar()
            update_mount_speed_bar_internal()
            update_bar_visibility()
        elseif event == "PLAYER_REGEN_DISABLED" or event == "PLAYER_REGEN_ENABLED" or event == "PLAYER_TARGET_CHANGED" then
            if not should_throttle("visibility") then
                update_bar_visibility()
            end
        elseif event == "SPELL_UPDATE_CHARGES" then
            update_vigor_bar()
        elseif event == "RUNE_POWER_UPDATE" then
            update_rune_bar()
        end
    end

    -- Unit events: player-only via the central unit-event frame.
    local function on_unit_power(event)
        if event == "UNIT_DISPLAYPOWER" then
            sfui.bars:on_state_changed()
            return
        end

        local inCombat = sfui.common.is_in_combat()
        local hasEnemyTarget = UnitCanAttack("player", "target")
        local alwaysShow = (SfuiDB and (SfuiDB.bars_oocAlways or SfuiDB.bars_alwaysShow))
        if not inCombat and not hasEnemyTarget and not alwaysShow and (SfuiDB and SfuiDB.bars_showPowerMissing) then
            update_bar_visibility()
        end

        local pShown = bar_minus_1 and bar_minus_1.backdrop and bar_minus_1.backdrop:IsShown()
        local sShown = bar1 and bar1.backdrop and bar1.backdrop:IsShown()
        if not pShown and not sShown then return end

        if not should_throttle("bar_minus_1") then
            if pShown then update_bar_minus_1() end
            if sShown then update_bar1() end
        end
    end

    local function on_spellcast(event, unit, castGUID, spellID)
        if unit ~= "player" then return end
        local isClassic = sfui.isClassic or sfui.isCamelot or
            (sfui.compat and (sfui.compat.has.camelot or sfui.compat.is_classic_era or sfui.compat.is_classic))
        if not isClassic then return end

        local resource = common.get_primary_resource()
        if resource == nil and UnitPowerType then
            resource = UnitPowerType("player")
        end
        if resource ~= 0 and resource ~= Enum.PowerType.Mana then return end

        if not spellID then
            if UnitCastingInfo then
                spellID = select(9, UnitCastingInfo("player"))
            end
            if not spellID and UnitChannelInfo then
                spellID = select(8, UnitChannelInfo("player"))
            end
        end

        if spellID and spell_costs_mana(spellID) then
            start_fsr_timer()
        end
    end

    local function on_unit_health()
        local inCombat = sfui.common.is_in_combat()
        local hasEnemyTarget = UnitCanAttack("player", "target")
        local alwaysShow = (SfuiDB and (SfuiDB.bars_oocAlways or SfuiDB.bars_alwaysShow))
        if not inCombat and not hasEnemyTarget and not alwaysShow then
            update_bar_visibility()
        end

        if not bar0 or not bar0.backdrop or not bar0.backdrop:IsShown() then return end

        if not should_throttle("bar0") then
            local max, current = UnitHealthMax("player"), UnitHealth("player")
            update_bar0(current, max)
        end
    end

    local function on_cast_or_channel(event, unit)
        if unit ~= "player" then return end
        local inCombat = sfui.common.is_in_combat()
        local hasEnemyTarget = UnitCanAttack("player", "target")
        local alwaysShow = (SfuiDB and (SfuiDB.bars_oocAlways or SfuiDB.bars_alwaysShow))
        if not inCombat and not hasEnemyTarget and not alwaysShow and (SfuiDB and SfuiDB.bars_showCasting) then
            update_bar_visibility()
        end
    end

    -- UNIT_HEALTH, UNIT_MAXHEALTH, UNIT_HEAL_PREDICTION, and UNIT_ABSORB_AMOUNT_CHANGED share the same handler.
    sfui.events.RegisterUnitEvents(
        { "UNIT_HEALTH", "UNIT_MAXHEALTH", "UNIT_HEAL_PREDICTION", "UNIT_ABSORB_AMOUNT_CHANGED" },
        "player", on_unit_health
    )
    sfui.events.RegisterUnitEvents(
        { "UNIT_HEALTH", "UNIT_MAXHEALTH" },
        "pet", function()
            local inCombat = sfui.common.is_in_combat()
            local hasEnemyTarget = UnitCanAttack("player", "target")
            local alwaysShow = (SfuiDB and (SfuiDB.bars_oocAlways or SfuiDB.bars_alwaysShow))
            if not inCombat and not hasEnemyTarget and not alwaysShow and (SfuiDB == nil or SfuiDB.bars_showHealthMissing ~= false) then
                update_bar_visibility()
            end
        end
    )
    sfui.events.RegisterUnitEvents(
        { "UNIT_POWER_UPDATE", "UNIT_POWER_FREQUENT", "UNIT_MAXPOWER", "UNIT_DISPLAYPOWER" },
        "player", on_unit_power
    )
    sfui.events.RegisterUnitEvents(
        { "UNIT_SPELLCAST_START", "UNIT_SPELLCAST_STOP", "UNIT_SPELLCAST_FAILED", "UNIT_SPELLCAST_INTERRUPTED",
            "UNIT_SPELLCAST_CHANNEL_START", "UNIT_SPELLCAST_CHANNEL_STOP" },
        "player", on_cast_or_channel
    )

    -- 5-Second Rule (MP5 Regen) events: strictly registered on Classic / Camelot only
    if sfui.isClassic then
        sfui.events.RegisterUnitEvents(
            { "UNIT_SPELLCAST_SUCCEEDED", "UNIT_SPELLCAST_CHANNEL_START" },
            "player", on_spellcast
        )
        sfui.events.RegisterEvent("PLAYER_DEAD", function() stop_fsr_timer() end)
    end

    sfui.events.RegisterEvent("PLAYER_SPECIALIZATION_CHANGED", on_event)
    sfui.events.RegisterEvent("PLAYER_TALENT_UPDATE", on_event)
    if sfui.isClassic then
        sfui.events.RegisterEvent("CHARACTER_POINTS_CHANGED", on_event)
    end
    sfui.events.RegisterEvent("TRAIT_CONFIG_UPDATED", on_event)
    sfui.events.RegisterEvent("ACTIVE_TALENT_GROUP_CHANGED", on_event)
    sfui.events.RegisterEvent("UPDATE_SHAPESHIFT_FORM", on_event)
    sfui.events.RegisterEvent("UPDATE_SHAPESHIFT_FORMS", on_event)

    local isClassicOrCamelot = sfui.isClassic or sfui.isCamelot or
        (sfui.compat and (sfui.compat.is_camelot or sfui.compat.is_classic or sfui.compat.is_classic_era))
    local pClassBars = (common.get_player_class and common.get_player_class()) or
        (UnitClass and select(2, UnitClass("player")))
    if isClassicOrCamelot and pClassBars == "HUNTER" then
        local function on_hunter_bags()
            update_hunter_ammo_text()
        end
        if sfui.events.RegisterMessage then
            sfui.events.RegisterMessage("SFUI_INVENTORY_DELTA", on_hunter_bags)
        else
            sfui.events.RegisterEvent("BAG_UPDATE_DELAYED", on_hunter_bags)
        end
        sfui.events.RegisterUnitEvent("UNIT_INVENTORY_CHANGED", "player", on_hunter_bags)
    end
    sfui.events.RegisterEvent("PLAYER_CAN_GLIDE_CHANGED", on_event)
    sfui.events.RegisterEvent("PLAYER_IS_GLIDING_CHANGED", on_event)
    sfui.events.RegisterEvent("SPELL_UPDATE_CHARGES", on_event)
    sfui.events.RegisterEvent("PLAYER_REGEN_DISABLED", on_event)
    sfui.events.RegisterEvent("PLAYER_REGEN_ENABLED", on_event)
    sfui.events.RegisterEvent("PLAYER_TARGET_CHANGED", on_event)
    sfui.events.RegisterEvent("RUNE_POWER_UPDATE", on_event)
    sfui.events.RegisterEvent("PLAYER_MOUNT_DISPLAY_CHANGED", on_event)
    sfui.events.RegisterEvent("PLAYER_ENTERING_WORLD", on_event)
    sfui.events.RegisterUnitEvents({ "UNIT_ENTERED_VEHICLE", "UNIT_EXITED_VEHICLE" }, "player", on_event)
    sfui.events.RegisterEvent("VEHICLE_UPDATE", on_event)
    sfui.events.RegisterEvent("UPDATE_VEHICLE_ACTIONBAR", on_event)
    sfui.events.RegisterEvent("UPDATE_OVERRIDE_ACTIONBAR", on_event)
    sfui.events.RegisterEvent("UPDATE_POSSESS_BAR", on_event)
    sfui.events.RegisterEvent("UPDATE_BONUS_ACTIONBAR", on_event)

    local _barsDebug = {}
    function sfui.bars_debug_info()
        _barsDebug.bar0Created      = bar0 ~= nil
        _barsDebug.bar0Shown        = bar0 and bar0:IsShown() or false
        _barsDebug.bar1Created      = bar1 ~= nil
        _barsDebug.bar1Shown        = bar1 and bar1:IsShown() or false
        _barsDebug.barMinus1Created = bar_minus_1 ~= nil
        _barsDebug.barMinus1Shown   = bar_minus_1 and bar_minus_1:IsShown() or false
        _barsDebug.vigorCreated     = vigor_bar ~= nil
        _barsDebug.mountSpeedActive = mount_speed_bar and mount_speed_bar:GetScript("OnUpdate") ~= nil or false
        _barsDebug.runeBarCreated   = rune_bar ~= nil
        return _barsDebug
    end

    sfui.bars.OnEnable = function(self) self:on_state_changed() end
    sfui.bars.OnSettingsChanged = function(self, k, v) self:on_state_changed() end
    sfui.bars.OnSpecChanged = function(self, specID) self:on_state_changed() end
    sfui.bars.GetDebugInfo = sfui.bars_debug_info
    sfui.RegisterModule("bars", sfui.bars)
end
