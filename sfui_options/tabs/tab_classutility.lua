local addonName, addon = ...
sfui = sfui or {}
sfui.options = sfui.options or {}

local common = sfui.common

local _G = _G
local UnitClass = _G.UnitClass
local tonumber = _G.tonumber

sfui.options.RegisterTab({
    id = "classutility",
    name = "class utility",
    icon = "Interface\\Icons\\Spell_Shadow_GhostKey",
    build = function(p)
        local ui = sfui.options.ui
        local COL2_X = ui.COL2_X
        local _, playerClass = UnitClass("player")

        -- ── Camelot / Classic Era: Class Utility ──────────────────────────────
        local main_header = ui.title(p, "class utility")
        local main_desc = ui.desc(p, "class-specific tools, automation, and shared keybinds.", main_header)

        -- ── Section 1: Singular Shared Keybind ───────────────────────────────
        local keybind_header = ui.section(p, "class utility keybind", main_desc, -14)

        local role_str = (playerClass == "SHAMAN" and "|cff00fffftotem call / sequence|r (casts active call or totem sequence)")
            or (playerClass == "WARLOCK" and "|cff00ffffsoul shard purge|r (prunes excess shards)")
            or "|cffaaaaaaclass utility (dormant on this class)|r"

        local role_label = ui.label(p, "active function: " .. role_str, keybind_header, ui.GAP_TITLE_DESC)
        local keybind_desc = ui.desc(p, "shared keybind that adapts to your character (shaman: active totem call / sequence, warlock: shard purge).", role_label)

        local keybind_widget = common.create_keybind_input(
            p,
            "utility keybind:",
            function() return sfui.keybinds.GetClassUtilityKey() end,
            function(key) return sfui.keybinds.SetClassUtilityKey(key) end,
            function() return sfui.keybinds.UnbindClassUtilityKey() end,
            "class utility keybind",
            "casts totem sequence (shaman) or purges shards (warlock)."
        )
        keybind_widget:SetPoint("TOPLEFT", keybind_desc, "BOTTOMLEFT", 0, -10)

        local macro_hint = ui.hint(p, "macro: /click SfuiClassUtilityBtn", keybind_widget, -6)

        -- ── Section 2: Shaman Totem Bar & Cast Sequencer ─────────────────────
        local shaman_tag = (playerClass == "SHAMAN" and " |cff00ff00(your class)|r" or "")
        local shaman_header = ui.section(p, "shaman: totem bar" .. shaman_tag, macro_hint, -20)
        local shaman_guide = ui.desc(p, "scroll icons to pick call/totem • left-click to cast • right-click to destroy/cycle.", shaman_header)

        local function make_totem_cb(label, key, defaultVal, tip)
            return ui.checkbox(p, label, function()
                if SfuiDB and SfuiDB.totembar and SfuiDB.totembar[key] ~= nil then
                    return SfuiDB.totembar[key]
                end
                local def = sfui.config and sfui.config.totembar and sfui.config.totembar[key]
                if def ~= nil then return def end
                return defaultVal
            end, function(checked)
                SfuiDB = SfuiDB or {}
                SfuiDB.totembar = SfuiDB.totembar or {}
                SfuiDB.totembar[key] = checked
                if sfui.totembar and sfui.totembar.ApplySettings then
                    sfui.totembar.ApplySettings()
                end
            end, tip)
        end

        local totem_enable_cb = make_totem_cb("enable totem bar", "enabled", true, "toggle the standalone totem bar.")
        totem_enable_cb:SetPoint("TOPLEFT", shaman_guide, "BOTTOMLEFT", 0, ui.GAP_ROW)

        local totem_element_cb = make_totem_cb("color borders by element", "colorByElement", true, "color borders and glows by elemental school.")
        totem_element_cb:SetPoint("LEFT", totem_enable_cb, "LEFT", COL2_X, 0)

        local totem_timer_cb = make_totem_cb("show timer text", "showTimerText", true, "show active totem countdown timer.")
        totem_timer_cb:SetPoint("TOPLEFT", totem_enable_cb, "BOTTOMLEFT", 0, ui.GAP_ROW)

        local totem_glow_cb = make_totem_cb("show active glow", "showGlow", true, "show glow around active totems.")
        totem_glow_cb:SetPoint("LEFT", totem_timer_cb, "LEFT", COL2_X, 0)

        local totem_size_slider = ui.slider(
            p,
            "icon size:",
            function() return SfuiDB and SfuiDB.totembar and SfuiDB.totembar.size or 36 end,
            24, 64, 2,
            function(val)
                SfuiDB = SfuiDB or {}
                SfuiDB.totembar = SfuiDB.totembar or {}
                SfuiDB.totembar.size = val
                if sfui.totembar and sfui.totembar.ApplySettings then
                    sfui.totembar.ApplySettings()
                end
            end,
            "button size in pixels (default 36)."
        )
        totem_size_slider:SetPoint("TOPLEFT", totem_timer_cb, "BOTTOMLEFT", 0, -10)

        local totem_spacing_slider = ui.slider(
            p,
            "spacing:",
            function() return SfuiDB and SfuiDB.totembar and SfuiDB.totembar.spacing or 4 end,
            0, 16, 1,
            function(val)
                SfuiDB = SfuiDB or {}
                SfuiDB.totembar = SfuiDB.totembar or {}
                SfuiDB.totembar.spacing = val
                if sfui.totembar and sfui.totembar.ApplySettings then
                    sfui.totembar.ApplySettings()
                end
            end,
            "spacing between buttons (default 4)."
        )
        totem_spacing_slider:SetPoint("LEFT", totem_size_slider, "LEFT", COL2_X, 0)

        local totem_btns = ui.button_row(p, {
            { "unlock totem bar", "md", function(self)
                if sfui.totembar and sfui.totembar.ToggleUnlock then
                    local unlocked = sfui.totembar.ToggleUnlock()
                    self:SetText(unlocked and "lock totem bar" or "unlock totem bar")
                end
            end },
            { "reset position", "md", function()
                if sfui.totembar and sfui.totembar.ResetPosition then
                    sfui.totembar.ResetPosition()
                end
            end },
        }, totem_size_slider, -10, 10)
        local unlock_totem_btn = totem_btns[1]

        local show_call_cb = make_totem_cb("show call button", "showCallButton", true, "show call of the elements / ancestors / spirits button when learned.")
        show_call_cb:SetPoint("TOPLEFT", unlock_totem_btn, "BOTTOMLEFT", 0, -10)

        local show_recall_cb = make_totem_cb("show totemic recall button", "showRecallButton", true, "show totemic recall button on bar when learned.")
        show_recall_cb:SetPoint("LEFT", show_call_cb, "LEFT", COL2_X, 0)

        local show_seq_cb = make_totem_cb("show sequence button on bar", "showSequenceButton", false, "show sequence button when no call spell is learned.")
        show_seq_cb:SetPoint("TOPLEFT", show_call_cb, "BOTTOMLEFT", 0, ui.GAP_ROW)

        local seq_reset_slider = ui.slider(
            p,
            "sequence reset (sec):",
            function() return SfuiDB and SfuiDB.totembar and SfuiDB.totembar.resetTimer or 15 end,
            5, 60, 1,
            function(val)
                SfuiDB = SfuiDB or {}
                SfuiDB.totembar = SfuiDB.totembar or {}
                SfuiDB.totembar.resetTimer = val
                if sfui.totembar and sfui.totembar.ApplySettings then
                    sfui.totembar.ApplySettings()
                end
            end,
            "seconds before sequence resets (default 15)."
        )
        seq_reset_slider:SetPoint("LEFT", show_seq_cb, "LEFT", COL2_X, 0)

        -- ── Section 3: Warlock Soul Shard Purge ───────────────────────────────
        local warlock_tag = (playerClass == "WARLOCK" and " |cff00ff00(your class)|r" or "")
        local warlock_header = ui.section(p, "warlock: soul shard purge" .. warlock_tag, show_seq_cb, -20)
        local warlock_guide = ui.desc(p, "deletes excess soul shards out of combat down to your maximum limit.", warlock_header)

        local triageCfg = sfui.config.triage or {}
        local soulshard_cb = ui.db_checkbox(p, "triage", "deleteSoulShards", "prompt on excess soul shards",
            triageCfg.deleteSoulShards or false,
            "show triage prompt popup when excess shards exist.",
            function(checked)
                if checked and sfui.triage and sfui.triage.CheckSoulShards then
                    sfui.triage.CheckSoulShards()
                end
            end)
        soulshard_cb:SetPoint("TOPLEFT", warlock_guide, "BOTTOMLEFT", 0, ui.GAP_ROW)

        local soulshard_preserve_cb = ui.db_checkbox(p, "triage", "preserveSoulBag", "preserve soul/reagent bag",
            triageCfg.preserveSoulBag ~= false,
            "protect shards inside dedicated soul or reagent bags; only prune regular bags.",
            function()
                if sfui.triage and sfui.triage.CheckSoulShards then
                    sfui.triage.CheckSoulShards()
                end
            end)
        soulshard_preserve_cb:SetPoint("TOPLEFT", soulshard_cb, "BOTTOMLEFT", 0, ui.GAP_ROW)

        local soulshard_chat_cb = ui.db_checkbox(p, "triage", "soulShardChat", "chat notification summary",
            triageCfg.soulShardChat ~= false,
            "print single-line summary when shards are pruned.")
        soulshard_chat_cb:SetPoint("TOPLEFT", soulshard_preserve_cb, "BOTTOMLEFT", 0, ui.GAP_ROW)

        local soulshard_slider = ui.slider(
            p,
            "max soul shards:",
            function()
                local cfg = sfui.config.triage or {}
                local val = sfui.db.Get("triage", "maxSoulShards", cfg.maxSoulShards or 20)
                return tonumber(val) or 20
            end,
            1, 32, 1,
            function(val)
                sfui.db.Set("triage", "maxSoulShards", tonumber(val) or 20)
                if sfui.triage and sfui.triage.CheckSoulShards then
                    sfui.triage.CheckSoulShards()
                end
            end,
            "max soul shards to retain in inventory (default 20).",
            "sm"
        )
        soulshard_slider:SetPoint("TOPLEFT", soulshard_cb, "TOPLEFT", COL2_X, 4)

        local purge_now_btn = ui.button(p, "purge excess now", "md", function()
            if sfui.triage and sfui.triage.ExecutePurge then
                sfui.triage.ExecutePurge()
            elseif sfui.triage and sfui.triage.PurgeSingleExcessSoulShard then
                sfui.triage.PurgeSingleExcessSoulShard()
            end
        end)
        purge_now_btn:SetPoint("TOPLEFT", soulshard_chat_cb, "BOTTOMLEFT", 0, -10)

        local purge_hint = ui.muted(p, "macro: /click SfuiPurgeSoulShards")
        purge_hint:ClearAllPoints()
        purge_hint:SetPoint("LEFT", purge_now_btn, "RIGHT", 10, 0)

        p.customContentHeight = 600
    end,
})
