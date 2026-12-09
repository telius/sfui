local addonName, addon = ...
sfui = sfui or {}
sfui.options = sfui.options or {}
sfui.pets = sfui.pets or {}

local common = sfui.common

local CreateFrame                     = _G.CreateFrame
local InCombatLockdown                = _G.InCombatLockdown
local C_PetJournal_GetPetInfoByPetID  = _G.C_PetJournal and _G.C_PetJournal.GetPetInfoByPetID
local C_PetJournal_GetSummonedPetGUID = _G.C_PetJournal and _G.C_PetJournal.GetSummonedPetGUID
local C_Timer                         = _G.C_Timer
local pcall                           = _G.pcall
local wipe                            = sfui.common.wipe
local ipairs                          = _G.ipairs
local pairs                           = _G.pairs
local table_insert                    = table.insert
local table_sort                      = table.sort
local math_max                        = math.max
local tostring                        = _G.tostring
local string_format                   = string.format
local select                          = _G.select

sfui.options.RegisterTab({
    id = "pets",
    name = "pets",
    icon = "Interface\\Icons\\Spell_Shadow_SummonVoidWalker",
    condition = function()
        return _G.C_PetJournal and _G.C_PetJournal.GetNumPets
    end,
    build = function(p, tab_button, options_frame)
        local ui = sfui.options.ui
        local COL2_X = ui.COL2_X

        -- Header Icon & Title
        local header_icon = p:CreateTexture(nil, "ARTWORK")
        header_icon:SetSize(22, 22)
        header_icon:SetPoint("TOPLEFT", p, "TOPLEFT", ui.PAD_X, ui.PAD_Y)
        header_icon:SetTexture("Interface\\Icons\\INV_Box_PetCarrier_01")
        header_icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)

        local title = ui.title(p, "companion pet manager")
        title:ClearAllPoints()
        title:SetPoint("LEFT", header_icon, "RIGHT", ui.GAP_INLINE, 0)

        -- ── Section 1: Options & Rotation ─────────────────────────────────────
        local opt_header = ui.section(p, "automation & rotation settings", header_icon, -14)

        local pets_enable_cb = ui.checkbox(p, "enable companion auto-summon", "petsEnabled", function(checked)
            if sfui.pets.RebuildPools then sfui.pets.RebuildPools() end
            if checked and sfui.pets.RestoreIfMissing then
                C_Timer.After(0.5, sfui.pets.RestoreIfMissing)
            end
        end, "automatically summons your companion pet when lost after dismounting, taxi, or zoning.")
        pets_enable_cb:SetPoint("TOPLEFT", opt_header, "BOTTOMLEFT", 0, -10)

        local pets_resummon_cb = ui.checkbox(p, "auto-restore previous pet", "petsAutoResummon", nil,
            "re-summons your last active companion if dismissed.")
        pets_resummon_cb:SetPoint("LEFT", pets_enable_cb, "LEFT", COL2_X, 0)

        local pets_char_favs_cb = ui.checkbox(p, "use character favorites", function()
            local charDB = sfui.pets.GetCharDB and sfui.pets.GetCharDB()
            return (charDB and charDB.charFavsEnabled) or false
        end, function(checked)
            local charDB = sfui.pets.GetCharDB and sfui.pets.GetCharDB()
            if charDB then
                charDB.charFavsEnabled = checked
                if sfui.pets.RebuildPools then sfui.pets.RebuildPools() end
            end
            if p.refresh_list then p.refresh_list() end
        end, "use this character's custom favorite list instead of account-wide Pet Journal favorites.")
        pets_char_favs_cb:SetPoint("TOPLEFT", pets_enable_cb, "BOTTOMLEFT", 0, -10)
        p.char_favs_cb = pets_char_favs_cb

        if SfuiDB.petsRotationTimer == nil then SfuiDB.petsRotationTimer = 720 end
        local pets_rot_slider = ui.slider(p, "rotation timer (secs):", "petsRotationTimer", 0, 3600, 60, nil,
            "periodic timer in seconds to rotate to a new pet (0 to disable).", "md")
        pets_rot_slider:SetPoint("TOPLEFT", pets_char_favs_cb, "BOTTOMLEFT", 0, ui.GAP_CTRL)

        -- ── Section 2: Character Favorites List ───────────────────────────────
        local favs_sep = ui.divider(p, pets_rot_slider, ui.GAP_SECTION)

        local function get_char_title()
            local charKey = (sfui.pets.GetCharacterKey and sfui.pets.GetCharacterKey()) or "character"
            return "character favorites (" .. charKey .. ")"
        end

        local favs_header = ui.section(p, get_char_title(), favs_sep, -12)

        local favs_sub = ui.desc(p,
            "drag pets from your pet journal (shift+p) into the drop box, or use the action buttons.",
            favs_header, ui.GAP_TITLE_DESC)

        local action_btns = ui.button_row(p, {
            {
                "add current pet",
                "md",
                function()
                    if sfui.pets.AddCurrentPetToCharFavs then sfui.pets.AddCurrentPetToCharFavs() end
                    if p.char_favs_cb and p.char_favs_cb.SetChecked then
                        p.char_favs_cb:SetChecked(true)
                    end
                    if p.refresh_list then p.refresh_list() end
                end,
            },
            {
                "summon next",
                "sm",
                function()
                    if InCombatLockdown and InCombatLockdown() then
                        common.print("cannot summon pets in combat.")
                        return
                    end
                    if sfui.pets.SummonNext then
                        sfui.pets.SummonNext(true)
                    end
                    if p.refresh_list then
                        C_Timer.After(0.15, p.refresh_list)
                    end
                end,
            },
            {
                "clear all",
                "sm",
                function()
                    if sfui.pets.ClearCharFavs then sfui.pets.ClearCharFavs() end
                    if p.refresh_list then p.refresh_list() end
                end,
            },
        }, favs_sub, -10)
        local add_current_btn = action_btns[1]
        local clear_all_btn = action_btns[3]

        local drop_box = CreateFrame("Frame", nil, p, "BackdropTemplate")
        drop_box:SetPoint("LEFT", clear_all_btn, "RIGHT", ui.GAP_INLINE, 0)
        drop_box:SetSize(140, 22)
        drop_box:SetBackdrop(sfui.widgets.FLAT_BACKDROP)
        drop_box:SetBackdropColor(0.12, 0.12, 0.12, 0.8)
        drop_box:SetBackdropBorderColor(0, 0, 0, 1)

        local drop_text = drop_box:CreateFontString(nil, "OVERLAY", ui.FONTS.body)
        drop_text:SetPoint("CENTER")
        ui.apply_color(drop_text, "desc")
        drop_text:SetText("+ drop pet here")

        drop_box:EnableMouse(true)
        drop_box:RegisterForDrag("LeftButton")

        local function handle_pet_drop()
            local cType, petGUID = _G.GetCursorInfo()
            if (cType == "battlepet" or cType == "companion") and petGUID then
                local charDB = sfui.pets.GetCharDB and sfui.pets.GetCharDB()
                if charDB then
                    charDB.charFavs[petGUID] = true
                    charDB.charFavsEnabled = true
                    if sfui.pets.RebuildPools then sfui.pets.RebuildPools() end
                    if p.char_favs_cb and p.char_favs_cb.SetChecked then
                        p.char_favs_cb:SetChecked(true)
                    end
                    if p.refresh_list then p.refresh_list() end
                    local name = (C_PetJournal_GetPetInfoByPetID and select(8, C_PetJournal_GetPetInfoByPetID(petGUID))) or "Companion"
                    common.print("added |cff00ffff" .. tostring(name) .. "|r to character favorites.")
                end
                if _G.ClearCursor then _G.ClearCursor() end
            end
        end
        drop_box:SetScript("OnReceiveDrag", handle_pet_drop)
        drop_box:SetScript("OnMouseUp", handle_pet_drop)
        drop_box:SetScript("OnEnter", function(self)
            self:SetBackdropBorderColor(0, 1, 1, 1)
            local tip = common.get_tooltip()
            if tip then
                tip:SetOwner(self, "ANCHOR_RIGHT")
                tip:SetText("drop pet here", 1, 1, 1)
                tip:AddLine("drag any pet from your pet journal (shift+p) and drop it here to add it to this character's favorites.", 0.8, 0.8, 0.8, true)
                tip:Show()
            end
        end)
        drop_box:SetScript("OnLeave", function(self)
            self:SetBackdropBorderColor(0, 0, 0, 1)
            local tip = common.get_tooltip()
            if tip then tip:Hide() end
        end)

        -- Favorites List Frame Container
        local list_container = CreateFrame("Frame", nil, p, "BackdropTemplate")
        list_container:SetPoint("TOPLEFT", add_current_btn, "BOTTOMLEFT", 0, -10)
        list_container:SetPoint("RIGHT", p, "RIGHT", -ui.PAD_X, 0)
        list_container:SetHeight(80)
        list_container:SetBackdrop(sfui.widgets.FLAT_BACKDROP)
        list_container:SetBackdropColor(0.03, 0.03, 0.03, 0.8)
        list_container:SetBackdropBorderColor(0, 0, 0, 1)

        local empty_text = list_container:CreateFontString(nil, "OVERLAY", ui.FONTS.label)
        empty_text:SetPoint("CENTER", list_container, "CENTER", 0, 0)
        ui.apply_color(empty_text, "muted")
        empty_text:SetJustifyH("CENTER")
        empty_text:SetText("no character favorites set.\nclick 'add current pet', drag from pet journal,\nor type '/sfpet add'.")

        local row_pool = {}
        local active_rows = {}
        local sorted_guids = {}

        local function create_pet_row()
            local row = CreateFrame("Frame", nil, list_container, "BackdropTemplate")
            row:SetHeight(26)
            row:SetBackdrop(sfui.widgets.FLAT_BACKDROP)
            row:SetBackdropColor(0.08, 0.08, 0.08, 0.6)
            row:SetBackdropBorderColor(0, 0, 0, 1)

            local icon = row:CreateTexture(nil, "ARTWORK")
            icon:SetSize(20, 20)
            icon:SetPoint("LEFT", row, "LEFT", 4, 0)
            icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
            row.icon = icon

            local icon_border = row:CreateTexture(nil, "BORDER")
            icon_border:SetPoint("TOPLEFT", icon, "TOPLEFT", -1, 1)
            icon_border:SetPoint("BOTTOMRIGHT", icon, "BOTTOMRIGHT", 1, -1)
            icon_border:SetColorTexture(0, 0, 0, 1)

            local name_text = row:CreateFontString(nil, "OVERLAY", ui.FONTS.label)
            name_text:SetPoint("LEFT", icon, "RIGHT", ui.GAP_INLINE, 0)
            name_text:SetWidth(200)
            name_text:SetJustifyH("LEFT")
            name_text:SetWordWrap(false)
            row.name_text = name_text

            local type_text = row:CreateFontString(nil, "OVERLAY", ui.FONTS.muted)
            type_text:SetPoint("LEFT", name_text, "RIGHT", 6, 0)
            type_text:SetWidth(110)
            type_text:SetJustifyH("LEFT")
            ui.apply_color(type_text, "desc")
            row.type_text = type_text

            local remove_btn = (common.create_close_button and common.create_close_button(row, function()
                if row.petGUID and sfui.pets.RemovePetFromCharFavs then
                    sfui.pets.RemovePetFromCharFavs(row.petGUID)
                    p.refresh_list()
                end
            end, 18)) or ui.button(row, "×", "icon", function()
                if row.petGUID and sfui.pets.RemovePetFromCharFavs then
                    sfui.pets.RemovePetFromCharFavs(row.petGUID)
                    p.refresh_list()
                end
            end, "remove from character favorites")
            remove_btn:ClearAllPoints()
            remove_btn:SetPoint("RIGHT", row, "RIGHT", -4, 0)
            row.remove_btn = remove_btn

            local summon_btn = ui.button(row, "summon", "xs", function()
                if InCombatLockdown and InCombatLockdown() then
                    common.print("cannot summon pets in combat.")
                    return
                end
                if row.petGUID and sfui.pets.SummonPetByGUID then
                    sfui.pets.SummonPetByGUID(row.petGUID)
                    p.refresh_list()
                end
            end)
            summon_btn:ClearAllPoints()
            summon_btn:SetPoint("RIGHT", remove_btn, "LEFT", -6, 0)
            row.summon_btn = summon_btn

            row:EnableMouse(true)
            row:SetScript("OnEnter", function(self)
                self:SetBackdropColor(0.14, 0.14, 0.14, 0.9)
                local tip = common.get_tooltip()
                if self.petGUID and tip and C_PetJournal_GetPetInfoByPetID then
                    local speciesID, customName, level, _, _, _, _, name, _, petType = C_PetJournal_GetPetInfoByPetID(self.petGUID)
                    if speciesID then
                        tip:SetOwner(self, "ANCHOR_RIGHT")
                        tip:SetText(customName or name or "Companion", 1, 1, 1)
                        if customName and customName ~= name then
                            tip:AddLine(name, 0.8, 0.8, 0.8)
                        end
                        local typeName = (petType and _G["BATTLE_PET_NAME_" .. petType]) or ""
                        tip:AddLine(string_format("Level %d %s", level or 1, typeName), 0.9, 0.9, 0.3)
                        tip:Show()
                    end
                end
            end)
            row:SetScript("OnLeave", function(self)
                self:SetBackdropColor(0.08, 0.08, 0.08, 0.6)
                local tip = common.get_tooltip()
                if tip then tip:Hide() end
            end)

            return row
        end

        local function refresh_pet_list()
            favs_header:SetText(get_char_title())
            for _, row in ipairs(active_rows) do
                row:Hide()
            end
            wipe(active_rows)
            wipe(sorted_guids)

            if not _G.CollectionsJournal and _G.CollectionsJournal_LoadUI then
                pcall(_G.CollectionsJournal_LoadUI)
            end

            local charDB = sfui.pets.GetCharDB and sfui.pets.GetCharDB()
            if charDB and charDB.charFavs then
                for guid, enabled in pairs(charDB.charFavs) do
                    if enabled then
                        table_insert(sorted_guids, guid)
                    end
                end
            end

            local count = #sorted_guids
            local activeGUID = C_PetJournal_GetSummonedPetGUID and C_PetJournal_GetSummonedPetGUID()

            if count == 0 then
                empty_text:Show()
                list_container:SetHeight(80)
            else
                empty_text:Hide()
                table_sort(sorted_guids, function(a, b)
                    local nameA = (C_PetJournal_GetPetInfoByPetID and select(8, C_PetJournal_GetPetInfoByPetID(a))) or a
                    local nameB = (C_PetJournal_GetPetInfoByPetID and select(8, C_PetJournal_GetPetInfoByPetID(b))) or b
                    return tostring(nameA) < tostring(nameB)
                end)

                local ROW_HEIGHT = 28
                for i, guid in ipairs(sorted_guids) do
                    local row = row_pool[i]
                    if not row then
                        row = create_pet_row()
                        row_pool[i] = row
                    end

                    local customName, level, name, iconTex, petType
                    if C_PetJournal_GetPetInfoByPetID then
                        _, customName, level, _, _, _, _, name, iconTex, petType = C_PetJournal_GetPetInfoByPetID(guid)
                    end
                    row.petGUID = guid
                    row.icon:SetTexture(iconTex or "Interface\\Icons\\INV_Misc_QuestionMark")

                    local displayName = name or "Companion Pet"
                    if customName and customName ~= "" and customName ~= name then
                        displayName = customName .. " (" .. name .. ")"
                    end
                    row.name_text:SetText(displayName)

                    local typeName = (petType and _G["BATTLE_PET_NAME_" .. petType]) or ""
                    local lvlStr = level and ("Lv " .. level) or ""
                    if lvlStr ~= "" and typeName ~= "" then
                        row.type_text:SetText(lvlStr .. " - " .. typeName)
                    elseif lvlStr ~= "" then
                        row.type_text:SetText(lvlStr)
                    else
                        row.type_text:SetText(typeName)
                    end

                    local isSummoned = (activeGUID and activeGUID == guid)
                    if isSummoned then
                        row:SetBackdropBorderColor(0, 1, 0, 0.8)
                        if row.summon_btn and row.summon_btn.text then
                            row.summon_btn.text:SetText("active")
                            row.summon_btn.text:SetTextColor(0, 1, 0, 1)
                        end
                    else
                        row:SetBackdropBorderColor(0, 0, 0, 1)
                        if row.summon_btn and row.summon_btn.text then
                            row.summon_btn.text:SetText("summon")
                            row.summon_btn.text:SetTextColor(1, 1, 1, 1)
                        end
                    end

                    row:ClearAllPoints()
                    row:SetPoint("TOPLEFT", list_container, "TOPLEFT", 2, -((i - 1) * ROW_HEIGHT + 4))
                    row:SetPoint("RIGHT", list_container, "RIGHT", -2, 0)
                    row:Show()
                    table_insert(active_rows, row)
                end

                list_container:SetHeight(math_max(count * ROW_HEIGHT + 8, 80))
            end

            if p.update_scroll_height then
                p.update_scroll_height()
            end
        end

        p.refresh_list = refresh_pet_list
        refresh_pet_list()

        sfui.events.RegisterEvent("COMPANION_UPDATE", function()
            local f = sfui.options.GetFrame()
            if f and f:IsVisible() and f.selected_tab and f.selected_tab.tabID == "pets" then
                refresh_pet_list()
            end
        end)

        sfui.events.RegisterEvent("PET_JOURNAL_LIST_UPDATE", function()
            local f = sfui.options.GetFrame()
            if f and f:IsVisible() and f.selected_tab and f.selected_tab.tabID == "pets" then
                refresh_pet_list()
            end
        end)

        if sfui.events and sfui.events.RegisterMessage then
            sfui.events.RegisterMessage("SFUI_PET_FAVORITES_UPDATED", function()
                if p and p.refresh_list then
                    p.refresh_list()
                end
                if p and p.char_favs_cb and p.char_favs_cb.SetChecked then
                    local charDB = sfui.pets.GetCharDB and sfui.pets.GetCharDB()
                    p.char_favs_cb:SetChecked((charDB and charDB.charFavsEnabled) or false)
                end
            end)
        end
    end,
    onShow = function(p)
        if p and p.refresh_list then
            p.refresh_list()
        end
    end,
})

-- ─────────────────────────────────────────────────────────────────────────────
--  Global & Module Aliases for Pet Manager
-- ─────────────────────────────────────────────────────────────────────────────
function sfui.pets.Show()
    sfui.open_options_panel("pets")
end

function sfui.pets.Hide()
    local f = sfui.options.GetFrame()
    if f and f:IsShown() and f.selected_tab and f.selected_tab.tabID == "pets" then
        f:Hide()
    end
end

function sfui.pets.Toggle()
    sfui.toggle_options_panel("pets")
end

sfui.pets.Open = sfui.pets.Show

sfui.pets_ui = sfui.pets_ui or {}
sfui.pets_ui.CreateFrame = function()
    if not sfui.options.GetFrame() then
        sfui.create_options_panel()
    end
    return sfui.options.GetFrame()
end
sfui.pets_ui.Toggle      = sfui.pets.Toggle
sfui.pets_ui.Show        = sfui.pets.Show
sfui.pets_ui.Hide        = sfui.pets.Hide
sfui.pets_ui.Open        = sfui.pets.Show

_G["SFUI_PET_MANAGER"] = function() sfui.pets.Toggle() end
