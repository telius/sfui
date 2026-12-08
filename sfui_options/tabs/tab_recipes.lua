local addonName, addon       = ...
---@diagnostic disable: undefined-global, undefined-field
sfui                         = sfui or {}
sfui.options                 = sfui.options or {}

local g                      = sfui.config
local common                 = sfui.common

-- ══════════════════════════════════════════════════════════════════════════════
--  sfui/frames/options/tabs/tab_recipes.lua
--  Recipes, Professions & Reagent Tooltip Options Panel
-- ══════════════════════════════════════════════════════════════════════════════

local CreateFrame            = _G.CreateFrame
local pairs                  = _G.pairs
local ipairs                 = _G.ipairs
local type                   = _G.type
local tonumber               = _G.tonumber
local table_insert           = table.insert
local table_concat           = table.concat
local string_format          = string.format

local create_section_divider = sfui.widgets.create_section_divider

local function invalidate_all_recipe_caches()
    if sfui.recipes then
        if sfui.recipes.InvalidateCache then
            sfui.recipes.InvalidateCache()
        end
        if sfui.recipes.InvalidateReagentCache then
            sfui.recipes.InvalidateReagentCache()
        end
        if sfui.recipes.RequestUpdateAllItems then
            sfui.recipes.RequestUpdateAllItems()
        end
    end
end

local function count_table_keys(tbl)
    if type(tbl) ~= "table" then return 0 end
    local n = 0
    for _ in pairs(tbl) do n = n + 1 end
    return n
end

local function count_pinned_recipes()
    local count = 0
    if SfuiDB and type(SfuiDB.pinned_recipes) == "table" then
        for _, v in pairs(SfuiDB.pinned_recipes) do
            if v then count = count + 1 end
        end
    end
    return count
end

sfui.options.RegisterTab({
    id            = "recipes",
    name          = "recipes",
    icon          = "Interface\\Icons\\INV_Scroll_03",
    build         = function(panel)
        SfuiDB                    = SfuiDB or {}
        local create_checkbox     = common.create_checkbox
        local create_slider_input = common.create_slider_input
        local create_flat_button  = common.create_flat_button
        local white               = g.colors.white
        local accent              = g.appearance.highlightColor
        local isRetail            = sfui.isRetail

        local COL_OFFSET_X        = 265

        -- ── 1. Header & Quick Actions ─────────────────────────────────────────
        local header              = panel:CreateFontString(nil, "OVERLAY", g.font_large or g.font)
        header:SetPoint("TOPLEFT", 15, -14)
        header:SetTextColor(white[1], white[2], white[3])
        header:SetText("recipes & professions")

        local subtext = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        subtext:SetPoint("TOPLEFT", header, "BOTTOMLEFT", 0, -4)
        subtext:SetTextColor(0.65, 0.65, 0.72)
        subtext:SetText(
        "controls cross-alt recipe knowledge, reagent usage tooltips, acquisition sources & world map pins.")

        local first_btn = nil
        local prev_btn  = nil

        if not isRetail then
            local open_browser_btn = create_flat_button(panel, "recipe browser", 112, 20, function()
                if sfui.recipes and sfui.recipes.ToggleBrowser then
                    sfui.recipes.ToggleBrowser()
                end
            end)
            open_browser_btn:SetPoint("TOPLEFT", subtext, "BOTTOMLEFT", 0, -10)
            open_browser_btn.tooltip =
            "opens the searchable recipe catalogue with trainer, vendor, quest, and drop locations (/recipes)."
            first_btn                = open_browser_btn
            prev_btn                 = open_browser_btn

            local open_radar_btn     = create_flat_button(panel, "open craft radar", 112, 20, function()
                if sfui.crafting and sfui.crafting.ToggleRadar then
                    sfui.crafting.ToggleRadar()
                end
            end)
            open_radar_btn:SetPoint("LEFT", prev_btn, "RIGHT", 6, 0)
            open_radar_btn.tooltip = "opens the cross-alt craft profit radar powered by tsm & auctionator (/sf craft)."
            prev_btn = open_radar_btn
        end

        local rescan_btn = create_flat_button(panel, "rescan profs", 98, 20, function()
            if sfui.recipes then
                if sfui.recipes.PruneOrphanCrafts then
                    sfui.recipes.PruneOrphanCrafts()
                end
                if sfui.recipes.ScanKnownRecipesFromCatalog then
                    sfui.recipes.ScanKnownRecipesFromCatalog()
                end
                if sfui.recipes.ScanCurrentTradeSkills then
                    sfui.recipes.ScanCurrentTradeSkills(true)
                end
            end
            invalidate_all_recipe_caches()
            if sfui.crafting and sfui.crafting.prices and sfui.crafting.prices.InvalidateCache then
                sfui.crafting.prices.InvalidateCache()
            end
            if panel.RefreshRecipesUI then panel.RefreshRecipesUI() end
            if common and common.print then
                common.print("professions & recipe caches rescanned.")
            end
        end)
        if prev_btn then
            rescan_btn:SetPoint("LEFT", prev_btn, "RIGHT", 6, 0)
        else
            rescan_btn:SetPoint("TOPLEFT", subtext, "BOTTOMLEFT", 0, -10)
            first_btn = rescan_btn
        end
        rescan_btn.tooltip =
        "rescans learned professions and recipes on the active character and clears cached tooltip lines."
        prev_btn = rescan_btn

        if not isRetail then
            local clear_pins_btn = create_flat_button(panel, "clear pins", 86, 20, function()
                local cleared = 0
                if sfui.recipes and sfui.recipes.ClearPinnedRecipes then
                    cleared = sfui.recipes.ClearPinnedRecipes() or 0
                elseif SfuiDB and type(SfuiDB.pinned_recipes) == "table" then
                    for k in pairs(SfuiDB.pinned_recipes) do
                        SfuiDB.pinned_recipes[k] = nil
                        cleared = cleared + 1
                    end
                end
                if panel.RefreshRecipesUI then panel.RefreshRecipesUI() end
                if common and common.print then
                    common.print(string_format("cleared %d pinned recipe(s).", cleared))
                end
            end)
            clear_pins_btn:SetPoint("LEFT", prev_btn, "RIGHT", 6, 0)
            clear_pins_btn.tooltip = "unpins all locally tracked recipes from the objective tracker shopping list."
            prev_btn = clear_pins_btn
        end

        local reset_btn = create_flat_button(panel, "reset defaults", 98, 20, function()
            if panel.ResetRecipeDefaults then
                panel.ResetRecipeDefaults()
            end
        end)
        reset_btn:SetPoint("LEFT", prev_btn, "RIGHT", 6, 0)
        reset_btn.tooltip = "restores all recipe, reagent tooltip, and world map pin settings to their defaults."

        -- Live Status Summary Card
        local status_box = CreateFrame("Frame", nil, panel, "BackdropTemplate")
        status_box:SetPoint("TOPLEFT", first_btn, "BOTTOMLEFT", 0, -8)
        status_box:SetPoint("RIGHT", panel, "RIGHT", -15, 0)
        status_box:SetHeight(42)
        common.apply_flat_backdrop(status_box, { 0.05, 0.05, 0.08, 0.85 }, { 0.2, 0.2, 0.28, 1 })

        local status_line1 = status_box:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        status_line1:SetPoint("TOPLEFT", status_box, "TOPLEFT", 10, -7)
        status_line1:SetPoint("RIGHT", status_box, "RIGHT", -10, 0)
        status_line1:SetJustifyH("LEFT")

        local status_line2 = status_box:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        status_line2:SetPoint("TOPLEFT", status_line1, "BOTTOMLEFT", 0, -5)
        status_line2:SetPoint("RIGHT", status_box, "RIGHT", -10, 0)
        status_line2:SetJustifyH("LEFT")

        local anchor_after_status = status_box

        -- ── 2. Reagent Usage Tooltips (Camelot / Classic) ─────────────────────
        local cb_reagent_uses, cb_reagent_alts, cb_reagent_learn, sl_reagent_max
        if not isRetail then
            local sep_reag = create_section_divider(panel, anchor_after_status, -10)

            local reag_header = panel:CreateFontString(nil, "OVERLAY", g.font)
            reag_header:SetPoint("TOPLEFT", sep_reag, "BOTTOMLEFT", 0, -10)
            reag_header:SetTextColor(accent[1], accent[2], accent[3])
            reag_header:SetText("reagent usage tooltips ('used in')")

            cb_reagent_uses = create_checkbox(panel, "show reagent usage in tooltips",
                function() return SfuiDB.recipesShowReagentUses ~= false end,
                function(v)
                    SfuiDB.recipesShowReagentUses = v
                    invalidate_all_recipe_caches()
                end,
                "shows which recipes consume a reagent item on item tooltips, grouped by profession with difficulty colors and stack counts.")
            cb_reagent_uses:SetPoint("TOPLEFT", reag_header, "BOTTOMLEFT", 0, -8)

            cb_reagent_alts = create_checkbox(panel, "include synced alts' professions",
                function() return SfuiDB.recipesReagentShowAlts ~= false end,
                function(v)
                    SfuiDB.recipesReagentShowAlts = v
                    invalidate_all_recipe_caches()
                end,
                "includes professions and recipe knowledge from all characters in your alt roster (local and synced accounts) on reagent tooltips.")
            cb_reagent_alts:SetPoint("LEFT", cb_reagent_uses, "LEFT", COL_OFFSET_X, 0)

            cb_reagent_learn = create_checkbox(panel, "show 'can learn' without holding shift",
                function() return SfuiDB.recipesReagentShowCanLearn ~= false end,
                function(v)
                    SfuiDB.recipesReagentShowCanLearn = v
                    invalidate_all_recipe_caches()
                end,
                "shows unlearned recipes that your characters already have the skill rank to learn in the default collapsed view. holding shift always expands all recipes.")
            cb_reagent_learn:SetPoint("TOPLEFT", cb_reagent_uses, "BOTTOMLEFT", 0, -6)

            sl_reagent_max = create_slider_input(panel, "max recipes per profession:",
                function() return tonumber(SfuiDB.recipesReagentMaxLines) or 4 end,
                1, 15, 1,
                function(v)
                    SfuiDB.recipesReagentMaxLines = v
                    invalidate_all_recipe_caches()
                end,
                "maximum number of recipes shown per profession on a reagent tooltip before holding shift to expand.",
                230)
            sl_reagent_max:SetPoint("TOPLEFT", cb_reagent_learn, "BOTTOMLEFT", 0, -8)

            anchor_after_status = sl_reagent_max
        end

        -- ── 3. Recipe Scrolls, Crafted Items & Bag Icons ──────────────────────
        local sep_rec = create_section_divider(panel, anchor_after_status, -10)

        local rec_header = panel:CreateFontString(nil, "OVERLAY", g.font)
        rec_header:SetPoint("TOPLEFT", sep_rec, "BOTTOMLEFT", 0, -10)
        rec_header:SetTextColor(accent[1], accent[2], accent[3])
        rec_header:SetText("recipe scrolls, crafted items & bag icons")

        local cb_known = create_checkbox(panel, "show 'known by' on recipes",
            function() return SfuiDB.recipesShowKnown ~= false end,
            function(v) SfuiDB.recipesShowKnown = v end,
            "shows which characters already know a recipe when hovering recipe scrolls.")
        cb_known:SetPoint("TOPLEFT", rec_header, "BOTTOMLEFT", 0, -8)

        local cb_can_learn = create_checkbox(panel, "show 'can learn' on recipes",
            function() return SfuiDB.recipesShowCanLearn ~= false end,
            function(v) SfuiDB.recipesShowCanLearn = v end,
            "shows which characters have the profession and required skill rank to learn a recipe immediately.")
        cb_can_learn:SetPoint("LEFT", cb_known, "LEFT", COL_OFFSET_X, 0)

        local cb_needs_skill = create_checkbox(panel, "show 'needs skill' on recipes",
            function() return SfuiDB.recipesShowNeedsSkill ~= false end,
            function(v) SfuiDB.recipesShowNeedsSkill = v end,
            "shows which characters have the matching profession for a recipe but need a higher skill rank.")
        cb_needs_skill:SetPoint("TOPLEFT", cb_known, "BOTTOMLEFT", 0, -6)

        local cb_craftable = create_checkbox(panel, "show 'craftable by' on crafted items",
            function() return SfuiDB.recipesShowCraftable ~= false end,
            function(v) SfuiDB.recipesShowCraftable = v end,
            "shows which of your characters can craft an item when hovering the finished item.")
        cb_craftable:SetPoint("LEFT", cb_needs_skill, "LEFT", COL_OFFSET_X, 0)

        local cb_tint = create_checkbox(panel, "tint recipe icons in bags & merchants",
            function() return SfuiDB.recipesTintIcons ~= false end,
            function(v)
                SfuiDB.recipesTintIcons = v
                invalidate_all_recipe_caches()
            end,
            "tints recipe scroll icons in bags and merchant frames by learnability (green = learnable now, cyan = alt can learn, orange = needs skill, grey = already known).")
        cb_tint:SetPoint("TOPLEFT", cb_needs_skill, "BOTTOMLEFT", 0, -6)

        local sl_max_alts = create_slider_input(panel, "max characters per tooltip line:",
            function() return tonumber(SfuiDB.recipesMaxAlts) or 4 end,
            1, 10, 1,
            function(v) SfuiDB.recipesMaxAlts = v end,
            "maximum character names shown on 'known by', 'can learn', 'needs skill', and 'craftable by' lines before '+n more'.",
            230)
        sl_max_alts:SetPoint("TOPLEFT", cb_tint, "BOTTOMLEFT", 0, -8)

        -- ── 4. Sources, World Map & Objective Tracker (Camelot / Classic) ─────
        local cb_sources, cb_map_pins, cb_track_pinned, cb_sync_recipes, btn_restore_hidden
        if not isRetail then
            local sep_map = create_section_divider(panel, sl_max_alts, -10)

            local map_header = panel:CreateFontString(nil, "OVERLAY", g.font)
            map_header:SetPoint("TOPLEFT", sep_map, "BOTTOMLEFT", 0, -10)
            map_header:SetTextColor(accent[1], accent[2], accent[3])
            map_header:SetText("acquisition sources, world map & objective tracker")

            cb_sources = create_checkbox(panel, "show 'where to get it' on tooltips",
                function() return SfuiDB.recipesShowSources ~= false end,
                function(v) SfuiDB.recipesShowSources = v end,
                "shows vendor, trainer, quest, and drop locations on unlearned recipe tooltips and inside the profession window (ctrl-click to open in recipe browser).")
            cb_sources:SetPoint("TOPLEFT", map_header, "BOTTOMLEFT", 0, -8)

            cb_map_pins = create_checkbox(panel, "show unlearned recipe pins on world map",
                function()
                    if sfui.recipes and sfui.recipes.pins and sfui.recipes.pins.GetOption then
                        return sfui.recipes.pins.GetOption("showMapPins")
                    end
                    return SfuiDB.recipesShowMapPins ~= false
                end,
                function(v)
                    SfuiDB.recipesShowMapPins = v
                    if sfui.recipes and sfui.recipes.pins and sfui.recipes.pins.SetOption then
                        sfui.recipes.pins.SetOption("showMapPins", v)
                    end
                end,
                "displays icons on the world map for trainers, vendors, quests, and drops offering unlearned recipes your character can currently learn.")
            cb_map_pins:SetPoint("LEFT", cb_sources, "LEFT", COL_OFFSET_X, 0)

            cb_track_pinned = create_checkbox(panel, "track pinned recipes in objective tracker",
                function() return SfuiDB.recipesTrackPinned ~= false end,
                function(v)
                    SfuiDB.recipesTrackPinned = v
                    if sfui.tracker and sfui.tracker.RequestRefresh then
                        sfui.tracker.RequestRefresh(0)
                    end
                end,
                "displays pinned recipes and live reagent shopping lists in the sfui objective tracker.")
            cb_track_pinned:SetPoint("TOPLEFT", cb_sources, "BOTTOMLEFT", 0, -6)

            cb_sync_recipes = create_checkbox(panel, "sync recipes & shopping list with peers",
                function()
                    if sfui.sync and sfui.sync.GetSettings then
                        return sfui.sync.GetSettings().syncRecipes ~= false
                    end
                    return true
                end,
                function(v)
                    if sfui.db and sfui.db.Set then
                        sfui.db.Set("sync", "syncRecipes", v)
                    elseif sfui.sync and sfui.sync.GetSettings then
                        sfui.sync.GetSettings().syncRecipes = v
                    end
                    if sfui.tracker and sfui.tracker.RequestRefresh then
                        sfui.tracker.RequestRefresh(0.02)
                    end
                end,
                "synchronizes known recipes and pinned recipe reagent shopping lists across linked accounts.")
            cb_sync_recipes:SetPoint("LEFT", cb_track_pinned, "LEFT", COL_OFFSET_X, 0)

            btn_restore_hidden = create_flat_button(panel, "restore hidden pins", 170, 22, function()
                local n = (sfui.recipes and sfui.recipes.pins and sfui.recipes.pins.RestoreHiddenPins and sfui.recipes.pins.RestoreHiddenPins()) or 0
                if panel.RefreshRecipesUI then panel.RefreshRecipesUI() end
                if common and common.print then
                    if n > 0 then
                        common.print(string_format("restored %d hidden recipe pin(s).", n))
                    else
                        common.print("no hidden recipe pins to restore.")
                    end
                end
            end)
            btn_restore_hidden:SetPoint("TOPLEFT", cb_track_pinned, "BOTTOMLEFT", 0, -10)
            btn_restore_hidden.tooltip = "restores all recipe world map pins hidden via ctrl-click."
        end

        -- ── 5. Craft Profit (TSM / Auctionator) ───────────────────────────────
        local craft_price_status, cb_craft_enabled, cb_craft_rows, cb_craft_slots, cb_craft_trainer,
        cb_craft_browser, cb_craft_reagent_rank, cb_craft_inter, cb_craft_cross_alt,
        cb_craft_vendor, cb_craft_tooltip, sl_ah_cut

        if not isRetail then
            local craft = sfui.crafting
            local function GetCSetting(k, fallback)
                if craft and craft.GetSetting then
                    local v = craft.GetSetting(k)
                    if v ~= nil then return v end
                end
                return fallback
            end
            local function SetCSetting(k, v)
                if craft and craft.SetSetting then
                    craft.SetSetting(k, v)
                end
            end

            local sep_craft = create_section_divider(panel, btn_restore_hidden or cb_track_pinned, -10)

            local craft_header = panel:CreateFontString(nil, "OVERLAY", g.font)
            craft_header:SetPoint("TOPLEFT", sep_craft, "BOTTOMLEFT", 0, -10)
            craft_header:SetTextColor(accent[1], accent[2], accent[3])
            craft_header:SetText("craft profit (tsm / auctionator)")

            craft_price_status = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            craft_price_status:SetPoint("LEFT", craft_header, "RIGHT", 12, 0)
            craft_price_status:SetTextColor(0.60, 0.80, 1.0)

            cb_craft_enabled = create_checkbox(panel, "enable craft profit",
                function() return GetCSetting("enabled", true) ~= false end,
                function(v) SetCSetting("enabled", v) end,
                "enables profit calculations using tsm dbminbuyout (or newer auctionator scans).")
            cb_craft_enabled:SetPoint("TOPLEFT", craft_header, "BOTTOMLEFT", 0, -8)

            cb_craft_rows = create_checkbox(panel, "profession row tags & panel",
                function() return GetCSetting("showRowTags", true) ~= false and GetCSetting("showPanel", true) ~= false end,
                function(v)
                    SetCSetting("showRowTags", v)
                    SetCSetting("showPanel", v)
                end,
                "shows profit tags on profession recipe rows and the summary breakdown strip.")
            cb_craft_rows:SetPoint("LEFT", cb_craft_enabled, "LEFT", COL_OFFSET_X, 0)

            cb_craft_slots = create_checkbox(panel, "reagent slot costs",
                function() return GetCSetting("showReagentCosts", true) ~= false end,
                function(v) SetCSetting("showReagentCosts", v) end,
                "shows unit and stack costs under each reagent inside the profession window.")
            cb_craft_slots:SetPoint("TOPLEFT", cb_craft_enabled, "BOTTOMLEFT", 0, -6)

            cb_craft_trainer = create_checkbox(panel, "trainer roi tags",
                function() return GetCSetting("showTrainer", true) ~= false end,
                function(v) SetCSetting("showTrainer", v) end,
                "shows craft profit and training payback counts at profession trainers.")
            cb_craft_trainer:SetPoint("LEFT", cb_craft_slots, "LEFT", COL_OFFSET_X, 0)

            cb_craft_browser = create_checkbox(panel, "recipe browser profit column",
                function() return GetCSetting("showBrowserProfit", true) ~= false end,
                function(v) SetCSetting("showBrowserProfit", v) end,
                "displays a profit column and profit sort/filter controls in the sfui recipe browser.")
            cb_craft_browser:SetPoint("TOPLEFT", cb_craft_slots, "BOTTOMLEFT", 0, -6)

            cb_craft_reagent_rank = create_checkbox(panel, "reagent tooltip profit ranking",
                function() return GetCSetting("showReagentTooltipProfit", true) ~= false end,
                function(v) SetCSetting("showReagentTooltipProfit", v) end,
                "ranks 'used in' reagent tooltips by net profit and flags when raw ah resale beats crafting.")
            cb_craft_reagent_rank:SetPoint("LEFT", cb_craft_browser, "LEFT", COL_OFFSET_X, 0)

            cb_craft_inter = create_checkbox(panel, "craft intermediates when cheaper",
                function() return GetCSetting("craftIntermediates", true) ~= false end,
                function(v) SetCSetting("craftIntermediates", v) end,
                "prices craftable intermediate reagents (bolts, bars, vials) at their craft cost when cheaper than buying.")
            cb_craft_inter:SetPoint("TOPLEFT", cb_craft_browser, "BOTTOMLEFT", 0, -6)

            cb_craft_cross_alt = create_checkbox(panel, "use synced alts for intermediates",
                function() return GetCSetting("crossAltCraft", true) ~= false end,
                function(v) SetCSetting("crossAltCraft", v) end,
                "allows intermediate sub-crafts learned on your other characters to reduce reagent cost.")
            cb_craft_cross_alt:SetPoint("LEFT", cb_craft_inter, "LEFT", COL_OFFSET_X, 0)

            cb_craft_vendor = create_checkbox(panel, "prefer vendor price when cheaper",
                function() return GetCSetting("useVendorWhenCheaper", true) ~= false end,
                function(v) SetCSetting("useVendorWhenCheaper", v) end,
                "uses merchant prices for threads, vials, fluxes, and dyes whenever cheaper than the ah.")
            cb_craft_vendor:SetPoint("TOPLEFT", cb_craft_inter, "BOTTOMLEFT", 0, -6)

            cb_craft_tooltip = create_checkbox(panel, "show item tooltip profit",
                function() return GetCSetting("showTooltip", true) ~= false end,
                function(v) SetCSetting("showTooltip", v) end,
                "appends craft cost and net profit lines to tooltips on recipe scrolls and crafted items.")
            cb_craft_tooltip:SetPoint("LEFT", cb_craft_vendor, "LEFT", COL_OFFSET_X, 0)

            sl_ah_cut = create_slider_input(panel, "auction house cut %:",
                function() return math.floor((tonumber(GetCSetting("ahCut", 0.05)) or 0.05) * 100 + 0.5) end,
                0, 15, 1,
                function(v) SetCSetting("ahCut", (tonumber(v) or 5) / 100) end,
                "percentage deducted from auction house sale prices when calculating net profit (5% standard, 15% neutral ah).",
                230)
            sl_ah_cut:SetPoint("TOPLEFT", cb_craft_vendor, "BOTTOMLEFT", 0, -8)
        end

        -- ── 6. Refresh & Reset Handlers ───────────────────────────────────────
        function panel.RefreshRecipesUI()
            -- Line 1: Active character professions + pinned recipe count
            local profParts = {}
            local B = sfui.recipes and sfui.recipes.browser
            local profs = (B and B.GetPlayerProfessionsList and B.GetPlayerProfessionsList()) or nil
            if profs and #profs > 0 then
                for _, p in ipairs(profs) do
                    local pName = (p.name or "profession"):lower()
                    if (p.maxRank or 0) > 0 then
                        table_insert(profParts,
                            string_format("|cff00e5ff%s|r (%d/%d)", pName, p.rank or 0, p.maxRank or 0))
                    else
                        table_insert(profParts, string_format("|cff00e5ff%s|r", pName))
                    end
                end
            else
                local myGUID = _G.UnitGUID and _G.UnitGUID("player")
                local myAlt = myGUID and SfuiDB.alts and SfuiDB.alts[myGUID]
                if myAlt and type(myAlt.professions) == "table" then
                    for _, prof in pairs(myAlt.professions) do
                        if type(prof) == "table" and prof.name then
                            table_insert(profParts,
                                string_format("|cff00e5ff%s|r (%d/%d)", prof.name:lower(), prof.rank or 0,
                                    prof.maxRank or 0))
                        end
                    end
                end
            end

            local profSummary = (#profParts > 0) and table_concat(profParts, ", ") or "|cff888888none learned|r"
            local pinnedCount = count_pinned_recipes()
            status_line1:SetText(string_format("active professions: %s   |cff555566·|r   pinned recipes: |cffffd100%d|r",
                profSummary, pinnedCount))

            -- Line 2: Alt roster, reagent index & discovered contacts
            local altCount = count_table_keys(SfuiDB.alts)
            local knownRecs = count_table_keys(SfuiDB.recipes)
            local dbg = sfui.recipes and sfui.recipes.reagents and sfui.recipes.reagents.GetDebugInfo and
            sfui.recipes.reagents.GetDebugInfo()
            local reagText = (dbg and dbg.indexBuilt) and string_format("%d items", dbg.reagents or 0) or
            "lazy (on hover)"
            local vendors = SfuiDB.contacts and count_table_keys(SfuiDB.contacts.vendors) or 0
            local trainers = SfuiDB.contacts and count_table_keys(SfuiDB.contacts.trainers) or 0

            status_line2:SetText(string_format(
                "tracked characters: |cff00ff88%d|r   |cff555566·|r   known recipe ids: |cff00ff88%d|r   |cff555566·|r   reagent index: |cff80c0ff%s|r   |cff555566·|r   contacts: |cffcccccc%dv / %dt|r",
                altCount, knownRecs, reagText, vendors, trainers
            ))

            -- Sync widget states
            if cb_reagent_uses then cb_reagent_uses:SetChecked(SfuiDB.recipesShowReagentUses ~= false) end
            if cb_reagent_alts then cb_reagent_alts:SetChecked(SfuiDB.recipesReagentShowAlts ~= false) end
            if cb_reagent_learn then cb_reagent_learn:SetChecked(SfuiDB.recipesReagentShowCanLearn ~= false) end
            if sl_reagent_max and sl_reagent_max.SetSliderValue then
                sl_reagent_max:SetSliderValue(tonumber(SfuiDB.recipesReagentMaxLines) or 4)
            end

            cb_known:SetChecked(SfuiDB.recipesShowKnown ~= false)
            cb_can_learn:SetChecked(SfuiDB.recipesShowCanLearn ~= false)
            cb_needs_skill:SetChecked(SfuiDB.recipesShowNeedsSkill ~= false)
            cb_craftable:SetChecked(SfuiDB.recipesShowCraftable ~= false)
            cb_tint:SetChecked(SfuiDB.recipesTintIcons ~= false)
            if sl_max_alts and sl_max_alts.SetSliderValue then
                sl_max_alts:SetSliderValue(tonumber(SfuiDB.recipesMaxAlts) or 4)
            end

            if cb_sources then cb_sources:SetChecked(SfuiDB.recipesShowSources ~= false) end
            if cb_map_pins then
                local mapOn = (sfui.recipes and sfui.recipes.pins and sfui.recipes.pins.GetOption and sfui.recipes.pins.GetOption("showMapPins"))
                if mapOn == nil then mapOn = (SfuiDB.recipesShowMapPins ~= false) end
                cb_map_pins:SetChecked(mapOn)
            end
            if cb_track_pinned then cb_track_pinned:SetChecked(SfuiDB.recipesTrackPinned ~= false) end
            if cb_sync_recipes and sfui.sync and sfui.sync.GetSettings then
                cb_sync_recipes:SetChecked(sfui.sync.GetSettings().syncRecipes ~= false)
            end
            if btn_restore_hidden then
                local hiddenCount = (sfui.recipes and sfui.recipes.pins and sfui.recipes.pins.GetHiddenCount and sfui.recipes.pins.GetHiddenCount()) or 0
                btn_restore_hidden:SetText(hiddenCount > 0 and ("restore hidden pins (" .. hiddenCount .. ")") or "restore hidden pins")
            end

            if not isRetail and sfui.crafting and sfui.crafting.GetSetting then
                local c = sfui.crafting
                if craft_price_status and c.prices and c.prices.GetSourceSummary then
                    craft_price_status:SetText("prices: " .. c.prices.GetSourceSummary())
                end
                if cb_craft_enabled then cb_craft_enabled:SetChecked(c.GetSetting("enabled") ~= false) end
                if cb_craft_rows then cb_craft_rows:SetChecked(c.GetSetting("showRowTags") ~= false and
                    c.GetSetting("showPanel") ~= false) end
                if cb_craft_slots then cb_craft_slots:SetChecked(c.GetSetting("showReagentCosts") ~= false) end
                if cb_craft_trainer then cb_craft_trainer:SetChecked(c.GetSetting("showTrainer") ~= false) end
                if cb_craft_browser then cb_craft_browser:SetChecked(c.GetSetting("showBrowserProfit") ~= false) end
                if cb_craft_reagent_rank then cb_craft_reagent_rank:SetChecked(c.GetSetting("showReagentTooltipProfit") ~=
                    false) end
                if cb_craft_inter then cb_craft_inter:SetChecked(c.GetSetting("craftIntermediates") ~= false) end
                if cb_craft_cross_alt then cb_craft_cross_alt:SetChecked(c.GetSetting("crossAltCraft") ~= false) end
                if cb_craft_vendor then cb_craft_vendor:SetChecked(c.GetSetting("useVendorWhenCheaper") ~= false) end
                if cb_craft_tooltip then cb_craft_tooltip:SetChecked(c.GetSetting("showTooltip") ~= false) end
                if sl_ah_cut and sl_ah_cut.SetSliderValue then
                    sl_ah_cut:SetSliderValue(math.floor((tonumber(c.GetSetting("ahCut")) or 0.05) * 100 + 0.5))
                end
            end
        end

        function panel.ResetRecipeDefaults()
            SfuiDB.recipesShowReagentUses     = true
            SfuiDB.recipesReagentShowAlts     = true
            SfuiDB.recipesReagentShowCanLearn = true
            SfuiDB.recipesReagentMaxLines     = 4
            SfuiDB.recipesShowKnown           = true
            SfuiDB.recipesShowCanLearn        = true
            SfuiDB.recipesShowNeedsSkill      = true
            SfuiDB.recipesShowCraftable       = true
            SfuiDB.recipesTintIcons           = true
            SfuiDB.recipesMaxAlts             = 4
            SfuiDB.recipesShowSources         = true
            SfuiDB.recipesShowMapPins         = true
            SfuiDB.recipesTrackPinned         = true
            if sfui.crafting and sfui.crafting.ResetDefaults then
                sfui.crafting.ResetDefaults()
            end
            if sfui.recipes and sfui.recipes.pins and sfui.recipes.pins.SetOption then
                sfui.recipes.pins.SetOption("showMapPins", true)
            end
            invalidate_all_recipe_caches()
            if sfui.tracker and sfui.tracker.RequestRefresh then
                sfui.tracker.RequestRefresh(0)
            end
            panel.RefreshRecipesUI()
            if common and common.print then
                common.print("recipe & profession options reset to defaults.")
            end
        end

        panel.RefreshRecipesUI()
    end,
    onShow        = function(panel)
        if panel and panel.RefreshRecipesUI then
            panel.RefreshRecipesUI()
        end
    end,
    resetDefaults = function(panel)
        if panel and panel.ResetRecipeDefaults then
            panel.ResetRecipeDefaults()
        end
    end,
})
