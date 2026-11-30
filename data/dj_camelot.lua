local addonName, addon = ...
---@diagnostic disable: undefined-global, undefined-field
sfui = sfui or {}

-- ══════════════════════════════════════════════════════════════════════════════
--  sfui/data/dj_camelot.lua
--  Authoritative Dungeon Journal database for Camelot / Classic Forever client.
--  Packed via scripts/pack_dj_camelot.py with lazy metatable decoding so
--  cold boss/quest/coordinate hash tables allocate only when accessed.
-- ══════════════════════════════════════════════════════════════════════════════

sfui.dj_camelot = sfui.dj_camelot or {}

local ipairs, pairs, tonumber, type, rawset, setmetatable = _G.ipairs, _G.pairs, _G.tonumber, _G.type, _G.rawset, _G.setmetatable

local RAW_DETAILS = {
    ["hall_of_thanes"] = {
        e = { 1455, 0.435, 0.52, "Hall of Thanes Entrance", "Dungeon entrance beneath Ironforge" },
        b = {
            { "Faldrim Anvilmar", 142826, 261306, "16", { 270227, 271096, 271097 }, { [270227] = 34, [271096] = 32, [271097] = 34 } },
            { "Magmatus", 1070, 261316, "16", { 270230, 270231, 271095 }, { [270230] = 32, [270231] = 33, [271095] = 36 } },
            { "Plunder", 142840, 261311, "16", { 270228, 271098, 270229 }, { [270228] = 35, [270229] = 33, [271098] = 32 } },
            { "Durgen Dirgehammer", 142837, 261319, "16", { 270256, 270260, 270261, 274286 }, { [270256] = 28, [270260] = 27, [270261] = 25, [274286] = 51 } },
        },
        q = {
            { 96395, "An Ancient Grudge", 15, 10, "Both", "Ghostly Attendant, inside Hall of Thanes", "Ghostly Attendant, inside the dungeon", true, true, "Put the spirit of Faldrim Anvilmar to rest.", { 279899, 279900 }, "7s" },
            { 96403, "Important Heirlooms", 15, 10, "Both", "Thom Filch, Ironforge", "Thom Filch, near dungeon entrance", false, true, "Collect 8 Dwarven Heirlooms from the Hall of Thanes.", { 279898, 280096 }, "7s" },
            { 96394, "The Restless Dead", 15, 10, "Alliance", "Afadra Dunwall, Ironforge", "Afadra Dunwall, Ironforge", false, true, "Kill 15 Enraged Apparitions and 10 Tormented Souls, then put Anvilmar's spirit to rest.", { 279897, 280095 }, "7s" },
            { 96393, "Old Ironforge Incursion", 16, 9, "Alliance", "Earthseer Farsen, Dun Morogh", "King Magni Bronzebeard, Ironforge", false, true, "Enter Hall of Thanes and claim Durgen Dirgehammer's Head.", { 279894, 279895, 279896 }, "8s", true, 96391, "Requires Underground Map from Dark Iron Spies at Ironband's Compound in Dun Morogh", { { 96391, "Underground Map", "Dark Iron Map, dropped by Dark Iron Spies at Ironband's Compound, Dun Morogh", 9, { 1426, 0.77, 0.6 } }, { 96393, "Old Ironforge Incursion", "Earthseer Farsen, Dun Morogh", 9, { 1426, 0.647, 0.584 }, true } }, { 96391, "Underground Map", "Dark Iron Map, dropped by Dark Iron Spies at Ironband's Compound, Dun Morogh", 9, "Alliance", { 1426, 0.77, 0.6 } } },
            { 98423, "The Treaty of Understanding", 16, 9, "Alliance", "Stone tablet inside Reliquary of Kings", "King Magni Bronzebeard, Ironforge", true, true, "Recover the tablet from the Reliquary and deliver it to King Magni Bronzebeard.", {}, "16s" },
        },
    },
    ["ragefire_chasm"] = {
        e = { 1454, 0.526, 0.49, "Ragefire Chasm Entrance", "Dungeon entrance in the Cleft of Shadow" },
        b = {
            { "Oggleflint", 5027, 4887, "16", { 272999, 272996, 272998, 252781, 252782 }, { [272996] = 33, [272998] = 33, [272999] = 33 } },
            { "Taragaman the Hungerer", 7970, 4936, "16", { 14149, 14148, 14145, 251361, 251362, 251363, 252782 }, { [14145] = 33, [14148] = 33, [14149] = 33 } },
            { "Jergosh the Invoker", 11429, 4938, "16", { 14150, 14147, 14151, 251360, 253906 }, { [14147] = 33, [14150] = 33, [14151] = 33 } },
            { "Bazzalan", 2007, 4939, "16", { 273003, 273007, 273005, 252780, 252782, 253908, 253910 }, { [273003] = 33, [273005] = 33, [273007] = 33 } },
        },
        q = {
            { 5723, "Testing an Enemy's Strength", 15, 9, "Horde", "Rahauro, Thunder Bluff", "Rahauro", false, true, "Kill 8 Ragefire Troggs and 8 Ragefire Shaman in Ragefire Chasm.", {}, "" },
            { 5722, "Searching for the Lost Satchel", 16, 9, "Horde", "Rahauro, Thunder Bluff", "Maur Grimtotem, inside Ragefire Chasm", false, true, "Find Maur Grimtotem in Ragefire Chasm.", {}, "" },
            { 5724, "Returning the Lost Satchel", 16, 9, "Horde", "Grimtotem Satchel, taken from Maur Grimtotem's corpse inside Ragefire Chasm", "Rahauro, Thunder Bluff", true, false, "Return the Grimtotem Satchel to Rahauro in Thunder Bluff.", { 15452, 15453 }, "", true, 5722, "Requires Searching for the Lost Satchel from Rahauro in Thunder Bluff", { { 5722, "Searching for the Lost Satchel", "Rahauro, Thunder Bluff", 9, { 1456, 0.704, 0.322 } }, { 5724, "Returning the Lost Satchel", "Maur Grimtotem's corpse, inside Ragefire Chasm", 9, nil, true, nil, nil, true } } },
            { 5728, "Hidden Enemies", 16, 9, "Horde", "Thrall, Orgrimmar", "Thrall", false, true, "Slay Jergosh the Invoker and Bazzalan in Ragefire Chasm.", { 14112, 14113 }, "", true, nil, "Requires previous steps of Hidden Enemies from Thrall", { { 5726, "Hidden Enemies (Part 1)", "Thrall, Orgrimmar", nil, { 1454, 0.317, 0.378 } }, { 5727, "Hidden Enemies (Part 2)", "Thrall, Orgrimmar", nil, { 1454, 0.317, 0.378 } }, { 5728, "Hidden Enemies", "Thrall, Orgrimmar", nil, { 1454, 0.317, 0.378 }, true } }, { 5726, "Hidden Enemies (Part 1)", "Thrall, Orgrimmar", 9, "Horde", { 1454, 0.317, 0.378 } } },
            { 5761, "Slaying the Beast", 16, 9, "Horde", "Neeru Fireblade, Orgrimmar", "Neeru Fireblade", false, true, "Kill Taragaman the Hungerer and bring his heart to Neeru Fireblade.", {}, "" },
            { 5725, "The Power to Destroy...", 16, 9, "Horde", "Varimathras, Royal Quarter, Undercity", "Varimathras, Royal Quarter, Undercity", false, true, "Collect Spells of Shadow and Incantations from the Nether inside Ragefire Chasm.", { 15449, 15450, 15451 }, "Undercity +150" },
        },
    },
    ["ruins_of_lordaeron"] = {
        e = { 1420, 0.634, 0.674, "Ruins of Lordaeron Entrance", "Dungeon entrance in the Ruins of Lordaeron" },
        b = {
            { "Witherfang", 144189, 250483, "17", { 271201, 271202, 271203 }, { [271201] = 28, [271202] = 32, [271203] = 32 } },
            { "The Baron", 144188, 250660, "17", { 271204, 271205, 271206 }, { [271204] = 30, [271205] = 29, [271206] = 31 } },
            { "Viktor the Vile", 144170, 256035, "19", { 271211, 271212, 271218 }, { [271211] = 32, [271212] = 33, [271218] = 35 } },
            { "The Abandoned", 144175, 250631, "18", { 271207, 271208, 271216 }, { [271207] = 34, [271208] = 32, [271216] = 34 } },
            { "Bjork", 144170, 256097, "19", { 271209, 271210, 271217 }, { [271209] = 33, [271210] = 32, [271217] = 35 } },
            { "Rath'mael", 144175, 250657, "20", { 271213, 271214, 271215, 273085 }, { [271213] = 37, [271214] = 30, [271215] = 33 } },
            { "Lordaeron Captain", 144188, 255699, "19", { 6641, 6642 }, { [6641] = 51, [6642] = 44 }, true },
        },
        q = {
            { 95250, "Abominable Creatures", 21, 16, "Alliance", "Captain Truman, just inside Ruins of Lordaeron (left of entrance)", "Captain Truman, just inside the dungeon", true, true, "Collect the Head of the Baron in Ruins of Lordaeron.", { 279867, 279865, 279864 }, "" },
            { 97288, "Unending Torment", 21, 16, "Horde", "Abominable Head, dropped by The Baron inside Ruins of Lordaeron", "Master Apothecary Faranell, Undercity", true, true, "Bring the Abominable Head to Master Apothecary Faranell in Undercity.", { 279867, 279865, 279864 }, "" },
            { 92415, "Remember That I Love You", 22, 15, "Alliance", "Blood-Stained Letter, in dungeon graveyard near Rath'mael", "Orphan Matron Nightingale, Stormwind Cathedral", true, false, "Bring the Blood-Stained Letter to Orphan Matron Nightingale in Stormwind City.", { 279870 }, "8s" },
            { 95195, "Bloodied Insignia", 22, 16, "Alliance", "Bloodied Insignia drop from undead inside Ruins of Lordaeron", "General Marcus Jonathan, Stormwind", true, true, "Collect 10 Bloodied Insignias and take them to General Marcus Jonathan in Stormwind.", { 279868, 279869 }, "10s" },
            { 95189, "Crest of Lordaeron", 22, 16, "Alliance", "Item start: Crest of Lordaeron, inside Ruins of Lordaeron", "General Marcus Jonathan, Stormwind", true, true, "Bring the Crest of Lordaeron to General Marcus Jonathan in Stormwind.", { 280567 }, "8s" },
            { 95204, "Crest of Lordaeron", 22, 16, "Horde", "Item start: Crest of Lordaeron, inside Ruins of Lordaeron", "Oran Snakewrithe, Undercity", true, true, "Bring the Crest of Lordaeron to Oran Snakewrithe in Undercity.", { 280567 }, "8s" },
            { 92422, "The Wrath of Rath'mael", 22, 15, "Horde", "Deathguard Kristof, Brill", "Deathguard Kristof, Brill", false, false, "Defeat Rath'mael in the Ruins of Lordaeron.", { 251533, 251534 }, "12s", true, 99156, "Requires completing the 2-part 'Rear Guard Patrol' quest chain from Deathguard Linnea east of Brill", { { 356, "Rear Guard Patrol", "Deathguard Linnea, Brill", 6, { 1420, 0.656, 0.602 } }, { 99156, "Rear Guard Patrol (Part 2)", "Deathguard Linnea, Brill", 10, { 1420, 0.656, 0.602 } }, { 92422, "The Wrath of Rath'mael", "Deathguard Kristof, Brill", 15, { 1420, 0.652, 0.602 }, true } }, { 356, "Rear Guard Patrol", "Deathguard Linnea, Brill", 6, "Horde", { 1420, 0.656, 0.602 } } },
            { 92421, "Light's Justice", 22, 15, "Horde", "Morbin Lightbane, Undercity Throne Room", "Morbin Lightbane, Undercity", false, true, "Collect 25 Intact Limbs from inside the Ruins of Lordaeron.", { 279874, 279875 }, "9s" },
            { 92401, "A Frightened Request", 22, 15, "Horde", "Tabitha Heartweaver, The Sepulcher, Silverpine", "Tabitha Heartweaver, The Sepulcher", false, true, "Investigate the disappearance of Edward Heartweaver in Ruins of Lordaeron.", { 251485, 251486 }, "8s" },
            { 95216, "The New Plague", 22, 16, "Horde", "Theodore Griffs, Undercity Apothecarium", "Theodore Griffs, Undercity", false, false, "Obtain a Highly Toxic Strain from Witherfang.", { 279876, 279877 }, "10s", true, 451, "Requires completing the 3-part 'A Recipe For Death' quest chain starting with Apothecary Renferrel in The Sepulcher", { { 447, "A Recipe For Death", "Apothecary Renferrel, The Sepulcher, Silverpine", 9, { 1421, 0.428, 0.408 } }, { 450, "A Recipe For Death (Part 2)", "Master Apothecary Faranell, Undercity", 9, { 1458, 0.488, 0.692 } }, { 451, "A Recipe For Death (Part 3)", "Apothecary Renferrel, The Sepulcher, Silverpine", 9, { 1421, 0.428, 0.408 } }, { 95216, "The New Plague", "Theodore Griffs, Undercity Apothecarium", 16, { 1458, 0.465, 0.716 }, true } }, { 447, "A Recipe For Death", "Apothecary Renferrel, The Sepulcher, Silverpine", 9, "Horde", { 1421, 0.428, 0.408 } } },
        },
    },
    ["the_deadmines"] = {
        e = { 1436, 0.425, 0.717, "The Deadmines Entrance", "Dungeon entrance in Moonbrook" },
        b = {
            { "Rhahk'Zor", 14403, 644, "19", { 872, 5187, 273289, 251362, 251364, 253906, 251363 }, { [273289] = 2, [5187] = 70, [872] = 5 } },
            { "Miner Johnson", 556, 3586, "19", { 5443, 5444 }, { [5443] = 41, [5444] = 55 }, true },
            { "Sneed's Shredder", 1269, 642, "20", { 1937, 2169, 285292 }, { [1937] = 11, [2169] = 50, [285292] = 2 } },
            { "Gilnid", 7125, 643, "20", { 1156, 5199, 273297, 5194, 5195, 273293, 273092, 251360, 251364, 253902, 251361, 252777, 252778, 252780, 252782, 253904, 253906, 273086, 251340, 251341, 251342, 251343, 251344, 252771, 252772, 252773, 252774, 252775, 252776, 253908 }, { [1156] = 33, [273297] = 33, [5199] = 33 } },
            { "Mr. Smite", 2026, 646, "20", { 7230, 5192, 5196, 284715, 251362, 252779, 252780, 252781, 252782 }, { [284715] = 1, [5192] = 38, [5196] = 37, [7230] = 19 } },
            { "Captain Greenskin", 7113, 647, "20", { 5201, 10403, 5200 }, { [10403] = 27, [5200] = 28, [5201] = 38 } },
            { "Edwin VanCleef", 2029, 639, "21", { 5193, 5202, 10399, 5191, 2874, 252799, 252800, 252801, 252803, 253938, 253948, 251345, 251346, 251347, 251348, 251349, 251383, 252792, 252793, 252794, 252795, 252796, 252797, 253940, 253942, 253944, 253946 }, { [10399] = 15, [2874] = 56, [5191] = 16, [5193] = 23, [5202] = 23 } },
            { "Cookie", 1305, 645, "20", { 5198, 5197, 273298, 251360, 252778, 252779, 253910, 253912, 273102 }, { [273298] = 1, [5197] = 54, [5198] = 34 } },
        },
        q = {
            { 166, "The Defias Brotherhood", 22, 14, "Alliance", "Gryan Stoutmantle, Sentinel Hill", "Gryan Stoutmantle", false, true, "Kill Edwin VanCleef and bring his head to Gryan Stoutmantle.", { 6087, 2041, 2042 }, "30s", true, 155, "Finale of the 7-step Defias Brotherhood quest chain", { { 65, "The Defias Brotherhood", "Gryan Stoutmantle, Sentinel Hill", 14, { 1436, 0.563, 0.475 } }, { 132, "The Defias Brotherhood", "Wiley the Black, Lakeshire, Redridge", 14, { 1433, 0.214, 0.454 } }, { 135, "The Defias Brotherhood", "Gryan Stoutmantle, Sentinel Hill", 14, { 1436, 0.563, 0.475 } }, { 141, "The Defias Brotherhood", "Master Mathias Shaw, Old Town, Stormwind", 14, { 1453, 0.783, 0.707 } }, { 142, "The Defias Brotherhood", "Gryan Stoutmantle, Sentinel Hill", 14, { 1436, 0.563, 0.475 } }, { 155, "The Defias Brotherhood", "Defias Traitor, Sentinel Hill", 14, { 1436, 0.557, 0.475 } }, { 166, "The Defias Brotherhood", "Gryan Stoutmantle, Sentinel Hill", 14, { 1436, 0.564, 0.475 }, true } }, { 65, "The Defias Brotherhood", "Gryan Stoutmantle, Sentinel Hill", 14, "Alliance", { 1436, 0.563, 0.475 } } },
            { 214, "Red Silk Bandanas", 17, 14, "Alliance", "Scout Riell, Sentinel Hill", "Scout Riell", false, true, "Collect 10 Red Silk Bandanas from Defias in the Deadmines.", { 2074, 2089, 6094 }, "18s", true, 155, "Requires escorting the Defias Traitor in Gryan Stoutmantle's Defias Brotherhood chain", { { 65, "The Defias Brotherhood", "Gryan Stoutmantle, Sentinel Hill", 14, { 1436, 0.563, 0.475 } }, { 132, "The Defias Brotherhood", "Wiley the Black, Lakeshire, Redridge", 14, { 1433, 0.214, 0.454 } }, { 135, "The Defias Brotherhood", "Gryan Stoutmantle, Sentinel Hill", 14, { 1436, 0.563, 0.475 } }, { 141, "The Defias Brotherhood", "Master Mathias Shaw, Old Town, Stormwind", 14, { 1453, 0.783, 0.707 } }, { 142, "The Defias Brotherhood", "Gryan Stoutmantle, Sentinel Hill", 14, { 1436, 0.563, 0.475 } }, { 155, "The Defias Brotherhood", "Defias Traitor, Sentinel Hill", 14, { 1436, 0.557, 0.475 } }, { 214, "Red Silk Bandanas", "Scout Riell, Sentinel Hill", 14, { 1436, 0.5667, 0.4735 }, true } }, { 65, "The Defias Brotherhood", "Gryan Stoutmantle, Sentinel Hill", 14, "Alliance", { 1436, 0.563, 0.475 } } },
            { 2040, "Underground Assault", 20, 15, "Alliance", "Shoni the Shilent, Stormwind Dwarven District", "Shoni the Shilent", false, true, "Loot the Gnoam Sprecklesprocket from Sneed's Shredder.", { 7606, 7607 }, "30s" },
            { 167, "Oh Brother...", 20, 15, "Alliance", "Wilder Thistlenettle, Stormwind", "Wilder Thistlenettle", false, true, "Loot Thistlenettle's Badge from Foreman Thistlenettle outside instance portal.", { 1893 }, "16s" },
            { 168, "Collecting Memories", 18, 14, "Alliance", "Wilder Thistlenettle, Stormwind", "Wilder Thistlenettle", false, true, "Collect 4 Miners' Union Cards from undead in the mines outside the instance portal.", { 2037, 2036 }, "20s" },
            { 373, "The Unsent Letter", 22, 16, "Alliance", "An Unsent Letter, dropped by Edwin VanCleef", "Baros Alexston, Stormwind Cathedral", true, false, "Bring the Unsent Letter found on Edwin VanCleef to Baros Alexston in Stormwind.", {}, "" },
            { 92753, "Destruction in Deadmines", 18, 9, "Alliance", "Item start: Extra-Destructive Explosives, used inside The Deadmines", "Alba Fairmoon, Westfall", true, false, "Find the forge in the Deadmines and plant the explosives beside it.", {}, "20s", true, 92752, "Requires Alba Fairmoon and Sprite Jumpsprocket's 9-step Westfall/Stormwind questline", { { 92742, "Testing the Wells", "Alba Fairmoon, Sentinel Hill inn, Westfall", 9, { 1436, 0.53, 0.533 } }, { 92744, "Murloc Gills", "Alba Fairmoon, Sentinel Hill inn, Westfall", 9, { 1436, 0.53, 0.533 } }, { 92745, "The State of the Mines", "Alba Fairmoon, Sentinel Hill inn, Westfall", 9, { 1436, 0.53, 0.533 } }, { 92747, "Moonbrook Espionage", "Alba Fairmoon, Sentinel Hill inn, Westfall", 9, { 1436, 0.53, 0.533 } }, { 92748, "Explosive Consultation", "Alba Fairmoon, Sentinel Hill inn, Westfall", 9, { 1436, 0.53, 0.533 } }, { 92749, "A Dynamite Plan", "Sprite Jumpsprocket, Dwarven District, Stormwind", 9, { 1453, 0.619, 0.306 } }, { 92750, "Detonation at a Distance", "Sprite Jumpsprocket, Dwarven District, Stormwind", 9, { 1453, 0.619, 0.306 } }, { 92751, "Detonation at a Distance", "Jasper Fel, SI:7, Old Town, Stormwind", 9, { 1453, 0.803, 0.701 } }, { 92752, "Explosive Consultation", "Sprite Jumpsprocket, Dwarven District, Stormwind", 9, { 1453, 0.619, 0.306 } }, { 92753, "Destruction in Deadmines", "Use Extra-Destructive Explosives inside Deadmines", 9, nil, true, nil, nil, true } }, { 92742, "Testing the Wells", "Alba Fairmoon, Sentinel Hill inn, Westfall", 9, "Alliance", { 1436, 0.53, 0.533 } } },
            { 1806, "The Test of Righteousness", 22, 20, "Alliance", "Jordan Stilwell, Gates of Ironforge, Dun Morogh", "Jordan Stilwell, Gates of Ironforge, Dun Morogh", false, true, "Wait for Jordan Stilwell to finish forging a weapon for you.", { 6953 }, "", true, 1654, nil, { { 1649, "The Tome of Valor", "Tome of Valor: read the book to start the quest", 20, { 1453, 0.505, 0.475 } }, { 1650, "The Tome of Valor", "Duthorian Rall, Cathedral Square, Stormwind", 20, { 1453, 0.505, 0.475 } }, { 1651, "The Tome of Valor", "Daphne Stilwell, Westfall", 20, { 1436, 0.422, 0.886 } }, { 1652, "The Tome of Valor", "Daphne Stilwell, Westfall", 20, { 1436, 0.417, 0.892 } }, { 1653, "The Test of Righteousness", "Duthorian Rall, Cathedral Square, Stormwind", 20, { 1453, 0.505, 0.475 } }, { 1654, "The Test of Righteousness", "Jordan Stilwell, Gates of Ironforge, Dun Morogh", 20, { 1426, 0.526, 0.368 } }, { 1806, "The Test of Righteousness", "Jordan Stilwell, Gates of Ironforge, Dun Morogh", 20, nil, true } }, { 1649, "The Tome of Valor", "Tome of Valor: read the book to start the quest", 20, "Alliance", { 1453, 0.505, 0.475 } } },
            { 95140, "Old Fire-Eye", 26, 20, "Horde", "Lumina Windsinger, The Sepulcher, Silverpine Forest", "Lumina Windsinger, The Sepulcher, Silverpine Forest", false, true, "Use the Moonsilver Blade to destroy Old-Fire Eye in Silverpine Forest.", { 267369 }, "Undercity +150 • Earthen Ring +150 • Orgrimmar +75", true, 95126, nil, { { 91858, "Diplomatic Incident", "Danitha Morr, Bandarion Keep, Tirisfal Glades", 18, { 1420, 0.22, 0.446 } }, { 91859, "A Curious Pair", "Trevan Rol, The Sepulcher, Silverpine Forest", 18, { 1421, 0.434, 0.41 } }, { 91860, "A Grim Fate", "Deathguard Baldren, The Sepulcher, Silverpine Forest", 18, { 1421, 0.456, 0.418 } }, { 91861, "Into Fenris Keep", "Charred Remains, Fenris Isle, Silverpine Forest", 18, { 1421, 0.65, 0.342 } }, { 91862, "Lumina Windsinger", "Lumina Windsinger, Fenris Keep, Silverpine Forest", 18, { 1421, 0.657, 0.274 } }, { 96204, "The Windshaper's Wrath", "Lumina Windsinger, Fenris Keep, Silverpine Forest", 18, { 1421, 0.657, 0.274 } }, { 95034, "The Debt", "Lumina Windsinger, The Sepulcher, Silverpine Forest", 18, { 1421, 0.433, 0.41 } }, { 95036, "A Moon-Kissed Blade", "Lumina Windsinger, The Sepulcher, Silverpine Forest", 20, { 1421, 0.433, 0.41 } }, { 95111, "An Underrated Talent", "Trevan Rol, The Sepulcher, Silverpine Forest", 20, { 1421, 0.434, 0.41 } }, { 95125, "Ott's Masterwork", "Ott, Tarren Mill, Hillsbrad Foothills", 20, { 1424, 0.604, 0.262 } }, { 95126, "The Moonsilver Blade", "Ott, Tarren Mill, Hillsbrad Foothills", 20, { 1424, 0.604, 0.262 } }, { 95140, "Old Fire-Eye", "Lumina Windsinger, The Sepulcher, Silverpine Forest", 20, nil, true } }, { 91858, "Diplomatic Incident", "Danitha Morr, Bandarion Keep, Tirisfal Glades", 18, "Horde", { 1420, 0.22, 0.446 } } },
        },
    },
    ["wailing_caverns"] = {
        e = { 1413, 0.46, 0.364, "Wailing Caverns Entrance", "Cave entrance at Lushwater Oasis" },
        b = {
            { "Lord Cobrahn", 4213, 3669, "20", { 6460, 10410, 6465, 252782 }, { [10410] = 19, [6460] = 19, [6465] = 53 } },
            { "Lady Anacondra", 4313, 3671, "20", { 10412, 5404, 6446, 273088, 273098 }, { [10412] = 11, [273088] = 2, [5404] = 41, [6446] = 5 } },
            { "Kresh", 5126, 3653, "20", { 13245, 6447, 273084 }, { [13245] = 18, [273084] = 1, [6447] = 62 } },
            { "Lord Pythas", 4214, 3670, "21", { 6472, 6473, 273089, 253938, 253940, 253946 }, { [273089] = 2, [6472] = 30, [6473] = 53 } },
            { "Skum", 4203, 3674, "22", { 6449, 6448, 273137, 253944 }, { [273137] = 3, [6448] = 45, [6449] = 45 } },
            { "Lord Serpentis", 4215, 3673, "22", { 6469, 5970, 10411, 6459, 273087, 253942 }, { [10411] = 21, [5970] = 20, [6459] = 23, [6469] = 17 } },
            { "Verdan the Everliving", 4256, 5775, "24", { 6630, 6631, 6629, 253948 }, { [6629] = 21, [6630] = 38, [6631] = 38 } },
            { "Mutanus the Devourer", 4088, 3654, "24", { 6461, 6627, 6463, 10441, 252798 }, { [10441] = 65, [6461] = 29, [6463] = 30, [6627] = 24 } },
            { "Deviate Faerie Dragon", 1267, 5912, "20", { 5243, 6632, 252781 }, nil, true },
        },
        q = {
            { 914, "Leaders of the Fang", 22, 10, "Horde", "Nara Wildmane, Thunder Bluff", "Nara Wildmane", false, true, "Slay the four Fang leaders: Cobrahn, Anacondra, Pythas, and Serpentis.", { 6505, 6504 }, "35s", true, 1490, "Requires 'The Forgotten Pools' quest chain starting with Tonga Runetotem at The Crossroads", { { 870, "The Forgotten Pools", "Tonga Runetotem, The Crossroads", 10, { 1413, 0.523, 0.319 } }, { 877, "The Stagnant Oasis", "Tonga Runetotem, The Crossroads", 10, { 1413, 0.523, 0.319 } }, { 880, "Altered Beings", "Tonga Runetotem, The Crossroads", 10, { 1413, 0.523, 0.319 } }, { 1489, "Hamuul Runetotem", "Tonga Runetotem, The Crossroads", 10, { 1413, 0.523, 0.319 } }, { 1490, "Nara Wildmane", "Arch Druid Hamuul Runetotem, Elder Rise, Thunder Bluff", 10, { 1456, 0.786, 0.286 } }, { 914, "Leaders of the Fang", "Nara Wildmane, Thunder Bluff", 10, { 1456, 0.753, 0.313 }, true } }, { 870, "The Forgotten Pools", "Tonga Runetotem, The Crossroads", 10, "Horde", { 1413, 0.523, 0.319 } } },
            { 1486, "Deviate Hides", 17, 13, "Both", "Nalpak, above Wailing Caverns", "Nalpak", false, true, "Collect 20 Deviate Hides from beasts inside Wailing Caverns.", { 6480, 918 }, "25s" },
            { 1487, "Deviate Eradication", 21, 15, "Both", "Ebru, above Wailing Caverns", "Ebru", false, true, "Slay Deviate Ravagers, Deviate Vipers, Deviate Shamblers, and Deviate Dreadfangs.", { 6476, 8071, 6481 }, "28s" },
            { 1491, "Smart Drinks", 18, 13, "Both", "Mebok Mizzyrix, Ratchet", "Mebok Mizzyrix", false, true, "Bring 6 Wailing Essence to Mebok Mizzyrix in Ratchet.", { 4599, 4600 }, "30s", true, 865, "Requires 'Raptor Horns' from Mebok Mizzyrix in Ratchet", { { 865, "Raptor Horns", "Mebok Mizzyrix, Ratchet", 13, { 1413, 0.624, 0.376 } }, { 1491, "Smart Drinks", "Mebok Mizzyrix, Ratchet", 13, { 1413, 0.624, 0.376 }, true } }, { 865, "Raptor Horns", "Mebok Mizzyrix, Ratchet", 13, "Both", { 1413, 0.624, 0.376 } } },
            { 959, "Trouble at the Docks", 18, 14, "Both", "Crane Operator Bigglefuzz, Ratchet", "Crane Operator Bigglefuzz", false, true, "Recover the 99-Year-Old Port from Mad Magglish.", {}, "15s" },
            { 6981, "The Glowing Shard", 25, 15, "Both", "The Glowing Shard, dropped by Mutanus the Devourer", "Falla Sagewind, Wailing Caverns", true, false, "Bring the Glowing Shard to Falla Sagewind atop the cavern entrance.", {}, "" },
            { 962, "Serpentbloom", 18, 14, "Horde", "Apothecary Zamah, Thunder Bluff", "Apothecary Zamah, Thunder Bluff", false, true, "Collect 10 Serpentbloom from Wailing Caverns.", { 10919, 270008, 270009 }, "10s" },
        },
    },
    ["excavation_site_wetlands"] = {
        e = { 1437, 0.477, 0.562, "Excavation Site: Wetlands Entrance", "Blue mist portal under a large tree, in the hills southeast of Whelgar's Excavation, reached from Thelgen Rock" },
        b = {
            { "Saltspine", 144209, 260322, "28", { 273024, 273022, 273023 }, { [273022] = 34, [273023] = 29, [273024] = 31 } },
            { "Shadetooth", 144210, 260325, "29", { 273025, 273027, 273026, 273106 }, { [273025] = 28, [273026] = 32, [273027] = 28 } },
            { "Highland Horror", 9010, 260808, "28", {} },
            { "Relic Guardian", 144224, 260326, "31", { 273028, 273029, 273030, 270866, 273097 }, { [270866] = 29, [273028] = 31, [273029] = 31, [273030] = 29 } },
        },
        q = {
            { 95646, "Horrors in the Highland", 31, 24, "Alliance", "Rethiel the Greenwarden, Wetlands", "Rethiel the Greenwarden, Wetlands", false, true, "Defeat the Highland Horrors inside Excavation Site: Wetlands.", { 271667, 271670, 271664 }, "", true, 275, "Requires 'The Greenwarden' 4-step quest chain starting with First Mate Fitzsimmons in Menethil Harbor", { { 463, "The Greenwarden", "First Mate Fitzsimmons, Menethil Harbor, Wetlands", 20, { 1437, 0.108, 0.596 } }, { 276, "Tramping Paws", "Rethiel the Greenwarden, Wetlands", 20, { 1437, 0.562, 0.406 } }, { 277, "Fire Taboo", "Rethiel the Greenwarden, Wetlands", 20, { 1437, 0.562, 0.406 } }, { 275, "Blisters on The Land", "Rethiel the Greenwarden, Wetlands", 20, { 1437, 0.562, 0.406 } }, { 95646, "Horrors in the Highland", "Rethiel the Greenwarden, Wetlands", 24, { 1437, 0.562, 0.404 }, true } }, { 463, "The Greenwarden", "First Mate Fitzsimmons, Menethil Harbor, Wetlands", 20, "Alliance", { 1437, 0.108, 0.596 } } },
            { 95647, "Lost in the Thicket Things", 31, 24, "Alliance", "Caitlin Grassman, Menethil Harbor, Wetlands", "Ardin Grassman, inside Excavation Site: Wetlands", false, true, "Find Ardin Grassman inside Excavation Site: Wetlands.", {}, "" },
            { 95772, "Songblade Search", 31, 24, "Alliance", "Dorin Songblade, Redridge Mountains", "Daewyn Songblade, inside Excavation Site: Wetlands", false, true, "Search Excavation Site: Wetlands for Daewyn Songblade.", {}, "" },
            { 95795, "Fallen in the Fen", 31, 24, "Alliance", "Daewyn Songblade, inside Excavation Site: Wetlands", "Dorin Songblade, Redridge Mountains", true, false, "Complete Fallen in the Fen in Excavation Site: Wetlands.", { 271769, 271768 }, "", true, 95772, "Follow-up to Songblade Search from Dorin Songblade in Redridge Mountains", { { 95772, "Songblade Search", "Dorin Songblade, Redridge Mountains", 24, { 1433, 0.256, 0.464 } }, { 95795, "Fallen in the Fen", "Daewyn Songblade, inside Excavation Site: Wetlands", 24, nil, true, nil, nil, true } } },
            { 95809, "Heartwoven", 31, 24, "Alliance", "Ardin Grassman, inside Excavation Site: Wetlands", "Caitlin Grassman, Wetlands", true, false, "Complete Heartwoven in Excavation Site: Wetlands.", { 280766 }, "", true, 95647, "Follow-up to Lost in the Thicket Things from Caitlin Grassman in Menethil Harbor", { { 95647, "Lost in the Thicket Things", "Caitlin Grassman, Menethil Harbor, Wetlands", 24, { 1437, 0.119, 0.588 } }, { 95809, "Heartwoven", "Ardin Grassman, inside Excavation Site: Wetlands", 24, nil, true, nil, nil, true } } },
            { 95810, "Lost Relic Carry", 31, 24, "Alliance", "Titan Relic, dropped by Relic Guardian inside Excavation Site: Wetlands", "Prospector Whelgar, Wetlands", true, false, "Bring the Titan Relic from Relic Guardian to Prospector Whelgar in Wetlands.", {}, "" },
            { 98815, "Highland Hides", 28, 24, "Alliance", "James Halloran, Menethil Harbor, Wetlands", "James Halloran, Wetlands", false, true, "Collect Highland Hides in Excavation Site: Wetlands.", {}, "", true, 484, "Requires Young Crocolisk Skins from James Halloran in Menethil Harbor", { { 484, "Young Crocolisk Skins", "James Halloran, Menethil Harbor, Wetlands", 18, { 1437, 0.084, 0.558 } }, { 98815, "Highland Hides", "James Halloran, Menethil Harbor, Wetlands", 24, { 1437, 0.084, 0.558 }, true } }, { 484, "Young Crocolisk Skins", "James Halloran, Menethil Harbor, Wetlands", 18, "Alliance", { 1437, 0.084, 0.558 } } },
            { 98824, "Prehistoric Prism", 31, 24, "Alliance", "Prospector Whelgar, Wetlands", "High Explorer Magellas, Ironforge", false, true, "Recover the Prehistoric Prism from Relic Guardian in Excavation Site: Wetlands.", { 271716, 271767, 271766 }, "", true, 95810, "Requires turning in Lost Relic Carry from the Titan Relic dropped by Relic Guardian", { { 95810, "Lost Relic Carry", "Titan Relic, dropped by Relic Guardian inside Excavation Site: Wetlands", 24, nil, nil, nil, nil, true }, { 98824, "Prehistoric Prism", "Prospector Whelgar, Wetlands", 24, { 1437, 0.388, 0.522 }, true } } },
            { 95682, "Open the Maw", 31, 24, "Horde", "Deathstalker Agent, just outside Excavation Site: Wetlands", "Deathstalker Agent, outside entrance", false, true, "Bring the Dragonmaw Dispatch to the Deathstalker Agent just outside the excavation site.", { 271740, 271732, 271745 }, "", true, 95663, "Requires Dragonmaw Rumors from Zaruk in Hammerfall, Arathi Highlands", { { 95663, "Dragonmaw Rumors", "Zaruk, Hammerfall, Arathi Highlands", 24, { 1417, 0.74, 0.36 } }, { 95682, "Open the Maw", "Deathstalker Agent, just outside Excavation Site: Wetlands", 24, { 1437, 0.514, 0.592 }, true } }, { 95663, "Dragonmaw Rumors", "Zaruk, Hammerfall, Arathi Highlands", 24, "Horde", { 1417, 0.74, 0.36 } } },
            { 95697, "Changing Tastes", 31, 24, "Horde", "Borstan, The Drag, Orgrimmar", "Borstan, The Drag, Orgrimmar", false, true, "Enter the Excavation Sites in the Wetlands and bring back 4 Thicket Raptor Meat.", { 280766, 280805, 250185, 250077 }, "" },
            { 95664, "Elder Knowledge", 31, 24, "Horde", "Titan Relic, dropped by Relic Guardian inside Excavation Site: Wetlands", "Bashana Runetotem, Thunder Bluff", true, false, "Bring the Titan Relic from Relic Guardian to Bashana Runetotem in Thunder Bluff.", {}, "" },
            { 98823, "Earthen Echo", 31, 24, "Horde", "Bashana Runetotem, Thunder Bluff", "Muln Earthfury, Mulgore", false, true, "Complete Earthen Echo in Excavation Site: Wetlands.", { 271766, 271767, 271719 }, "", true, 95664, "Requires turning in Elder Knowledge from the Titan Relic dropped by Relic Guardian", { { 95664, "Elder Knowledge", "Titan Relic, dropped by Relic Guardian inside Excavation Site: Wetlands", 24, nil, nil, nil, nil, true }, { 98823, "Earthen Echo", "Bashana Runetotem, Elder Rise, Thunder Bluff", 24, { 1456, 0.702, 0.336 }, true } } },
        },
    },
    ["shadowfang_keep"] = {
        e = { 1421, 0.448, 0.678, "Shadowfang Keep Entrance", "Dungeon entrance north of Pyrewood Village" },
        b = {
            { "Rethilgore", 524, 3914, "20", { 5254, 273457, 273456 }, { [273456] = 2, [273457] = 2, [5254] = 82 } },
            { "Razorclaw the Butcher", 524, 3886, "22", { 1292, 6226, 6633, 273096, 253938, 253942, 253944 }, { [1292] = 10, [6226] = 42, [6633] = 40 } },
            { "Baron Silverlaine", 3222, 3887, "23", { 6321, 6323, 273637 }, { [273637] = 2, [6321] = 19, [6323] = 38 } },
            { "Commander Springvale", 3223, 4278, "24", { 6320, 3191, 273643, 273105, 6341 }, { [273643] = 2, [3191] = 34, [6320] = 29 } },
            { "Odo the Blindwatcher", 522, 4279, "24", { 6318, 6319, 273645 }, { [273645] = 2, [6318] = 33, [6319] = 57 } },
            { "Fenrus the Devourer", 2352, 4274, "24", { 6340, 3230, 273646, 251380 }, { [273646] = 2, [3230] = 18, [6340] = 71 } },
            { "Wolf Master Nandos", 11179, 3927, "25", { 3748, 6314, 273647 }, { [3748] = 56, [6314] = 37 } },
            { "Archmage Arugal", 2353, 4275, "26", { 6324, 6392, 6220 }, { [6220] = 18, [6324] = 35, [6392] = 34 } },
            { "Fel Steed / Shadow Charger", 1951, 3864, "19-21", { 6341, 932, 251341, 251362, 251363, 251364, 252781, 252782, 253902, 253904, 253906, 253908, 253910, 253912, 251381, 251382, 252799, 252801, 252803, 253940, 253946, 253948 } },
            { "Deathsworn Captain", 3224, 3872, "25", { 6642, 6641 }, nil, true },
            { "Arugal's Voidwalker", 1131, 4627, "24-25", { 5943 } },
        },
        q = {
            { 1014, "Arugal Must Die", 26, 18, "Horde", "Dalar Dawnweaver, The Sepulcher, Silverpine Forest", "Dalar Dawnweaver, The Sepulcher", false, true, "Kill Archmage Arugal and bring his head to Dalar Dawnweaver.", { 6414 }, "35s" },
            { 1013, "The Book of Ur", 26, 16, "Horde", "Keeper Bel'dugur, Undercity", "Keeper Bel'dugur", false, true, "Retrieve the Book of Ur from Shadowfang Keep.", { 6335, 4534 }, "26s" },
            { 1098, "Deathstalkers in Shadowfang", 25, 18, "Horde", "High Executor Hadrec, Silverpine", "High Executor Hadrec", false, true, "Find Deathstalker Adamant and Deathstalker Vincent in Shadowfang Keep.", { 3324 }, "28s" },
            { 1740, "The Orb of Soran'ruk", 25, 20, "Both", "Doan Karhan, The Barrens", "Doan Karhan, The Barrens", false, true, "Find 3 Soran'ruk Fragments and 1 Large Soran'ruk Fragment and return them to Doan Karhan.", { 6898, 15109 }, "" },
            { 1806, "The Test of Righteousness", 22, 20, "Alliance", "Jordan Stilwell, Gates of Ironforge, Dun Morogh", "Jordan Stilwell, Gates of Ironforge, Dun Morogh", false, true, "Wait for Jordan Stilwell to finish forging a weapon for you.", { 6953 }, "", true, 1654, nil, { { 1649, "The Tome of Valor", "Tome of Valor: read the book to start the quest", 20, { 1453, 0.505, 0.475 } }, { 1650, "The Tome of Valor", "Duthorian Rall, Cathedral Square, Stormwind", 20, { 1453, 0.505, 0.475 } }, { 1651, "The Tome of Valor", "Daphne Stilwell, Westfall", 20, { 1436, 0.422, 0.886 } }, { 1652, "The Tome of Valor", "Daphne Stilwell, Westfall", 20, { 1436, 0.417, 0.892 } }, { 1653, "The Test of Righteousness", "Duthorian Rall, Cathedral Square, Stormwind", 20, { 1453, 0.505, 0.475 } }, { 1654, "The Test of Righteousness", "Jordan Stilwell, Gates of Ironforge, Dun Morogh", 20, { 1426, 0.526, 0.368 } }, { 1806, "The Test of Righteousness", "Jordan Stilwell, Gates of Ironforge, Dun Morogh", 20, nil, true } }, { 1649, "The Tome of Valor", "Tome of Valor: read the book to start the quest", 20, "Alliance", { 1453, 0.505, 0.475 } } },
            { 95140, "Old Fire-Eye", 26, 20, "Horde", "Lumina Windsinger, The Sepulcher, Silverpine Forest", "Lumina Windsinger, The Sepulcher, Silverpine Forest", false, true, "Use the Moonsilver Blade to destroy Old-Fire Eye in Silverpine Forest.", { 267369 }, "Undercity +150 • Earthen Ring +150 • Orgrimmar +75", true, 95126, nil, { { 91858, "Diplomatic Incident", "Danitha Morr, Bandarion Keep, Tirisfal Glades", 18, { 1420, 0.22, 0.446 } }, { 91859, "A Curious Pair", "Trevan Rol, The Sepulcher, Silverpine Forest", 18, { 1421, 0.434, 0.41 } }, { 91860, "A Grim Fate", "Deathguard Baldren, The Sepulcher, Silverpine Forest", 18, { 1421, 0.456, 0.418 } }, { 91861, "Into Fenris Keep", "Charred Remains, Fenris Isle, Silverpine Forest", 18, { 1421, 0.65, 0.342 } }, { 91862, "Lumina Windsinger", "Lumina Windsinger, Fenris Keep, Silverpine Forest", 18, { 1421, 0.657, 0.274 } }, { 96204, "The Windshaper's Wrath", "Lumina Windsinger, Fenris Keep, Silverpine Forest", 18, { 1421, 0.657, 0.274 } }, { 95034, "The Debt", "Lumina Windsinger, The Sepulcher, Silverpine Forest", 18, { 1421, 0.433, 0.41 } }, { 95036, "A Moon-Kissed Blade", "Lumina Windsinger, The Sepulcher, Silverpine Forest", 20, { 1421, 0.433, 0.41 } }, { 95111, "An Underrated Talent", "Trevan Rol, The Sepulcher, Silverpine Forest", 20, { 1421, 0.434, 0.41 } }, { 95125, "Ott's Masterwork", "Ott, Tarren Mill, Hillsbrad Foothills", 20, { 1424, 0.604, 0.262 } }, { 95126, "The Moonsilver Blade", "Ott, Tarren Mill, Hillsbrad Foothills", 20, { 1424, 0.604, 0.262 } }, { 95140, "Old Fire-Eye", "Lumina Windsinger, The Sepulcher, Silverpine Forest", 20, nil, true } }, { 91858, "Diplomatic Incident", "Danitha Morr, Bandarion Keep, Tirisfal Glades", 18, "Horde", { 1420, 0.22, 0.446 } } },
            { 78307, "The Horn of Xelthos", 23, 20, "Both", "Dead Drop, Pyrewood Village, Silverpine Forest", "Dead Drop, Pyrewood Village, Silverpine Forest", false, true, "Collect C's payment from the Dead Drop near Pyrewood Village.", { 277210 }, "30s", true, 78261, nil, { { 78261, "The Horn of Xelthos", "Dead Drop, Pyrewood Village, Silverpine Forest", 20, { 1421, 0.471, 0.711 } }, { 78307, "The Horn of Xelthos", "Dead Drop, Pyrewood Village, Silverpine Forest", 20, nil, true } }, { 78261, "The Horn of Xelthos", "Dead Drop, Pyrewood Village, Silverpine Forest", 20, "Both", { 1421, 0.471, 0.711 } } },
        },
    },
    ["blackfathom_deeps"] = {
        e = { 1440, 0.145, 0.142, "Blackfathom Deeps Entrance", "Dungeon entrance on the Zoram Strand" },
        b = {
            { "Ghamoo-ra", 5027, 4887, "22", { 6907, 6908, 273839, 251382, 252801, 253940, 253942, 251384, 252800, 253938, 252798, 253946, 251381, 251380, 252803, 253944, 251383, 251345, 251346, 251347, 251348, 251349, 252792, 252793, 252794, 252795, 252796, 252797, 253948 }, { [273839] = 4, [6907] = 37, [6908] = 53 } },
            { "Lady Sarevess", 4979, 4359, "23", { 888, 3078, 11121, 252798, 251382, 251383, 253944, 251380, 251381, 252802, 252803, 252799, 253946, 253948, 253942, 251384, 253940, 252800, 253938, 251345, 251346, 251347, 251348, 251349, 252792, 252793, 252794, 252795, 252796, 252797 }, { [11121] = 25, [252798] = 25, [3078] = 25, [888] = 25 } },
            { "Gelihast", 1773, 4353, "24", { 6906, 6905, 1470, 273840, 251375, 251377, 252820, 252821, 252825, 253978, 253980, 273141, 253976, 253982, 251376, 251378, 251379, 252822, 252823, 252824, 253986, 251350, 251351, 251352, 251353, 251354, 252814, 252815, 252816, 252817, 252818, 252819, 253984 }, { [1470] = 33, [6905] = 33, [6906] = 33 } },
            { "Baron Aquanis", 12876, 12876, "25", { 16782 }, { [16782] = 92 } },
            { "Old Serra'kis", 1816, 4360, "25", { 6901, 6904, 6902, 251375, 252825, 253978, 253982, 253986, 252820, 251379, 251376, 251377, 252823, 251378, 252821, 252822, 252824, 253976, 251350, 251351, 251352, 251353, 251354, 252814, 252815, 252816, 252817, 252818, 252819, 253980, 253984 }, { [6901] = 33, [6902] = 33, [6904] = 33 } },
            { "Twilight Lord Kelris", 4939, 4400, "26", { 1155, 6903, 273846, 252820, 252821, 252822, 252823, 252825, 253982, 251379, 252824, 253986, 251378, 253980, 253984, 251377, 253976, 251375, 251376, 251350, 251351, 251352, 251353, 251354, 252814, 252815, 252816, 252817, 252818, 252819, 253978 }, { [1155] = 33, [273846] = 33, [6903] = 33 } },
            { "Aku'mai", 2837, 4401, "28", { 6911, 6910, 6909, 251376, 251377, 251378, 252821, 252824, 253980, 253984, 251379, 252820, 252822, 253982, 251375, 252823, 253986, 251350, 251351, 251352, 251353, 251354, 252814, 252815, 252816, 252817, 252818, 252819, 253976, 253978 }, { [6909] = 33, [6910] = 33, [6911] = 33 } },
            { "Lorgus Jett", 12822, 12902, "26", { 273843, 273841, 273842, 253978, 253982, 251377, 251350, 251351, 251352, 251353, 251354, 252814, 252815, 252816, 252817, 252818, 252819, 253976, 253980, 253984, 253986 } },
        },
        q = {
            { 1200, "Blackfathom Villainy", 27, 18, "Alliance", "Argent Guard Thaelrid, inside Blackfathom Deeps", "Dawnwatcher Shaedlass, Darnassus", true, true, "Kill Twilight Lord Kelris and recover his head.", { 7001, 7002 }, "35s" },
            { 6561, "Blackfathom Villainy", 27, 18, "Horde", "Argent Guard Thaelrid, inside Blackfathom Deeps", "Bashana Runetotem, Thunder Bluff", true, true, "Kill Twilight Lord Kelris and recover his head.", { 7001, 7002 }, "35s" },
            { 1275, "Researching the Corruption", 24, 18, "Alliance", "Gershala Nightwhisper, Auberdine", "Gershala Nightwhisper", false, true, "Collect 8 Corrupt Brain Stems from nagas and satyrs in Blackfathom Deeps.", { 7003, 7004 }, "25s" },
            { 1199, "Twilight Falls", 25, 20, "Alliance", "Argent Guard Manados, Darnassus", "Argent Guard Manados", false, true, "Collect 10 Twilight Pendants from cultists inside the deeps.", { 6998, 7000 }, "26s" },
            { 971, "Knowledge in the Deeps", 23, 18, "Alliance", "Gerrig Bonegrip, Ironforge", "Gerrig Bonegrip", false, true, "Recover the Lorgalis Manuscript from the Pool of Ask'ar in Blackfathom Deeps.", { 6743 }, "20s" },
            { 6922, "Baron Aquanis", 30, 21, "Horde", "Strange Water Globe, dropped by Baron Aquanis", "Je'neu Sancrea, Zoram'gar Outpost", true, true, "Return the Strange Water Globe to Je'neu Sancrea at Zoram'gar Outpost.", { 16886, 16887 }, "28s" },
            { 3765, "The Corruption Abroad", 24, 18, "Alliance", "Argos Nightwhisper, The Park, Stormwind", "Gershala Nightwhisper, Auberdine, Darkshore", false, true, "Travel to Gershala Nightwhisper in Auberdine, Darkshore.", {}, "13s • Darnassus +75" },
            { 1198, "In Search of Thaelrid", 24, 18, "Alliance", "Dawnwatcher Shaedlass, Craftsmen's Terrace, Darnassus", "Argent Guard Thaelrid, inside Blackfathom Deeps", false, true, "Find Argent Guard Thaelrid inside Blackfathom Deeps.", {}, "Argent Dawn +150 • Darnassus +150" },
            { 6564, "Allegiance to the Old Gods", 22, 17, "Horde", "Use the Damp Note dropped by Blackfathom Tide Priestesses", "Je'neu Sancrea, Zoram'gar Outpost, Ashenvale", false, true, "Bring the Damp Note to Je'neu Sancrea in Ashenvale.", {}, "11s • Darkspear Trolls +150" },
            { 6562, "Trouble in the Deeps", 22, 17, "Horde", "Tsunaman, Stonetalon Mountains", "Je'neu Sancrea, Zoram'gar Outpost, Ashenvale", false, true, "Speak to Je'neu Sancrea in Ashenvale.", {}, "Darkspear Trolls +25 • Earthen Ring +100" },
            { 6563, "The Essence of Aku'Mai", 22, 17, "Horde", "Je'neu Sancrea, Zoram'gar Outpost, Ashenvale (12, 34)", "Je'neu Sancrea, Zoram'gar Outpost, Ashenvale", false, true, "Collect 20 Sapphires of Aku'Mai in Blackfathom Deeps.", {}, "14s • Darkspear Trolls +100 • Earthen Ring +150" },
            { 6565, "Allegiance to the Old Gods", 26, 17, "Horde", "Je'neu Sancrea, Zoram'gar Outpost, Ashenvale (12, 34)", "Je'neu Sancrea, Zoram'gar Outpost, Ashenvale", false, true, "Defeat Lorgus Jett in Blackfathom Deeps.", { 17694, 17695 }, "40s • Darkspear Trolls +150 • Earthen Ring +150", true, 6564, nil, { { 6564, "Allegiance to the Old Gods", "Damp Note", 17 }, { 6565, "Allegiance to the Old Gods", "Je'neu Sancrea, Zoram'gar Outpost, Ashenvale (12, 34)", 17, nil, true } }, { 6564, "Allegiance to the Old Gods", "Damp Note", 17, "Horde" } },
            { 6921, "Amongst the Ruins", 27, 21, "Horde", "Je'neu Sancrea, Zoram'gar Outpost, Ashenvale (12, 34)", "Je'neu Sancrea, Zoram'gar Outpost, Ashenvale", false, true, "Recover the Fathom Core from the Fathom Stone in Blackfathom Deeps.", {}, "45s • Darkspear Trolls +150 • Earthen Ring +150" },
            { 1806, "The Test of Righteousness", 22, 20, "Alliance", "Jordan Stilwell, Gates of Ironforge, Dun Morogh", "Jordan Stilwell, Gates of Ironforge, Dun Morogh", false, true, "Wait for Jordan Stilwell to finish forging a weapon for you.", { 6953 }, "", true, 1654, nil, { { 1649, "The Tome of Valor", "Tome of Valor: read the book to start the quest", 20, { 1453, 0.505, 0.475 } }, { 1650, "The Tome of Valor", "Duthorian Rall, Cathedral Square, Stormwind", 20, { 1453, 0.505, 0.475 } }, { 1651, "The Tome of Valor", "Daphne Stilwell, Westfall", 20, { 1436, 0.422, 0.886 } }, { 1652, "The Tome of Valor", "Daphne Stilwell, Westfall", 20, { 1436, 0.417, 0.892 } }, { 1653, "The Test of Righteousness", "Duthorian Rall, Cathedral Square, Stormwind", 20, { 1453, 0.505, 0.475 } }, { 1654, "The Test of Righteousness", "Jordan Stilwell, Gates of Ironforge, Dun Morogh", 20, { 1426, 0.526, 0.368 } }, { 1806, "The Test of Righteousness", "Jordan Stilwell, Gates of Ironforge, Dun Morogh", 20, nil, true } }, { 1649, "The Tome of Valor", "Tome of Valor: read the book to start the quest", 20, "Alliance", { 1453, 0.505, 0.475 } } },
            { 95140, "Old Fire-Eye", 26, 20, "Horde", "Lumina Windsinger, The Sepulcher, Silverpine Forest", "Lumina Windsinger, The Sepulcher, Silverpine Forest", false, true, "Use the Moonsilver Blade to destroy Old-Fire Eye in Silverpine Forest.", { 267369 }, "Undercity +150 • Earthen Ring +150 • Orgrimmar +75", true, 95126, nil, { { 91858, "Diplomatic Incident", "Danitha Morr, Bandarion Keep, Tirisfal Glades", 18, { 1420, 0.22, 0.446 } }, { 91859, "A Curious Pair", "Trevan Rol, The Sepulcher, Silverpine Forest", 18, { 1421, 0.434, 0.41 } }, { 91860, "A Grim Fate", "Deathguard Baldren, The Sepulcher, Silverpine Forest", 18, { 1421, 0.456, 0.418 } }, { 91861, "Into Fenris Keep", "Charred Remains, Fenris Isle, Silverpine Forest", 18, { 1421, 0.65, 0.342 } }, { 91862, "Lumina Windsinger", "Lumina Windsinger, Fenris Keep, Silverpine Forest", 18, { 1421, 0.657, 0.274 } }, { 96204, "The Windshaper's Wrath", "Lumina Windsinger, Fenris Keep, Silverpine Forest", 18, { 1421, 0.657, 0.274 } }, { 95034, "The Debt", "Lumina Windsinger, The Sepulcher, Silverpine Forest", 18, { 1421, 0.433, 0.41 } }, { 95036, "A Moon-Kissed Blade", "Lumina Windsinger, The Sepulcher, Silverpine Forest", 20, { 1421, 0.433, 0.41 } }, { 95111, "An Underrated Talent", "Trevan Rol, The Sepulcher, Silverpine Forest", 20, { 1421, 0.434, 0.41 } }, { 95125, "Ott's Masterwork", "Ott, Tarren Mill, Hillsbrad Foothills", 20, { 1424, 0.604, 0.262 } }, { 95126, "The Moonsilver Blade", "Ott, Tarren Mill, Hillsbrad Foothills", 20, { 1424, 0.604, 0.262 } }, { 95140, "Old Fire-Eye", "Lumina Windsinger, The Sepulcher, Silverpine Forest", 20, nil, true } }, { 91858, "Diplomatic Incident", "Danitha Morr, Bandarion Keep, Tirisfal Glades", 18, "Horde", { 1420, 0.22, 0.446 } } },
            { 1740, "The Orb of Soran'ruk", 25, 20, "Both", "Doan Karhan, The Barrens", "Doan Karhan, The Barrens", false, true, "Find 3 Soran'ruk Fragments and 1 Large Soran'ruk Fragment and return them to Doan Karhan.", { 6898, 15109 }, "" },
        },
    },
    ["the_stockade"] = {
        e = { 1453, 0.524, 0.7, "The Stockade Entrance", "Dungeon entrance in Stormwind's Canal District" },
        b = {
            { "Targorr the Dread", 517, 1696, "24", { 273805, 273804, 273806, 251380, 251382, 253942, 251345, 251346, 251347, 251348, 251349, 252792, 252793, 252794, 252795, 252796, 252797, 253938, 253940, 253944, 253946, 253948 }, { [273804] = 2, [273805] = 2, [273806] = 2 } },
            { "Kam Deepfury", 825, 1666, "24", { 2280, 273808, 273807, 251379, 252825, 252815, 251350, 251351, 251352, 251353, 251354, 252814, 252816, 252817, 252818, 252819, 253976, 253978, 253980, 253982, 253984, 253986 }, { [2280] = 3, [273808] = 2 } },
            { "Hamhock", 3250, 1717, "25", { 273809, 273810, 273811, 251377, 251350, 251351, 251352, 251353, 251354, 252814, 252815, 252816, 252817, 252818, 252819, 253976, 253978, 253980, 253982, 253984, 253986 }, { [273809] = 2, [273810] = 2 } },
            { "Bazil Thredd", 1621, 1716, "26", { 273827, 273824, 273825, 273829, 252824, 253976, 253986, 251350, 251351, 251352, 251353, 251354, 252814, 252815, 252816, 252817, 252818, 252819, 253978, 253980, 253982, 253984 }, { [273824] = 1, [273825] = 1, [273827] = 1, [273829] = 1 } },
            { "Dextren Ward", 2149, 1715, "26", { 273820, 273817, 273819, 251375, 251376, 252820, 252821, 251350, 251351, 251352, 251353, 251354, 252814, 252815, 252816, 252817, 252818, 252819, 253976, 253978, 253980, 253982, 253984, 253986 }, { [273820] = 100 } },
            { "Bruegal Ironknuckle", 2142, 1720, "26", { 3228, 2941, 2942, 251350, 251351, 251352, 251353, 251354, 252814, 252816, 252817, 252818, 252819, 253976, 253978, 253980, 253984, 253986 }, { [2941] = 30, [2942] = 35, [3228] = 30 }, true },
        },
        q = {
            { 391, "The Stockade Riots", 29, 16, "Alliance", "Warden Thelwater, outside Stockade", "Warden Thelwater", false, true, "Kill Bazil Thredd in the Stockade and bring his head to Warden Thelwater.", { 6875, 6876, 6877 }, "30s", true, 389, "Requires The Unsent Letter from Edwin VanCleef in Deadmines and Bazil Thredd", { { 373, "The Unsent Letter", "An Unsent Letter, dropped by Edwin VanCleef inside The Deadmines", 16, nil, nil, nil, { 1436, 0.42, 0.72 }, true }, { 389, "Bazil Thredd", "Baros Alexston, Cathedral Square, Stormwind", 16, { 1453, 0.577, 0.479 } }, { 391, "The Stockade Riots", "Warden Thelwater, outside Stockade", 16, { 1453, 0.518, 0.693 }, true } } },
            { 387, "Quell The Uprising", 26, 22, "Alliance", "Warden Thelwater, outside Stockade", "Warden Thelwater", false, true, "Kill 10 Defias Prisoners, 8 Defias Convicts and 8 Defias Insurgents in the Stockade.", {}, "25s" },
            { 388, "The Color of Blood", 26, 22, "Alliance", "Nikova Raskol, Stormwind Old Town", "Nikova Raskol", false, true, "Collect 10 Red Wool Bandanas in the Stockade.", {}, "22s" },
            { 377, "Crime and Punishment", 26, 22, "Alliance", "Councilman Millstipe, Darkshire", "Councilman Millstipe", false, true, "Kill Dextren Ward in the Stockade and bring his hand to Councilman Millstipe.", { 2033, 2906 }, "28s" },
            { 386, "What Comes Around...", 25, 22, "Alliance", "Guard Berton, Lakeshire", "Guard Berton", false, true, "Kill Targorr the Dread in the Stockade and bring his head to Guard Berton.", { 3400, 1317 }, "25s" },
            { 378, "The Fury Runs Deep", 27, 25, "Alliance", "Motley Garmason, Dun Modr, Wetlands", "Motley Garmason", false, true, "Kill Kam Deepfury in the Stockade and bring his head to Motley Garmason.", { 3562, 1264 }, "26s", true, 303, "Requires The Dark Iron War from Motley Garmason in Wetlands", { { 303, "The Dark Iron War", "Motley Garmason, Dun Modr, Wetlands", 25, { 1437, 0.497, 0.182 } }, { 378, "The Fury Runs Deep", "Motley Garmason, Dun Modr, Wetlands", 25, { 1437, 0.496, 0.182 }, true } }, { 303, "The Dark Iron War", "Motley Garmason, Dun Modr, Wetlands", 25, "Alliance", { 1437, 0.497, 0.182 } } },
        },
    },
    ["city_of_dalaran"] = {
        e = { 1416, 0.085, 0.593, "City of Dalaran Entrance", "Enter through the city's sewers: drop through a grate in the streets and follow the Underbelly pipe to the portal" },
        b = {
            { "Atrexis the Grave Knight", 145787, 247126, "29", { 273032, 273033, 273036 }, { [273032] = 35, [273033] = 28, [273036] = 37 } },
            { "Arcane Anomaly", 129891, 245999, "30", { 273031, 273034, 273035 }, { [273031] = 33, [273034] = 34, [273035] = 33 } },
            { "Fel Ancient", 129894, 246003, "32", { 273037, 273038, 273039 }, { [273037] = 34, [273038] = 34, [273039] = 31 } },
            { "Unstable Sentinel", 129954, 246017, "31", { 273046, 273047, 273048, 273099 }, { [273046] = 37, [273047] = 33, [273048] = 30 } },
            { "Mana Wraith", 130220, 246931, "31", {} },
            { "Mana Devourer", 129895, 246008, "32", { 273040, 273041, 273042 }, { [273040] = 33, [273041] = 34, [273042] = 33 } },
            { "Arcanic Enigma", 129900, 246016, "30", { 273045, 273044, 273043 } },
            { "Lyn the Ignored", 130235, 247032, "32", { 273053, 273054, 273055 }, { [273053] = 28, [273054] = 36, [273055] = 36 }, true },
            { "Shade of the Archmage", 130061, 246020, "33", { 273052, 273049, 273051, 273103 }, { [273049] = 31, [273051] = 33, [273052] = 32 } },
        },
        q = {
            { 92456, "A Green Sample", 33, 24, "Alliance", "Shylamiir, Stormwind City", "Shylamiir, Stormwind City", false, true, "Complete A Green Sample in City of Dalaran.", { 279835, 279836 }, "" },
            { 92457, "Starving Arcane", 33, 30, "Alliance", "Image of Archmage Modera, Lordamere Lake near Dalaran", "Image of Archmage Modera, Silverpine Forest", false, true, "Complete Starving Arcane in City of Dalaran.", { 279837, 279838 }, "", true, 92432, "Requires Dalaran attunement starter 'An Alarming Request' from Emissary Jacques in Southshore", { { 92432, "An Alarming Request", "Emissary Jacques, Southshore", 30, { 1424, 0.484, 0.602 } }, { 92457, "Starving Arcane", "Image of Archmage Modera, Lordamere Lake near Dalaran", 30, { 1421, 0.684, 0.452 }, true } }, { 92432, "An Alarming Request", "Emissary Jacques, Southshore", 30, "Alliance", { 1424, 0.484, 0.602 } } },
            { 92458, "Heart of Disruption", 33, 30, "Alliance", "Image of Archmage Modera, Lordamere Lake near Dalaran", "Image of Archmage Modera, Silverpine Forest", false, false, "Collect the Arcane Mote for the Image of Archmage Modera near the City of Dalaran.", { 279839, 279840, 279841 }, "", true, 92432, "Requires Dalaran attunement starter 'An Alarming Request' from Emissary Jacques in Southshore", { { 92432, "An Alarming Request", "Emissary Jacques, Southshore", 30, { 1424, 0.484, 0.602 } }, { 92458, "Heart of Disruption", "Image of Archmage Modera, Lordamere Lake near Dalaran", 30, { 1421, 0.684, 0.452 }, true } }, { 92432, "An Alarming Request", "Emissary Jacques, Southshore", 30, "Alliance", { 1424, 0.484, 0.602 } } },
            { 92489, "Power Overwhelming", 33, 24, "Alliance", "High Sorcerer Andromath, Stormwind City", "High Sorcerer Andromath, Stormwind City", false, true, "Complete Power Overwhelming in City of Dalaran.", { 251962, 279849 }, "1g" },
            { 96984, "Heart of Disruption", 33, 30, "Horde", "Image of Archmage Modera, Lordamere Lake near Dalaran", "Magus Wordeen Voidglare, Tarren Mill", false, false, "Collect the Arcane Mote in the City of Dalaran for Magus Wordeen Voidglare in Tarren Mill.", { 279842, 279843, 279844 }, "Dalaran Sewer Key", true, 92434, "Requires Horde Dalaran Sewer Key attunement chain from Magus Wordeen Voidglare in Tarren Mill", { { 544, "Prison Break In", "Magus Wordeen Voidglare, Tarren Mill", 30, { 1424, 0.616, 0.208 } }, { 93680, "Key to the City", "Magus Wordeen Voidglare, Tarren Mill", 30, { 1424, 0.616, 0.208 } }, { 545, "Dalaran Patrols", "Magus Wordeen Voidglare, Tarren Mill", 30, { 1424, 0.616, 0.208 } }, { 92434, "Blood in the Streets", "Magus Wordeen Voidglare, Tarren Mill", 30, { 1424, 0.616, 0.208 } }, { 96984, "Heart of Disruption", "Image of Archmage Modera, Lordamere Lake near Dalaran", 30, { 1421, 0.684, 0.452 }, true } }, { 544, "Prison Break In", "Magus Wordeen Voidglare, Tarren Mill", 30, "Horde", { 1424, 0.616, 0.208 } } },
            { 96986, "The Grave Knight", 33, 24, "Horde", "Melisara, Tarren Mill", "Melisara, Tarren Mill", false, true, "Defeat Atrexis the Grave Knight in City of Dalaran.", { 251963, 251965 }, "1g" },
            { 96987, "Opportunistic Education", 33, 24, "Horde", "Rexxie Copperclutch, inside City of Dalaran near the sewer entrance", "Rexxie Copperclutch, inside City of Dalaran", true, true, "Collect the Founding of Dalaran from the City of Dalaran for Rexxie Copperclutch near the sewer entrance.", { 279845, 279846 }, "" },
            { 96988, "Source of Power", 33, 24, "Horde", "Doctor Martin Felben, Undercity", "Doctor Martin Felben, Undercity", false, true, "Complete Source of Power in City of Dalaran.", { 279847, 279848 }, "" },
        },
    },
    ["gnomeregan"] = {
        e = { 1426, 0.243, 0.398, "Gnomeregan Entrance", "Take the elevator down in north-west Dun Morogh, then keep left through the tunnels to the portal" },
        b = {
            { "Grubbis", 6533, 7361, "32", { 9445, 274043, 274042, 251350, 251351, 251352, 251353, 251354, 252814, 252815, 252816, 252817, 252818, 252819, 253976, 253978, 253980, 253982, 253984, 253986 }, { [9445] = 10 } },
            { "Viscous Fallout", 5497, 7079, "30", { 9452, 9453, 9454, 7091, 251350, 251351, 251352, 251353, 251354, 252814, 252815, 252816, 252817, 252818, 252819, 253976, 253978, 253980, 253982, 253984, 253986 }, { [9452] = 20, [9453] = 18, [9454] = 59 } },
            { "Electrocutioner 6000", 6915, 6235, "32", { 9446, 9447, 9448, 251350, 251351, 251352, 251353, 251354, 252814, 252815, 252816, 252817, 252818, 252819, 253976, 253978, 253980, 253982, 253984, 253986 }, { [9446] = 17, [9447] = 32, [9448] = 40 } },
            { "Crowd Pummeler 9-60", 6774, 6229, "32", { 9449, 9450, 274068, 274049, 251350, 251351, 251352, 251353, 251354, 252814, 252815, 252816, 252817, 252818, 252819, 253976, 253978, 253980, 253982, 253984, 253986 }, { [9449] = 33, [9450] = 64 } },
            { "Mekgineer Thermaplugg", 6980, 7800, "35", { 9458, 9459, 9461, 9492, 4408, 4409, 4410, 4411, 4412, 4413, 4414, 4415, 4416, 4417, 6672, 6716, 7192, 7742, 7560, 251350, 251351, 251352, 251353, 251354, 252814, 252815, 252816, 252817, 252818, 252819, 253976, 253978, 253980, 253982, 253984, 253986 }, { [9458] = 32, [9459] = 18, [9461] = 33, [9492] = 10 } },
            { "Dark Iron Ambassador", 6669, 6228, "33", { 9455, 9456, 9457, 251350, 251351, 251352, 251353, 252814, 252816, 253976, 253978, 253980, 253984 }, nil, true },
        },
        q = {
            { 2904, "A Fine Mess", 30, 24, "Both", "Kernobee, inside Gnomeregan", "Scooty, Booty Bay", true, true, "Escort Kernobee safely out of Gnomeregan.", { 9535, 9536 }, "30s" },
            { 2945, "Grime-Encrusted Ring", 34, 28, "Both", "Grime-Encrusted Ring, dropped inside Gnomeregan", "Sparklematic 5200, Gnomeregan", true, true, "Clean the Grime-Encrusted Ring at the Sparklematic 5200.", { 9328 }, "" },
            { 2951, "The Sparklematic 5200!", 30, 25, "Both", "Sparklematic 5200, inside Gnomeregan", "Sparklematic 5200", true, true, "Insert Grime-Encrusted Objects into the Sparklematic 5200.", {}, "Repeatable" },
            { 2922, "Save Techbot's Brain!", 26, 20, "Alliance", "Tinkmaster Overspark, Tinker Town, Ironforge", "Tinkmaster Overspark, Ironforge", false, true, "Recover Techbot's Memory Chip from outside the main entrance.", { 9623, 9624, 9625 }, "30s" },
            { 2924, "Essential Artificials", 30, 24, "Alliance", "Klockmort Spannerspan, Tinker Town, Ironforge", "Klockmort Spannerspan, Ironforge", false, true, "Retrieve 12 Essential Artificials from dispensers in Gnomeregan.", { 10443 }, "30s" },
            { 2841, "Rig Wars", 35, 25, "Horde", "Nogg, Valley of Honor, Orgrimmar", "Nogg, Orgrimmar", false, true, "Slay Mekgineer Thermaplugg and retrieve his Safe Combination and Rig Blueprints.", { 9623, 9624, 9625 }, "40s" },
            { 2843, "Gnomer-gooooone!", 35, 20, "Horde", "Scooty, Booty Bay", "Scooty, Booty Bay", false, false, "Wait for Scooty to calibrate the Goblin Transponder to Gnomeregan.", { 9173 }, "Goblin Transponder", true, 2842, "Requires accepting Rig Wars and completing Chief Engineer Scooty in Orgrimmar", { { 2841, "Rig Wars", "Nogg, Valley of Honor, Orgrimmar", 25, { 1454, 0.76, 0.25 }, nil, true }, { 2842, "Chief Engineer Scooty", "Sovik, Valley of Honor, Orgrimmar", 20, { 1454, 0.756, 0.252 } }, { 2843, "Gnomer-gooooone!", "Scooty, Booty Bay", 20, { 1434, 0.28, 0.77 }, true } } },
            { 2926, "Gnogaine", 27, 20, "Alliance", "Ozzie Togglevolt, Kharanos, Dun Morogh", "Ozzie Togglevolt, Kharanos, Dun Morogh", false, true, "Use the Empty Leaden Collection Phial on Irradiated Invaders or Irradiated Pillagers, then take the full phial back to Ozzie Togglevolt.", {}, "22s" },
            { 2962, "The Only Cure is More Green Glow", 30, 20, "Alliance", "Ozzie Togglevolt, Kharanos, Dun Morogh", "Ozzie Togglevolt, Kharanos, Dun Morogh", false, true, "Bring High Potency Radioactive Fallout and the Heavy Leaden Collection Phial back to Ozzie. The fallout collapses quickly.", {}, "25s", true, 2926, nil, { { 2926, "Gnogaine", "Ozzie Togglevolt, Kharanos, Dun Morogh", 20, { 1426, 0.45, 0.49 } }, { 2962, "The Only Cure is More Green Glow", "Ozzie Togglevolt, Kharanos, Dun Morogh", 20, nil, true } }, { 2926, "Gnogaine", "Ozzie Togglevolt, Kharanos, Dun Morogh", 20, "Alliance", { 1426, 0.45, 0.49 } } },
            { 2928, "Gyrodrillmatic Excavationators", 30, 20, "Alliance", "Shoni the Shilent, Stormwind City", "Shoni the Shilent, Stormwind City", false, true, "Bring twenty-four Robo-mechanical Guts to Shoni in Stormwind.", { 9608, 9609, 270045 }, "" },
            { 2930, "Data Rescue", 30, 25, "Alliance", "Master Mechanic Castpipe, Ironforge", "Master Mechanic Castpipe, Ironforge", false, true, "Bring a Prismatic Punch Card to Master Mechanic Castpipe in Ironforge.", { 9605, 9604 }, "25s", true, 2930005, nil, { { 2930001, "White Punch Card", "Caverndeep Pillagers, Caverndeep Invaders, Irradiated Invaders and Addled Lepers, outside the instance", 25, { 1426, 0.243, 0.393 } }, { 2930002, "Yellow Punch Card (Punchograph 3005-A)", "Matrix Punchograph 3005-A, Workshop area of the Train Depot, outside the instance", 25 }, { 2930003, "Blue Punch Card (Punchograph 3005-B)", "Matrix Punchograph 3005-B, The Dormitory (just past the Clean Zone), inside the instance", 25 }, { 2930004, "Red Punch Card (Punchograph 3005-C)", "Matrix Punchograph 3005-C, upper platform of the Launch Bay with Electrocutioner 6000", 25 }, { 2930005, "Prismatic Punch Card (Punchograph 3005-D)", "Matrix Punchograph 3005-D, west side of the lower level of the Engineering Labs", 25 }, { 2930, "Data Rescue", "Master Mechanic Castpipe, Ironforge", 25, nil, true } }, { 2930001, "White Punch Card", "Caverndeep Pillagers, Caverndeep Invaders, Irradiated Invaders and Addled Lepers, outside the instance", 25, "Alliance", { 1426, 0.243, 0.393 } } },
            { 2929, "The Grand Betrayal", 35, 25, "Alliance", "High Tinker Mekkatorque, Ironforge", "High Tinker Mekkatorque, Ironforge", false, true, "Kill Mekgineer Thermaplugg and return to High Tinker Mekkatorque.", { 9623, 9624, 9625 }, "35s" },
            { 2948, "Gnome Improvement", 35, 28, "Alliance", "Talvash del Kissel, Mystic Ward, Ironforge", "Talvash del Kissel, Mystic Ward, Ironforge", false, true, "Bring the Brilliant Gold Ring, a Silver Bar, a Moss Agate, and 30 silver coins to Talvash del Kissel in Ironforge.", { 9538 }, "Talvash's Gold Ring", true, 2947, nil, { { 2945, "Grime-Encrusted Ring", "Grime-Encrusted Ring, dropped by Dark Iron dwarves in Gnomeregan", 28 }, { 2947, "Return of the Ring", "The Sparklematic 5200, inside Gnomeregan", 28 }, { 2948, "Gnome Improvement", "Talvash del Kissel, Mystic Ward, Ironforge", 28, nil, true } }, { 2945, "Grime-Encrusted Ring", "Grime-Encrusted Ring, dropped by Dark Iron dwarves in Gnomeregan", 28, "Alliance" } },
            { 2950, "Nogg's Ring Redo", 35, 28, "Horde", "Nogg, Valley of Honor, Orgrimmar", "Nogg, Valley of Honor, Orgrimmar", false, true, "Bring the Brilliant Gold Ring, a Silver Bar, a Moss Agate, and 30 silver coins to Nogg in Orgrimmar.", { 9588 }, "Nogg's Gold Ring", true, 2949, nil, { { 2945, "Grime-Encrusted Ring", "Grime-Encrusted Ring, dropped by Dark Iron dwarves in Gnomeregan", 28 }, { 2949, "Return of the Ring", "The Sparklematic 5200, inside Gnomeregan", 28 }, { 2950, "Nogg's Ring Redo", "Nogg, Valley of Honor, Orgrimmar", 28, nil, true } }, { 2945, "Grime-Encrusted Ring", "Grime-Encrusted Ring, dropped by Dark Iron dwarves in Gnomeregan", 28, "Horde" } },
        },
    },
    ["razorfen_kraul"] = {
        e = { 1413, 0.429, 0.902, "Razorfen Kraul Entrance", "Southern Barrens, at the end of the thorny corridor" },
        b = {
            { "Roogug", 6168, 6168, "28", { 274155, 274152, 274149, 6841, 251350, 251351, 251352, 251353, 251354, 252814, 252815, 252816, 252817, 252818, 252819, 253976, 253978, 253980, 253982, 253984, 253986 }, { [274152] = 3, [274155] = 3 } },
            { "Aggem Thorncurse", 6097, 6166, "30", { 6681, 274158, 274159, 252820, 251350, 251351, 251352, 251353, 251354, 252814, 252815, 252816, 252817, 252818, 252819, 253976, 253978, 253980, 253982, 253984, 253986 }, { [274158] = 50, [6681] = 50 } },
            { "Death Speaker Jargba", 4644, 6765, "30", { 2816, 6685, 6682, 251350, 251351, 251352, 251353, 251354, 252814, 252815, 252816, 252817, 252818, 252819, 253976, 253978, 253980, 253982, 253984, 253986 }, { [2816] = 33, [6682] = 33, [6685] = 33 } },
            { "Overlord Ramtusk", 6168, 6168, "32", { 6687, 6686, 274161, 251379, 252821, 251350, 251351, 251352, 251353, 251354, 252814, 252815, 252816, 252817, 252818, 252819, 253976, 253978, 253980, 253982, 253984, 253986 }, { [274161] = 33, [6686] = 33, [6687] = 33 } },
            { "Agathelos the Raging", 2450, 6510, "33", { 6691, 6690, 274160, 251378, 251350, 251351, 251352, 251353, 251354, 252814, 252815, 252816, 252817, 252818, 252819, 253976, 253978, 253980, 253982, 253984, 253986 }, { [274160] = 33, [6690] = 33, [6691] = 33 } },
            { "Charlga Razorflank", 4642, 4421, "33", { 6693, 6694, 6692, 273103, 17008, 274463, 251350, 251351, 251352, 251353, 251354, 252814, 252815, 252816, 252817, 252818, 252819, 253976, 253978, 253980, 253982, 253984, 253986 }, { [6692] = 19, [6693] = 35, [6694] = 33 } },
            { "Blind Hunter", 4735, 4425, "32", { 6695, 6697, 6696, 251351, 251352, 251353, 252814, 252815, 252816, 252817, 252818, 252819, 253976, 253978, 253980, 253982, 253984 }, nil, true },
            { "Earthcaller Halmgar", 6102, 4842, "32", { 6689, 6688, 251351, 251352, 251353, 252815, 252818, 252819, 253976, 253980, 253984 }, nil, true },
        },
        q = {
            { 1142, "Mortality Wanes", 30, 25, "Alliance", "Heralath Fallowbrook, inside Razorfen Kraul", "Treshala Fallowbrook, Darnassus", true, true, "Recover Treshala's Pendant from Heralath Fallowbrook in Razorfen Kraul.", { 6751, 6752 }, "30s" },
            { 1101, "The Crone of the Kraul", 34, 29, "Alliance", "Falfindel Waywarder, Thalanaar, Feralas", "Falfindel Waywarder, Thalanaar", false, true, "Kill Charlga Razorflank and bring her Razorflank's Medallion to Falfindel Waywarder.", { 4197, 6742, 6725 }, "35s", true, 1100, "Requires Lonebrow's Journal found at the Great Lift border in Thousand Needles", { { 1100, "Lonebrow's Journal", "Henrig Lonebrow's Journal, Thousand Needles", 29, { 1441, 0.3, 0.24 } }, { 1101, "The Crone of the Kraul", "Falfindel Waywarder, Thalanaar, Feralas", 29, { 1444, 0.89, 0.46 }, true } }, { 1100, "Lonebrow's Journal", "Henrig Lonebrow's Journal, Thousand Needles", 29, "Alliance", { 1441, 0.3, 0.24 } } },
            { 1144, "Willix the Importer", 30, 23, "Both", "Willix the Importer, inside Razorfen Kraul", "Willix the Importer", true, true, "Escort Willix safely out of Razorfen Kraul.", { 6748, 6750, 6749 }, "28s" },
            { 6522, "An Unholy Alliance", 36, 28, "Horde", "Small Scroll, dropped by Charlga Razorflank", "Varimathras, Undercity", true, true, "Bring the Small Scroll to Varimathras in Undercity.", {}, "32s" },
            { 1102, "A Vengeful Fate", 34, 29, "Horde", "Auld Stonespire, Thunder Bluff", "Auld Stonespire", false, true, "Kill Charlga Razorflank and bring her heart to Auld Stonespire.", { 4197, 6742, 6725 }, "35s" },
            { 1109, "Going, Going, Guano!", 33, 30, "Horde", "Master Apothecary Faranell, Undercity", "Master Apothecary Faranell, Undercity", false, true, "Collect 1 Pile of Kraul Guano from Razorfen Kraul.", { 10710 }, "28s" },
            { 1221, "Blueleaf Tubers", 26, 20, "Both", "Mebok Mizzyrix, Ratchet, The Barrens", "Mebok Mizzyrix, Ratchet, The Barrens", false, true, "Use the Crate with Holes to summon a Snufflenose Gopher and the Command Stick to make it find 6 Blueleaf Tubers. Bring them, the Command Stick and the Crate back to Mebok Mizzyrix.", { 6755 }, "Ratchet +150" },
            { 96016, "The Tempest's Weapons", 40, 30, "Alliance", "Veyric Thunderhame, Arathi Highlands (59.6, 27.6)", "Bath'rah the Windwatcher, Alterac Mountains (80.4, 66.8)", false, true, "Deliver the Eye of the Tempest to Bath'rah the Windwatcher in Alterac Mountains.", { 280604, 280607, 280605 }, "", true, 96135, nil, { { 96264, "Elemental Aid", "Veyric Thunderhame, Arathi Highlands (59.6, 27.6)", 30, { 1417, 0.596, 0.276 } }, { 79358, "Storm, Earth, and Fire", "Veyric Thunderhame, Arathi Highlands (59.6, 27.6)", 30, { 1417, 0.596, 0.276 } }, { 96135, "Heed My Call", "Veyric Thunderhame, Arathi Highlands (59.6, 27.6)", 30, { 1417, 0.596, 0.276 } }, { 96016, "The Tempest's Weapons", "Veyric Thunderhame, Arathi Highlands (59.6, 27.6)", 30, nil, true } }, { 96264, "Elemental Aid", "Veyric Thunderhame, Arathi Highlands (59.6, 27.6)", 30, "Alliance", { 1417, 0.596, 0.276 } } },
            { 79442, "The Tempest's Weapons", 40, 30, "Horde", "Prate Cloudseer, Thousand Needles (follow your quest log)", "Bath'rah the Windwatcher, Alterac Mountains (80.4, 66.8)", false, true, "Deliver the Eye of the Tempest to Bath'rah the Windwatcher in Alterac Mountains.", { 280604, 280607, 280605 }, "", true, 79366, nil, { { 1531, "Call of Air", "Searn Firewarder, Orgrimmar (38.0, 37.7)", 30, { 1454, 0.38, 0.377 } }, { 79360, "Elemental Aid", "Prate Cloudseer, The Weathered Nook, Thousand Needles (53, 42)", 30, { 1441, 0.53, 0.42 } }, { 79364, "Eyes on the Sky", "Rau Cliffrunner, Freewind Post, Thousand Needles (46.0, 51.6)", 30, { 1441, 0.46, 0.516 } }, { 79361, "Storm, Earth, and Fire", "Prate Cloudseer, The Weathered Nook, Thousand Needles (53, 42)", 30, { 1441, 0.53, 0.42 } }, { 79366, "Heed My Call", "Prate Cloudseer, The Weathered Nook, Thousand Needles (53, 42)", 30, { 1441, 0.53, 0.42 } }, { 79442, "The Tempest's Weapons", "Prate Cloudseer, Thousand Needles (follow your quest log)", 30, nil, true } }, { 1531, "Call of Air", "Searn Firewarder, Orgrimmar (38.0, 37.7)", 30, "Horde", { 1454, 0.38, 0.377 } } },
            { 1782, "Furen's Armor", 28, 20, "Alliance", "Furen Longbeard, Dwarven District, Stormwind (64.6, 37.2)", "Furen Longbeard, Dwarven District, Stormwind (64.6, 37.2)", false, true, "Wait for Furen Longbeard to finish your armor.", { 6972 }, "", true, 1701, nil, { { 1699, "The Rethban Gauntlet", "Yorus Barleybrew, Lakeshire, Redridge Mountains", 20, { 1433, 0.215, 0.447 } }, { 1702, "The Shieldsmith", "Yorus Barleybrew, Lakeshire, Redridge Mountains", 20, { 1433, 0.215, 0.447 } }, { 1701, "Fire Hardened Mail", "Furen Longbeard, Dwarven District, Stormwind (64.6, 37.2)", 20, { 1453, 0.646, 0.372 } }, { 1782, "Furen's Armor", "Furen Longbeard, Dwarven District, Stormwind (64.6, 37.2)", 20, nil, true } }, { 1699, "The Rethban Gauntlet", "Yorus Barleybrew, Lakeshire, Redridge Mountains", 20, "Alliance", { 1433, 0.215, 0.447 } } },
            { 1848, "Brutal Hauberk", 30, 20, "Horde", "Thun'grim Firegaze, hills east of the Crossroads, The Barrens (57, 30)", "Thun'grim Firegaze, hills east of the Crossroads, The Barrens (57, 30)", false, true, "Wait for Thun'grim Firegaze to finish your armor.", { 7133 }, "", true, 1838, nil, { { 1824, "Trial at the Field of Giants", "Ruga Ragetotem, Camp Taurajo, The Barrens", 20, { 1413, 0.45, 0.59 } }, { 1825, "Speak with Thun'grim", "Ruga Ragetotem, Camp Taurajo, The Barrens", 20, { 1413, 0.45, 0.59 } }, { 1838, "Brutal Armor", "Thun'grim Firegaze, hills east of the Crossroads, The Barrens (57, 30)", 20, { 1413, 0.57, 0.3 } }, { 1848, "Brutal Hauberk", "Thun'grim Firegaze, hills east of the Crossroads, The Barrens (57, 30)", 20, nil, true } }, { 1824, "Trial at the Field of Giants", "Ruga Ragetotem, Camp Taurajo, The Barrens", 20, "Horde", { 1413, 0.45, 0.59 } } },
        },
    },
    ["scarlet_monastery_graveyard"] = {
        e = { 1420, 0.848, 0.304, "Scarlet Monastery Entrance", "Inside the Scarlet Monastery courtyard; the Graveyard is the portal on the right" },
        b = {
            { "Interrogator Vishas", 2044, 3983, "32", { 7682, 7683, 274290, 252513, 251350, 251351, 251352, 251353, 251354, 252814, 252815, 252816, 252817, 252818, 252819, 253976, 253978, 253980, 253982, 253984, 253986 }, { [252513] = 40, [274290] = 1, [7682] = 8, [7683] = 51 } },
            { "Azshir the Sleepless", 5534, 4294, "33", { 7709, 7708, 7731, 251350, 251351, 251352, 251353, 251354, 252814, 252815, 252816, 252817, 252819, 253976, 253980, 253982, 253984, 253986 }, { [7708] = 33, [7709] = 33, [7731] = 33 }, true },
            { "Fallen Champion", 5230, 4295, "33", { 7691, 7690, 7689, 252513, 251350, 251352, 251353, 251354, 252818, 252819, 253976, 253982, 253986 }, { [7689] = 33, [7690] = 33, [7691] = 33 }, true },
            { "Ironspine", 5231, 4296, "33", { 7688, 7687, 7686, 251350, 251351, 251352, 251353, 251354, 252814, 252815, 252816, 252817, 252818, 253976, 253978, 253980, 253984, 253986 }, { [7686] = 33, [7687] = 33, [7688] = 33 }, true },
            { "Bloodmage Thalnos", 11396, 4543, "34", { 7685, 7684, 274291, 252822, 251350, 251351, 251352, 251353, 251354, 252814, 252815, 252816, 252817, 252818, 252819, 253976, 253978, 253980, 253982, 253984, 253986 }, { [274291] = 1, [7684] = 48, [7685] = 50 } },
        },
        q = {
            { 1051, "Vorrel's Revenge", 33, 25, "Horde", "Vorrel Sengutz, inside Scarlet Monastery Graveyard", "Monika Sengutz, Tarren Mill", true, true, "Recover Vorrel's wedding ring and bring it to Monika Sengutz in Tarren Mill.", { 7750, 4643, 7751 }, "28s" },
            { 1113, "Hearts of Zeal", 33, 30, "Horde", "Master Apothecary Faranell, Undercity", "Master Apothecary Faranell, Undercity", false, true, "Collect 20 Hearts of Zeal from Scarlet crusaders.", {}, "30s", true, 1109, "Requires Going, Going, Guano! in Razorfen Kraul", { { 1109, "Going, Going, Guano!", "Master Apothecary Faranell, Undercity", 30, { 1458, 0.48, 0.69 } }, { 1113, "Hearts of Zeal", "Master Apothecary Faranell, Undercity", 30, { 1458, 0.48, 0.69 }, true } }, { 1109, "Going, Going, Guano!", "Master Apothecary Faranell, Undercity", 30, "Horde", { 1458, 0.48, 0.69 } } },
            { 78699, "The Eye of Bhossca", 35, 25, "Both", "Dead Drop, Pyrewood Village, Silverpine Forest", "Dead Drop, Pyrewood Village, Silverpine Forest", false, true, "Collect C's payment from the Dead Drop near Pyrewood Village.", { 277246 }, "75s", true, 78676, nil, { { 78261, "The Horn of Xelthos", "Dead Drop, Pyrewood Village, Silverpine Forest", 20, { 1421, 0.471, 0.711 } }, { 78307, "The Horn of Xelthos", "Dead Drop, Pyrewood Village, Silverpine Forest", 20, { 1421, 0.471, 0.711 } }, { 78676, "The Eye of Bhossca", "Dead Drop, Pyrewood Village, Silverpine Forest", 25, { 1421, 0.471, 0.711 } }, { 78699, "The Eye of Bhossca", "Dead Drop, Pyrewood Village, Silverpine Forest", 25, nil, true } }, { 78261, "The Horn of Xelthos", "Dead Drop, Pyrewood Village, Silverpine Forest", 20, "Both", { 1421, 0.471, 0.711 } } },
        },
    },
    ["scarlet_monastery_library"] = {
        e = { 1420, 0.854, 0.324, "Scarlet Monastery Entrance", "Inside the Scarlet Monastery; the Library has its own portal door" },
        b = {
            { "Houndmaster Loksey", 2040, 3974, "34", { 7710, 7756, 3456, 274292, 273109, 251350, 251351, 251352, 251353, 251354, 252814, 252815, 252816, 252817, 252818, 252819, 253976, 253978, 253980, 253982, 253984, 253986 }, { [7710] = 14, [7756] = 56 } },
            { "Arcanist Doan", 5266, 6487, "37", { 7711, 7712, 7713, 7714, 274293, 274294, 7146, 251398, 251399, 251400, 251401, 251402, 252843, 252844, 252845, 252846, 252847, 252896, 252897, 252898, 252899, 254038, 254040, 254042, 254044, 254046, 254048 }, { [7711] = 46, [7712] = 47, [7713] = 47, [7714] = 48 } },
        },
        q = {
            { 1050, "Mythology of the Titans", 38, 28, "Alliance", "Librarian Mae Paledust, Ironforge", "Librarian Mae Paledust, Ironforge", false, true, "Retrieve the book Mythology of the Titans from the Scarlet Monastery Library.", { 7746 }, "35s" },
            { 1049, "Compendium of the Fallen", 38, 28, "Horde", "Sage Truthseeker, Thunder Bluff", "Sage Truthseeker, Thunder Bluff", false, true, "Retrieve the Compendium of the Fallen from the Scarlet Monastery Library.", { 7747, 17508, 7749 }, "35s", nil, nil, nil, nil, nil, { "Orc", "Tauren", "Troll" } },
            { 96800, "Past Due", 38, 30, "Alliance", "Magus Olvek, Dalaran, Alterac Mountains", "Magus Olvek, Dalaran, Alterac Mountains", false, true, "Retrieve The Lost Magic of the Runemasters from the Scarlet Monastery.", { 276898, 276899 }, "45s • Kirin Tor +100" },
            { 1394, "Final Passage", 36, 25, "Horde", "Parqual Fintallas, Undercity", "Dorn Plainstalker, Thousand Needles", false, true, "Speak to Dorn Plainstalker in Thousand Needles.", { 6804, 6806 }, "", true, 6628, nil, { { 1149, "Test of Faith", "Dorn Plainstalker, Thousand Needles", 25, { 1441, 0.538, 0.414 } }, { 1150, "Test of Endurance", "Dorn Plainstalker, Thousand Needles", 25, { 1441, 0.538, 0.414 } }, { 1151, "Test of Strength", "Dorn Plainstalker, Thousand Needles", 25, { 1441, 0.538, 0.414 } }, { 1152, "Test of Lore", "Dorn Plainstalker, Thousand Needles", 25, { 1441, 0.538, 0.414 } }, { 1154, "Test of Lore", "Braug Dimspirit, Talondeep Path, Stonetalon Mountains", 25, { 1442, 0.786, 0.454 } }, { 6627, "Test of Lore", "Braug Dimspirit, Talondeep Path, Stonetalon Mountains", 25, { 1442, 0.786, 0.454 } }, { 1159, "Test of Lore", "Braug Dimspirit, Talondeep Path, Stonetalon Mountains", 25, { 1442, 0.786, 0.454 } }, { 1160, "Test of Lore", "Parqual Fintallas, Undercity", 25, { 1458, 0.576, 0.652 } }, { 6628, "Test of Lore", "Parqual Fintallas, Undercity", 25, { 1458, 0.576, 0.652 } }, { 1394, "Final Passage", "Parqual Fintallas, Undercity", 25, nil, true } }, { 1149, "Test of Faith", "Dorn Plainstalker, Thousand Needles", 25, "Horde", { 1441, 0.538, 0.414 } } },
            { 1048, "Into The Scarlet Monastery", 42, 33, "Horde", "Varimathras, Undercity", "Varimathras, Undercity", false, true, "Kill High Inquisitor Whitemane, Scarlet Commander Mograine, Herod, the Scarlet Champion and Houndmaster Loksey and then report back to Varimathras in the Undercity.", { 6802, 6803, 10711 }, "" },
            { 6141, "Brother Anton", 39, 34, "Alliance", "Brother Crowley, Cathedral of Light, Stormwind", "Brother Anton, Nijel's Point, Desolace", false, true, "Speak with Brother Anton in Desolace.", {}, "" },
            { 1053, "In the Name of the Light", 40, 34, "Alliance", "Raleigh the Devout, Southshore", "Raleigh the Devout, Southshore", false, true, "Kill High Inquisitor Whitemane, Scarlet Commander Mograine, Herod, the Scarlet Champion and Houndmaster Loksey and then report back to Raleigh the Devout in Southshore.", { 6829, 6830, 6831, 11262 }, "Stormwind +200 • Alliance +50 • Darnassus +50 • Ironforge +50 • Gnomeregan Exiles +50", true, 1052, nil, { { 261, "Down the Scarlet Path", "Brother Anton, Desolace", 34, { 1443, 0.664, 0.078 } }, { 1052, "Down the Scarlet Path", "Brother Anton, Desolace", 34, { 1443, 0.664, 0.078 } }, { 1053, "In the Name of the Light", "Raleigh the Devout, Southshore", 34, nil, true } }, { 261, "Down the Scarlet Path", "Brother Anton, Desolace", 34, "Alliance", { 1443, 0.664, 0.078 } } },
            { 1113, "Hearts of Zeal", 33, 30, "Horde", "Master Apothecary Faranell, Undercity", "Master Apothecary Faranell, Undercity", false, true, "Bring 20 Hearts of Zeal from the Scarlet Monastery to Master Apothecary Faranell.", {}, "", true, 1109, nil, { { 1109, "Going, Going, Guano!", "Master Apothecary Faranell, Apothecarium, Undercity", 30, { 1458, 0.48, 0.69 } }, { 1113, "Hearts of Zeal", "Master Apothecary Faranell, Undercity", 30, nil, true } }, { 1109, "Going, Going, Guano!", "Master Apothecary Faranell, Apothecarium, Undercity", 30, "Horde", { 1458, 0.48, 0.69 } } },
            { 78699, "The Eye of Bhossca", 35, 25, "Both", "Dead Drop, Pyrewood Village, Silverpine Forest", "Dead Drop, Pyrewood Village, Silverpine Forest", false, true, "Collect C's payment from the Dead Drop near Pyrewood Village.", { 277246 }, "75s", true, 78676, nil, { { 78261, "The Horn of Xelthos", "Dead Drop, Pyrewood Village, Silverpine Forest", 20, { 1421, 0.471, 0.711 } }, { 78307, "The Horn of Xelthos", "Dead Drop, Pyrewood Village, Silverpine Forest", 20, { 1421, 0.471, 0.711 } }, { 78676, "The Eye of Bhossca", "Dead Drop, Pyrewood Village, Silverpine Forest", 25, { 1421, 0.471, 0.711 } }, { 78699, "The Eye of Bhossca", "Dead Drop, Pyrewood Village, Silverpine Forest", 25, nil, true } }, { 78261, "The Horn of Xelthos", "Dead Drop, Pyrewood Village, Silverpine Forest", 20, "Both", { 1421, 0.471, 0.711 } } },
            { 1951, "Rituals of Power", 40, 30, "Both", "Magus Tirth, Shimmering Flats, Thousand Needles", "Tabetha, Dustwallow Marsh", false, true, "Bring the book Rituals of Power to Tabetha in Dustwallow Marsh.", {}, "", true, 1950, nil, { { 1947, "Journey to the Marsh", "Your mage trainer in a capital city: Jennea Cannon (Stormwind), Bink (Ironforge), Deino (Orgrimmar), Ursyn Ghull (Thunder Bluff) or Anastasia Hartwell (Undercity)", 30 }, { 1949, "Hidden Secrets", "Tabetha, Dustwallow Marsh", 30, { 1445, 0.46, 0.57 } }, { 1950, "Get the Scoop", "Magus Tirth, Shimmering Flats, Thousand Needles", 30, { 1441, 0.782, 0.758 } }, { 1951, "Rituals of Power", "Magus Tirth, Shimmering Flats, Thousand Needles", 30, nil, true } }, { 1947, "Journey to the Marsh", "Your mage trainer in a capital city: Jennea Cannon (Stormwind), Bink (Ironforge), Deino (Orgrimmar), Ursyn Ghull (Thunder Bluff) or Anastasia Hartwell (Undercity)", 30, "Both" } },
        },
    },
    ["the_drowned_city"] = {
        e = { 1434, 0.214, 0.279, "The Drowned City Entrance", "Underwater west of the Vile Reef: swim to Sunken Hollow by the island with the water elementals; the cave has a large tablet beside it" },
        b = {
            { "Zul'Alai", 144475, 258905, "38", { 274599, 274598, 274600 } },
            { "Var'Taka", 144487, 258924, "38", { 274602, 274601, 274613 } },
            { "Captain Dreadrise", 142144, 260042, "39", { 274604, 274605, 274603 } },
            { "Deathless Marrow", 142245, 270885, "39", { 274606, 274614, 274607 } },
            { "Primeval Elemental", 129945, 270887, "38", { 274611, 274612, 274615 }, { [274611] = 33, [274612] = 33, [274615] = 33 } },
            { "Gill", 144023, 264177, "38", { 286646, 286649 }, nil, true },
            { "Umbra", 144022, 264172, "38", { 286662, 286658 }, nil, true },
            { "\"Pyromancer\" Braxton", 142457, 260468, "38", { 286650, 286651 }, nil, true },
            { "Min'loth the Serpent", 142322, 260274, "40", { 274610, 274608, 274609 } },
        },
        q = {
            { 95770, "Locating the Lost City", 40, 30, "Horde", "Kin'weelay, Grom'gol Base Camp, Stranglethorn Vale", "Kin'weelay, Grom'gol Base Camp, Stranglethorn Vale", false, true, "Explore the Vile Reef off the coast of Stranglethorn Vale and find the cavern entrance to The Drowned City.", {}, "", true, 95748, "Requires The Vile Reef and The Gurubashi Legends of Old from Kin'weelay in Grom'gol", { { 629, "The Vile Reef", "Kin'weelay, Grom'gol Base Camp, Stranglethorn Vale", 30, { 1434, 0.323, 0.277 } }, { 95748, "The Gurubashi Legends of Old", "Kin'weelay, Grom'gol Base Camp, Stranglethorn Vale", 30, { 1434, 0.323, 0.277 } }, { 95770, "Locating the Lost City", "Kin'weelay, Grom'gol Base Camp, Stranglethorn Vale", 30, { 1434, 0.323, 0.277 }, true } }, { 629, "The Vile Reef", "Kin'weelay, Grom'gol Base Camp, Stranglethorn Vale", 30, "Horde", { 1434, 0.323, 0.277 } } },
            { 95775, "The Drowned City", 40, 30, "Horde", "Kin'weelay, Grom'gol Base Camp, Stranglethorn Vale", "Kin'weelay, Grom'gol Base Camp, Stranglethorn Vale", false, true, "Use the hide and charcoal to make rubbings of the four Tablets of I'lalai in the Drowned City.", { 279885, 279886, 279887 }, "35s", true, 95770, "Requires Kin'weelay's Vile Reef and Locating the Lost City questline in Grom'gol", { { 629, "The Vile Reef", "Kin'weelay, Grom'gol Base Camp, Stranglethorn Vale", 30, { 1434, 0.323, 0.277 } }, { 95748, "The Gurubashi Legends of Old", "Kin'weelay, Grom'gol Base Camp, Stranglethorn Vale", 30, { 1434, 0.323, 0.277 } }, { 95770, "Locating the Lost City", "Kin'weelay, Grom'gol Base Camp, Stranglethorn Vale", 30, { 1434, 0.323, 0.277 } }, { 95775, "The Drowned City", "Kin'weelay, Grom'gol Base Camp, Stranglethorn Vale", 30, { 1434, 0.323, 0.277 }, true } }, { 629, "The Vile Reef", "Kin'weelay, Grom'gol Base Camp, Stranglethorn Vale", 30, "Horde", { 1434, 0.323, 0.277 } } },
            { 95776, "The Only Good Brinescale...", 38, 30, "Horde", "Commander Aggro'gosh, Grom'gol Base Camp, Stranglethorn Vale", "Commander Aggro'gosh, Grom'gol Base Camp", false, true, "Kill Var'Taka in the Drowned City.", { 279888, 279889 }, "", true, 95770, "Requires Enemies in the Water and Locating the Lost City in Grom'gol", { { 629, "The Vile Reef", "Kin'weelay, Grom'gol Base Camp, Stranglethorn Vale", 30, { 1434, 0.323, 0.277 } }, { 95748, "The Gurubashi Legends of Old", "Kin'weelay, Grom'gol Base Camp, Stranglethorn Vale", 30, { 1434, 0.323, 0.277 } }, { 95773, "Enemies in the Water", "Commander Aggro'gosh, Grom'gol Base Camp, Stranglethorn Vale", 30, { 1434, 0.322, 0.288 } }, { 95770, "Locating the Lost City", "Kin'weelay, Grom'gol Base Camp, Stranglethorn Vale", 30, { 1434, 0.323, 0.277 } }, { 95776, "The Only Good Brinescale...", "Commander Aggro'gosh, Grom'gol Base Camp, Stranglethorn Vale", 30, { 1434, 0.322, 0.288 }, true } }, { 629, "The Vile Reef", "Kin'weelay, Grom'gol Base Camp, Stranglethorn Vale", 30, "Horde", { 1434, 0.323, 0.277 } } },
            { 96774, "Ancient Gurubashi Idol", 40, 30, "Horde", "Mazu'kon, Mulgore", "Mazu'kon, Mulgore", false, true, "Recover an Ancient Gurubashi Idol from the Drowned City.", {}, "Earthen Ring +300 • Darkspear Trolls +150" },
            { 95787, "Take Two With Water", 40, 30, "Alliance", "Loremaster Dibbs, Southshore, Hillsbrad Foothills", "Loremaster Dibbs, Southshore", false, true, "Make rubbings of the four Tablets of I'lalai in the Drowned City.", { 279880, 279881 }, "35s" },
            { 95788, "Magics of the Drowned City", 40, 30, "Alliance", "Loremaster Dibbs, Southshore, Hillsbrad Foothills", "Loremaster Dibbs, Southshore", false, true, "Collect 5 I'lalai Fetishes from the trolls in the Drowned City.", { 279879, 279878 }, "35s" },
            { 97130, "Ancient Gurubashi Secrets", 40, 34, "Alliance", "Archmage Timear, Dalaran, Alterac Mountains", "Archmage Timear, Dalaran", false, true, "Recover an Ancient Gurubashi Idol from the Drowned City.", {}, "50s • Kirin Tor +300" },
            { 95789, "Shady Saltseers", 40, 34, "Both", "Krazek, Booty Bay, Stranglethorn Vale", "Krazek, Booty Bay", false, true, "Collect 10 Voodoo-Infused Artifacts from the Saltseer pirates in the Drowned City.", { 279882, 279930 }, "1g" },
            { 95791, "The Saltseer Captain", 40, 34, "Both", "Krazek, Booty Bay, Stranglethorn Vale", "Krazek, Booty Bay", false, true, "Slay Captain Dreadrise and 3 Saltseer Coroners in the Drowned City.", { 279883, 279884 }, "" },
            { 96078, "A Tale Spun Around the Fire", 40, 30, "Horde", "Kin'weelay, Grom'gol Base Camp, Stranglethorn Vale", "Master Gadrin, Sen'jin Village, Durotar", false, true, "Take the tablet etchings to Master Gadrin in Sen'jin Village in Durotar.", { 279885, 279886, 279887 }, "35s", true, 95775, nil, { { 629, "The Vile Reef", "Kin'weelay, Grom'gol Base Camp, Stranglethorn Vale", 30, { 1434, 0.323, 0.277 } }, { 95748, "The Gurubashi Legends of Old", "Kin'weelay, Grom'gol Base Camp, Stranglethorn Vale", 30, { 1434, 0.323, 0.277 } }, { 95770, "Locating the Lost City", "Kin'weelay, Grom'gol Base Camp, Stranglethorn Vale", 30, { 1434, 0.323, 0.277 } }, { 95775, "The Drowned City", "Kin'weelay, Grom'gol Base Camp, Stranglethorn Vale", 30, { 1434, 0.323, 0.277 } }, { 96078, "A Tale Spun Around the Fire", "Kin'weelay, Grom'gol Base Camp, Stranglethorn Vale", 30, nil, true } }, { 629, "The Vile Reef", "Kin'weelay, Grom'gol Base Camp, Stranglethorn Vale", 30, "Horde", { 1434, 0.323, 0.277 } } },
            { 95799, "Findings for the Explorer's League", 40, 30, "Alliance", "Loremaster Dibbs, Southshore, Hillsbrad Foothills", "Historian Karnik, Hall of Explorers, Ironforge", false, true, "Take Dibbs' I'lalai Translations to Historian Karnik in Ironforge.", { 279880, 279881 }, "35s • Stormwind +75 • Ironforge +50", true, 95787, nil, { { 203, "The Second Rebellion", "Sergeant Yohwa, Rebel Camp, Stranglethorn Vale", 30, { 1434, 0.38, 0.034 } }, { 204, "Bad Medicine", "Sergeant Yohwa, Rebel Camp, Stranglethorn Vale", 30, { 1434, 0.38, 0.034 } }, { 207, "Kurzen's Mystery", "Brother Nimetz, Rebel Camp, Stranglethorn Vale", 30, { 1434, 0.378, 0.036 } }, { 205, "Troll Witchery", "Brother Nimetz, Rebel Camp, Stranglethorn Vale", 30, { 1434, 0.378, 0.036 } }, { 95786, "An Acquaintance in Southshore", "Brother Nimetz, Rebel Camp, Stranglethorn Vale", 30, { 1434, 0.378, 0.036 } }, { 95787, "Take Two With Water", "Loremaster Dibbs, Southshore, Hillsbrad Foothills", 30, { 1424, 0.506, 0.571 } }, { 95799, "Findings for the Explorer's League", "Loremaster Dibbs, Southshore, Hillsbrad Foothills", 30, nil, true } }, { 203, "The Second Rebellion", "Sergeant Yohwa, Rebel Camp, Stranglethorn Vale", 30, "Alliance", { 1434, 0.38, 0.034 } } },
            { 95798, "The Web of Magic", 40, 30, "Alliance", "Loremaster Dibbs, Southshore, Hillsbrad Foothills", "Abra Cadabra, Dalaran", false, true, "Take the I'lalai Fetish to Abra Cadabra in Dalaran.", { 279879, 279878 }, "35s • Stormwind +75", true, 95788, nil, { { 203, "The Second Rebellion", "Sergeant Yohwa, Rebel Camp, Stranglethorn Vale", 30, { 1434, 0.38, 0.034 } }, { 204, "Bad Medicine", "Sergeant Yohwa, Rebel Camp, Stranglethorn Vale", 30, { 1434, 0.38, 0.034 } }, { 207, "Kurzen's Mystery", "Brother Nimetz, Rebel Camp, Stranglethorn Vale", 30, { 1434, 0.378, 0.036 } }, { 205, "Troll Witchery", "Brother Nimetz, Rebel Camp, Stranglethorn Vale", 30, { 1434, 0.378, 0.036 } }, { 95786, "An Acquaintance in Southshore", "Brother Nimetz, Rebel Camp, Stranglethorn Vale", 30, { 1434, 0.378, 0.036 } }, { 95788, "Magics of the Drowned City", "Loremaster Dibbs, Southshore, Hillsbrad Foothills", 30, { 1424, 0.506, 0.571 } }, { 95798, "The Web of Magic", "Loremaster Dibbs, Southshore, Hillsbrad Foothills", 30, nil, true } }, { 203, "The Second Rebellion", "Sergeant Yohwa, Rebel Camp, Stranglethorn Vale", 30, "Alliance", { 1434, 0.38, 0.034 } } },
        },
    },
    ["scarlet_monastery_armory"] = {
        e = { 1420, 0.826, 0.338, "Scarlet Monastery Entrance", "Inside the Scarlet Monastery; the Armory door needs The Scarlet Key from the Library" },
        b = {
            { "Herod", 2041, 3975, "40", { 7717, 7718, 7719, 10330, 274295, 251398, 251399, 251400, 251401, 251402, 252843, 252844, 252845, 252846, 252847, 252896, 252897, 252898, 252899, 254038, 254040, 254042, 254044, 254046, 254048 }, { [7717] = 14, [7718] = 34, [7719] = 33 } },
        },
        q = {
            { 1053, "In the Name of the Light", 40, 34, "Alliance", "Raleigh the Devout, Southshore", "Raleigh the Devout, Southshore", false, true, "Slay High Inquisitor Whitemane, Scarlet Commander Mograine, Herod, and Houndmaster Loksey.", { 6829, 6830, 6831, 11262 }, "45s", true, 1052, "Requires Down the Scarlet Path from Brother Anton at Nijel's Point in Desolace", { { 261, "Down the Scarlet Path", "Brother Anton, Nijel's Point, Desolace", 34, { 1443, 0.664, 0.078 } }, { 1052, "Down the Scarlet Path", "Brother Anton, Nijel's Point, Desolace", 34, { 1443, 0.664, 0.078 } }, { 1053, "In the Name of the Light", "Raleigh the Devout, Southshore", 34, { 1424, 0.514, 0.584 }, true } }, { 261, "Down the Scarlet Path", "Brother Anton, Nijel's Point, Desolace", 34, "Alliance", { 1443, 0.664, 0.078 } } },
            { 1048, "Into The Scarlet Monastery", 42, 33, "Horde", "Varimathras, Undercity", "Varimathras, Undercity", false, true, "Kill High Inquisitor Whitemane, Scarlet Commander Mograine, Herod, the Scarlet Champion and Houndmaster Loksey and then report back to Varimathras in the Undercity.", { 6802, 6803, 10711 }, "" },
            { 6141, "Brother Anton", 39, 34, "Alliance", "Brother Crowley, Cathedral of Light, Stormwind", "Brother Anton, Nijel's Point, Desolace", false, true, "Speak with Brother Anton in Desolace.", {}, "" },
            { 1113, "Hearts of Zeal", 33, 30, "Horde", "Master Apothecary Faranell, Undercity", "Master Apothecary Faranell, Undercity", false, true, "Master Apothecary Faranell in the Undercity wants 20 Hearts of Zeal.", {}, "", true, 1109, nil, { { 1109, "Going, Going, Guano!", "Master Apothecary Faranell, Apothecarium, Undercity", 30, { 1458, 0.48, 0.69 } }, { 1113, "Hearts of Zeal", "Master Apothecary Faranell, Undercity", 30, nil, true } }, { 1109, "Going, Going, Guano!", "Master Apothecary Faranell, Apothecarium, Undercity", 30, "Horde", { 1458, 0.48, 0.69 } } },
        },
    },
    ["scarlet_monastery_cathedral"] = {
        e = { 1420, 0.826, 0.338, "Scarlet Monastery Entrance", "Inside the Scarlet Monastery; the Cathedral door needs The Scarlet Key from the Library" },
        b = {
            { "High Inquisitor Fairbanks", 2605, 4542, "40", { 19507, 19508, 19509, 251398, 251399, 251400, 251401, 251402, 252843, 252844, 252845, 252846, 252847, 252896, 252897, 252898, 252899, 254038, 254040, 254042, 254046, 254048 }, { [19507] = 34, [19508] = 32, [19509] = 32 } },
            { "Scarlet Commander Mograine", 2042, 3976, "42", { 7723, 7724, 7726, 10330, 251398, 251399, 251400, 251401, 251402, 252843, 252844, 252845, 252846, 252847, 252896, 252897, 252898, 252899, 254038, 254040, 254042, 254044, 254046, 254048 }, { [7723] = 37, [7724] = 20, [7726] = 43 } },
            { "High Inquisitor Whitemane", 2043, 3977, "42", { 7720, 7721, 7722, 251398, 251399, 251400, 251401, 251402, 252843, 252844, 252845, 252846, 252847, 252896, 252898, 252899, 254040, 254042, 254044, 254046, 254048 }, { [7720] = 37, [7721] = 19, [7722] = 37 } },
        },
        q = {
            { 1048, "Into The Scarlet Monastery", 42, 33, "Horde", "Varimathras, Undercity", "Varimathras", false, true, "Slay High Inquisitor Whitemane, Scarlet Commander Mograine, Herod, and Houndmaster Loksey.", { 6802, 6803, 10711 }, "50s" },
            { 6141, "Brother Anton", 39, 34, "Alliance", "Brother Crowley, Cathedral of Light, Stormwind", "Brother Anton, Nijel's Point, Desolace", false, true, "Speak with Brother Anton in Desolace.", {}, "" },
            { 1053, "In the Name of the Light", 40, 34, "Alliance", "Raleigh the Devout, Southshore", "Raleigh the Devout, Southshore", false, true, "Kill High Inquisitor Whitemane, Scarlet Commander Mograine, Herod, the Scarlet Champion and Houndmaster Loksey and then report back to Raleigh the Devout in Southshore.", { 6829, 6830, 6831, 11262 }, "Stormwind +200 • Alliance +50 • Darnassus +50 • Ironforge +50 • Gnomeregan Exiles +50", true, 1052, nil, { { 261, "Down the Scarlet Path", "Brother Anton, Desolace", 34, { 1443, 0.664, 0.078 } }, { 1052, "Down the Scarlet Path", "Brother Anton, Desolace", 34, { 1443, 0.664, 0.078 } }, { 1053, "In the Name of the Light", "Raleigh the Devout, Southshore", 34, nil, true } }, { 261, "Down the Scarlet Path", "Brother Anton, Desolace", 34, "Alliance", { 1443, 0.664, 0.078 } } },
            { 1113, "Hearts of Zeal", 33, 30, "Horde", "Master Apothecary Faranell, Undercity", "Master Apothecary Faranell, Undercity", false, true, "Master Apothecary Faranell in the Undercity wants 20 Hearts of Zeal.", {}, "", true, 1109, nil, { { 1109, "Going, Going, Guano!", "Master Apothecary Faranell, Apothecarium, Undercity", 30, { 1458, 0.48, 0.69 } }, { 1113, "Hearts of Zeal", "Master Apothecary Faranell, Undercity", 30, nil, true } }, { 1109, "Going, Going, Guano!", "Master Apothecary Faranell, Apothecarium, Undercity", 30, "Horde", { 1458, 0.48, 0.69 } } },
            { 79946, "A Brother In Need", 40, 35, "Alliance", "Katherine the Pure, Cathedral of Light, Stormwind", "Aeonas, rear chamber of the Cathedral, inside the dungeon", false, true, "Find Aeonas in the Scarlet Monastery.", {}, "", true, 79945, nil, { { 78088, "A Strange Artifact", "Strange Orb, top of the Tower of Althalaxx, Darkshore", nil, { 1439, 0.562, 0.264 } }, { 78089, "Advice From Stormwind", "Delgren the Purifier, Ashenvale", nil, { 1440, 0.262, 0.387 } }, { 78090, "A Second Opinion", "Katherine the Pure, Cathedral of Light, Stormwind", nil, { 1453, 0.485, 0.491 } }, { 78091, "Earning Your Salt", "Ursula Deline, Mage Quarter, Stormwind" }, { 78092, "It Must Be Destroyed", "Ursula Deline, Mage Quarter, Stormwind" }, { 78093, "Return to Delgren", "Shattered Orb, Demon Fall Canyon, Ashenvale", nil, { 1440, 0.89, 0.77 } }, { 96438, "Battle at the Mannoroc Coven", "Katherine the Pure, Cathedral of Light, Stormwind", 35, { 1453, 0.485, 0.491 } }, { 79939, "The Broken Hammer", "Broken Warhammer, Mannoroc Coven, Desolace", 35, { 1443, 0.527, 0.848 } }, { 79940, "A Lost Brother", "Katherine the Pure, Cathedral of Light, Stormwind", 35, { 1453, 0.485, 0.491 } }, { 79945, "Orders from the Grand Crusader", "Orders, looted from the assassin at Aeonas's hut, Wetlands coast", 35 }, { 79946, "A Brother In Need", "Katherine the Pure, Cathedral of Light, Stormwind", 35, nil, true } }, { 78088, "A Strange Artifact", "Strange Orb, top of the Tower of Althalaxx, Darkshore", nil, "Alliance", { 1439, 0.562, 0.264 } } },
            { 79963, "By The Light's Grace", 40, 35, "Alliance", "Aeonas, rear chamber of the Cathedral, inside the dungeon", "Aeonas, inside the dungeon", false, true, "Heal Aeonas (players report: to full health).", {}, "" },
            { 79970, "Aeonas the Vindicated", 40, 35, "Alliance", "Aeonas, inside the dungeon", "Aeonas, Cathedral of Light, Stormwind", true, true, "Meet Aeonas in the Cathedral of Light in Stormwind.", { 277236 }, "" },
        },
    },
    ["kroldok_stronghold"] = {
        e = { 2548, 0.375, 0.373, "Krol'dok Stronghold Entrance", "Northern Riverglades, on the hill above Sunnyglade: not the big fortress gates but the small cave just west of them" },
        b = {
            { "Slavecrusher Grox", 141217, 258966, "42", { 274996, 274997, 274995, 273101 } },
            { "Twilight Commander Zarmok", 141219, 258972, "43", { 275000, 274998, 274999 } },
            { "War Handler Ashka", 141443, 259281, "43", { 275001, 275002, 275003 } },
            { "Nar'gurk", 141215, 258964, "44", { 275004, 275005, 275006 } },
            { "Bossman Toof", 14424, 264773, "42", { 286430, 286429, 286428 } },
            { "Overlord Mugg", 141218, 258968, "45", { 275009, 275007, 275010, 275008 } },
            { "Kroog", 17273, 262716, "41", { 279863, 279857 }, nil, true },
        },
        q = {
            { 94968, "Eye of Mugg", 45, 40, "Horde", "Krom'rosh, Rog'mar, Riverglades", "Krom'rosh, Riverglades", false, true, "Infiltrate Krol'dok Stronghold and return to Krom'rosh with proof of their leader's demise.", { 279852, 279480, 279853 }, "1g 30s", true, 95278, "Requires the 9-step Horde Riverglades campaign ending with It Is Time, Brother...", { { 94483, "Show Them How It's Done", "Krom'rosh, Rog'mar, Riverglades", 36, { 2548, 0.5937, 0.456 } }, { 94672, "Encroaching Twilight", "Tran'gul, Rog'mar, Riverglades", 36, { 2548, 0.594, 0.44 } }, { 95428, "Clugfist's Decree", "Clugfist, Riverglades", 36, { 2548, 0.644, 0.148 } }, { 94744, "The Wayward Warrior", "Krom'rosh, Rog'mar, Riverglades", 38, { 2548, 0.594, 0.456 } }, { 94748, "Break Their Chains", "Da'grosh, Twilight's Shroud, Riverglades", 38, { 2548, 0.334, 0.38 } }, { 94745, "Carving a Path", "Da'grosh, Twilight's Shroud, Riverglades", 38, { 2548, 0.334, 0.38 } }, { 95432, "Rise Up!", "Crag'rog, Riverglades", 36, { 2548, 0.274, 0.37 } }, { 94768, "Bring Me His Head", "Da'grosh, Twilight's Shroud, Riverglades", 38, { 2548, 0.334, 0.38 } }, { 95278, "It Is Time, Brother...", "Da'grosh, Twilight's Shroud, Riverglades", 38, { 2548, 0.334, 0.38 } }, { 94968, "Eye of Mugg", "Krom'rosh, Rog'mar, Riverglades", 40, { 2548, 0.594, 0.455 }, true } }, { 94483, "Show Them How It's Done", "Krom'rosh, Rog'mar, Riverglades", 36, "Horde", { 2548, 0.5937, 0.456 } } },
            { 94972, "Tome of Twilight", 44, 39, "Horde", "Tran'gul, Rog'mar, Riverglades", "Tran'gul, Rog'mar, Riverglades", false, true, "Recover the Tome of Twilight from Krol'dok Stronghold.", { 279859, 279860 }, "", true, 95278, "Requires the 9-step Horde Riverglades campaign ending with It Is Time, Brother...", { { 94483, "Show Them How It's Done", "Krom'rosh, Rog'mar, Riverglades", 36, { 2548, 0.5937, 0.456 } }, { 94672, "Encroaching Twilight", "Tran'gul, Rog'mar, Riverglades", 36, { 2548, 0.594, 0.44 } }, { 95428, "Clugfist's Decree", "Clugfist, Riverglades", 36, { 2548, 0.644, 0.148 } }, { 94744, "The Wayward Warrior", "Krom'rosh, Rog'mar, Riverglades", 38, { 2548, 0.594, 0.456 } }, { 94748, "Break Their Chains", "Da'grosh, Twilight's Shroud, Riverglades", 38, { 2548, 0.334, 0.38 } }, { 94745, "Carving a Path", "Da'grosh, Twilight's Shroud, Riverglades", 38, { 2548, 0.334, 0.38 } }, { 95432, "Rise Up!", "Crag'rog, Riverglades", 36, { 2548, 0.274, 0.37 } }, { 94768, "Bring Me His Head", "Da'grosh, Twilight's Shroud, Riverglades", 38, { 2548, 0.334, 0.38 } }, { 95278, "It Is Time, Brother...", "Da'grosh, Twilight's Shroud, Riverglades", 38, { 2548, 0.334, 0.38 } }, { 94972, "Tome of Twilight", "Tran'gul, Rog'mar, Riverglades", 39, { 2548, 0.594, 0.44 }, true } }, { 94483, "Show Them How It's Done", "Krom'rosh, Rog'mar, Riverglades", 36, "Horde", { 2548, 0.5937, 0.456 } } },
            { 94975, "A Token of Vengeance", 42, 38, "Horde", "Da'grosh, Twilight's Shroud, Riverglades", "Da'grosh, Riverglades", false, true, "Collect 15 Cultist Ears from the Twilight's Hammer in Krol'dok Stronghold.", { 267090 }, "", true, 94768, "Requires completing Da'grosh's Twilight's Shroud questline through Bring Me His Head", { { 94483, "Show Them How It's Done", "Krom'rosh, Rog'mar, Riverglades", 36, { 2548, 0.5937, 0.456 } }, { 94672, "Encroaching Twilight", "Tran'gul, Rog'mar, Riverglades", 36, { 2548, 0.594, 0.44 } }, { 95428, "Clugfist's Decree", "Clugfist, Riverglades", 36, { 2548, 0.644, 0.148 } }, { 94744, "The Wayward Warrior", "Krom'rosh, Rog'mar, Riverglades", 38, { 2548, 0.594, 0.456 } }, { 94748, "Break Their Chains", "Da'grosh, Twilight's Shroud, Riverglades", 38, { 2548, 0.334, 0.38 } }, { 94745, "Carving a Path", "Da'grosh, Twilight's Shroud, Riverglades", 38, { 2548, 0.334, 0.38 } }, { 95432, "Rise Up!", "Crag'rog, Riverglades", 36, { 2548, 0.274, 0.37 } }, { 94768, "Bring Me His Head", "Da'grosh, Twilight's Shroud, Riverglades", 38, { 2548, 0.334, 0.38 } }, { 94975, "A Token of Vengeance", "Da'grosh, Twilight's Shroud, Riverglades", 38, { 2548, 0.334, 0.38 }, true } }, { 94483, "Show Them How It's Done", "Krom'rosh, Rog'mar, Riverglades", 36, "Horde", { 2548, 0.5937, 0.456 } } },
            { 94982, "Eye of Mugg", 45, 40, "Alliance", "Commander Demar Brant, Farholde Keep, Riverglades", "Commander Demar Brant, Riverglades", false, true, "Infiltrate Krol'dok Stronghold and return to Commander Brant with proof of their leader's demise.", { 279852, 279853, 279480 }, "1g 30s", true, 94891, "Requires the 6-step Farholde Keep campaign ending with News to Farholde", { { 94879, "Scraps of Knowledge", "Ashe Amberhall, Farholde Keep, Riverglades", 36, { 2548, 0.666, 0.81 } }, { 94886, "The Western Front", "Commander Demar Brant, Farholde Keep", 38, { 2548, 0.666, 0.81 } }, { 94888, "No Soldier Left Behind", "Sergeant Riftan, Twilight's Shroud", 38, { 2548, 0.306, 0.49 } }, { 94889, "Carving a Path", "Sergeant Riftan, Twilight's Shroud", 38, { 2548, 0.306, 0.49 } }, { 94890, "Bring Me His Head", "Sergeant Riftan, Twilight's Shroud", 38, { 2548, 0.306, 0.49 } }, { 94891, "News to Farholde", "Sergeant Riftan, Twilight's Shroud", 38, { 2548, 0.306, 0.49 } }, { 94982, "Eye of Mugg", "Commander Demar Brant, Farholde Keep", 40, { 2548, 0.666, 0.81 }, true } }, { 94879, "Scraps of Knowledge", "Ashe Amberhall, Farholde Keep, Riverglades", 36, "Alliance", { 2548, 0.666, 0.81 } } },
            { 94983, "Twilight Mementos", 42, 38, "Alliance", "Sergeant Riftan, Farholde Lookouts, Riverglades", "Sergeant Riftan, Riverglades", false, true, "Collect 8 Twilight Bangles from the Twilight's Hammer in Krol'dok Stronghold.", {}, "" },
            { 94984, "Tome of Twilight", 44, 39, "Alliance", "Ashe Amberhall, Farholde Keep, Riverglades", "Ashe Amberhall, Riverglades", false, true, "Kill Nar'gurk in Krol'dok Stronghold and recover any valuable information.", { 279854, 279855 }, "", true, 94907, "Requires Scraps of Knowledge, Curious Trinkets, and A Small Favor from Ashe Amberhall", { { 94879, "Scraps of Knowledge", "Ashe Amberhall, Farholde Keep, Riverglades", 36, { 2548, 0.666, 0.81 } }, { 94881, "Curious Trinkets", "Ashe Amberhall, Farholde Keep, Riverglades", 36, { 2548, 0.666, 0.81 } }, { 94907, "A Small Favor", "Ashe Amberhall, Farholde Keep, Riverglades", 36, { 2548, 0.666, 0.81 } }, { 94984, "Tome of Twilight", "Ashe Amberhall, Farholde Keep, Riverglades", 39, { 2548, 0.666, 0.81 }, true } }, { 94879, "Scraps of Knowledge", "Ashe Amberhall, Farholde Keep, Riverglades", 36, "Alliance", { 2548, 0.666, 0.81 } } },
            { 96771, "Vengeance of the Highborne", 45, 37, "Alliance", "Ranath Nightstride, Dalaran Inn, Alterac Mountains", "Ranath Nightstride, Dalaran", false, true, "Travel to Krol'dok Stronghold and slay Zalfan Moonshadow.", {}, "65s" },
            { 94981, "Key Ingredients", 41, 38, "Alliance", "Alphonse Dumas, Farholde Keep, Riverglades", "Alphonse Dumas, Riverglades", false, false, "Bring 4 Thick Leather and 12 Iron Bars to Alphonse Dumas for the Krol'dok Compound Key.", { 267089 }, "55s", true, 94980, "Requires turning in Krol'dok Moulding dropped by Tunk inside Krol'dok Stronghold", { { 94980, "Krol'dok Moulding", "Krol'dok Moulding, dropped by Tunk inside Krol'dok Stronghold", 38, nil, nil, nil, nil, true }, { 94981, "Key Ingredients", "Alphonse Dumas, Farholde Keep, Riverglades", 38, { 2548, 0.644, 0.82 }, true } } },
            { 94974, "Key Ingredients", 41, 38, "Horde", "Kreza Darkthorn, Rog'mar, Riverglades", "Kreza Darkthorn, Riverglades", false, false, "Bring 4 Thick Leather and 12 Iron Bars to Kreza Darkthorn for the Krol'dok Compound Key.", { 267089 }, "55s", true, 94973, "Requires turning in Krol'dok Moulding dropped by Tunk inside Krol'dok Stronghold", { { 94973, "Krol'dok Moulding", "Krol'dok Moulding, dropped by Tunk inside Krol'dok Stronghold", 38, nil, nil, nil, nil, true }, { 94974, "Key Ingredients", "Kreza Darkthorn, Rog'mar, Riverglades", 38, { 2548, 0.598, 0.46 }, true } } },
            { 94998, "Curios of Curiosity", 42, 38, "Alliance", "Ashe Amberhall, Farholde Keep, Riverglades (66.6, 81.0)", "Melanie Sable, Farholde Keep, Riverglades (66.2, 83.2)", false, true, "Bring the Satchel of Mementos to Melanie Sable.", { 279850 }, "55s • Brotherhood of the Horse +100", true, 94997, nil, { { 94877, "Saving Sunnyglade", "Demar Brant, Farholde Keep, Riverglades (66.6, 81.0)", 36, { 2548, 0.666, 0.81 } }, { 94886, "The Western Front", "Demar Brant, Farholde Keep, Riverglades (66.6, 81.0)", 38, { 2548, 0.666, 0.81 } }, { 94888, "No Soldier Left Behind", "Sergeant Riftan, Farholde Lookouts, Twilight's Shroud, Riverglades (30.6, 49.0)", 38, { 2548, 0.306, 0.49 } }, { 94889, "Carving a Path", "Sergeant Riftan, Farholde Lookouts, Twilight's Shroud, Riverglades (30.6, 49.0)", 38, { 2548, 0.306, 0.49 } }, { 94890, "Bring Me His Head", "Sergeant Riftan, Farholde Lookouts, Twilight's Shroud, Riverglades (30.6, 49.0)", 38, { 2548, 0.306, 0.49 } }, { 94983, "Twilight Mementos", "Sergeant Riftan, Farholde Lookouts, Twilight's Shroud, Riverglades (30.6, 49.0)", 38, { 2548, 0.306, 0.49 } }, { 94997, "Lingering Essence", "Sergeant Riftan, Farholde Lookouts, Twilight's Shroud, Riverglades (30.6, 49.0)", 38, { 2548, 0.306, 0.49 } }, { 94998, "Curios of Curiosity", "Ashe Amberhall, Farholde Keep, Riverglades (66.6, 81.0)", 38, nil, true } }, { 94877, "Saving Sunnyglade", "Demar Brant, Farholde Keep, Riverglades (66.6, 81.0)", 36, "Alliance", { 2548, 0.666, 0.81 } } },
        },
    },
    ["razorfen_downs"] = {
        e = { 1413, 0.5, 0.92, "Razorfen Downs Entrance", "Far south of the Barrens, at the border with Thousand Needles: through the thorny tunnel to the entrance" },
        b = {
            { "Tuten'kash", 7845, 7355, "40", { 10775, 10776, 10777, 251398, 254042, 254040, 251402, 254038, 254046, 252844, 252846, 251401, 252896, 252847, 252843, 254048, 252845, 251399, 251400 }, { [10775] = 32, [10776] = 34, [10777] = 30 } },
            { "Lady Falther'ess", 6124, 7356, "40", { 10762, 10763 }, { [10762] = 50, [10763] = 50 } },
            { "Plaguemaw the Rotting", 8055, 7357, "41", { 10760, 10766, 274380, 254042, 254038, 252845, 254044, 254040, 251398, 251401, 252844, 252897, 252896, 252847, 252899, 252843, 252898, 252846, 251399, 251400 }, { [10760] = 50, [10766] = 50 } },
            { "Mordresh Fire Eye", 7971, 7358, "41", { 10769, 10770, 10771, 254044, 254042, 252843, 251402, 254040, 252847, 254048, 252898, 252896, 254046, 252897, 252845, 251398, 251401, 251399, 254038, 252846, 251400 }, { [10769] = 33, [10770] = 33, [10771] = 33 } },
            { "Glutton", 7864, 8567, "41", { 10772, 10774, 274385, 251402, 252846, 254038, 252843, 252897, 252896, 252845, 254044, 252847, 254048, 252844, 254042, 254046, 252899, 251398, 251401, 251400 }, { [10772] = 50, [10774] = 48 } },
            { "Amnennar the Coldbringer", 7971, 7358, "42", { 10761, 10762, 10763, 10764, 10765, 274381, 252899, 252896, 251402, 254044, 254042, 252847, 252843, 252845, 251401, 251400, 254040, 252898, 252846, 252897, 251398 }, { [10761] = 8, [10762] = 39, [10763] = 37, [10764] = 8, [10765] = 8 } },
            { "Ragglesnout", 11382, 7354, "40", { 10758, 10767, 10768, 251399, 252897, 254038, 252899, 252843, 252898, 252845 }, nil, true },
        },
        q = {
            { 3523, "Scourge of the Downs", 37, 32, "Both", "Belnistrasz, inside Razorfen Downs", "Belnistrasz", true, true, "Aid Belnistrasz and hand the Oathstone back to him.", {}, "25s" },
            { 3525, "Extinguishing the Idol", 37, 32, "Both", "Belnistrasz, inside Razorfen Downs", "Belnistrasz's Brazier", true, true, "Escort Belnistrasz to the Quilboar idol and protect him during the ritual.", { 10710 }, "40s", true, 3523, "Requires Scourge of the Downs inside Razorfen Downs", { { 3523, "Scourge of the Downs", "Belnistrasz, inside Razorfen Downs", 32, nil, nil, nil, nil, true }, { 3525, "Extinguishing the Idol", "Belnistrasz, inside Razorfen Downs", 32, nil, true, nil, nil, true } } },
            { 3636, "Bring the Light", 42, 39, "Alliance", "Archbishop Benedictus, Stormwind", "Archbishop Benedictus, Stormwind", false, true, "Slay Amnennar the Coldbringer in Razorfen Downs.", { 10824, 270081, 10823 }, "Stormwind +150" },
            { 3341, "Bring the End", 42, 37, "Horde", "Andrew Brownell, Undercity", "Andrew Brownell, Undercity", false, true, "Slay Amnennar the Coldbringer and bring his skull to Andrew Brownell.", { 10824, 270081, 10823 }, "Undercity +150" },
            { 6626, "A Host of Evil", 35, 28, "Both", "Myriam Moonsinger, Razorfen Downs thorn maze, The Barrens", "Myriam Moonsinger, Razorfen Downs thorn maze, The Barrens", false, true, "Kill 8 Razorfen Battleguard, 8 Razorfen Thornweavers, and 8 Death's Head Cultists and return to Myriam Moonsinger near the entrance to Razorfen Downs.", {}, "75s" },
            { 6521, "An Unholy Alliance", 36, 28, "Horde", "Varimathras, Royal Quarter, Undercity", "Varimathras, Royal Quarter, Undercity", false, true, "Bring Ambassador Malcin's Head to Varimathras in the Undercity.", { 17039, 17042, 17043, 270054 }, "20s", true, 6522, nil, { { 6522, "An Unholy Alliance", "Small Scroll, dropped by Charlga Razorflank", 28, { 1413, 0.429, 0.902 }, true }, { 6521, "An Unholy Alliance", "Varimathras, Royal Quarter, Undercity", 28, nil, true } }, { 6522, "An Unholy Alliance", "Small Scroll, dropped by Charlga Razorflank", 28, "Horde", { 1413, 0.429, 0.902 } } },
            { 96773, "The Coldbringer's Eye", 41, 34, "Alliance", "Archmage Lan'dalock, at the Violet Hold entrance in Dalaran, Alterac Mountains (15.4, 73.8)", "Archmage Lan'dalock, at the Violet Hold entrance in Dalaran, Alterac Mountains (15.4, 73.8)", false, true, "Recover The Coldbringer's Eye from Razorfen Downs.", {}, "55s • Kirin Tor +300 • Stormwind +150" },
            { 97196, "The Coldbringer's Eye", 41, 34, "Horde", "Sutara Plainstalker, Skywatcher Plateau, Mulgore", "Sutara Plainstalker, Skywatcher Plateau, Mulgore", false, true, "Recover The Coldbringer's Eye from Razorfen Downs.", {}, "55s • Earthen Ring +300 • Thunder Bluff +150" },
        },
    },
    ["uldaman"] = {
        e = { 1418, 0.443, 0.12, "Uldaman Entrance", "Northern Badlands: through the excavation cave north of Angor Fortress to the stone door at the back" },
        b = {
            { "Revelosh", 5945, 6910, "40", { 9387, 9388, 9389, 9390 }, { [9387] = 23, [9388] = 21, [9389] = 23, [9390] = 21 } },
            { "Ironaya", 6089, 7228, "40", { 9407, 9408, 9409, 274484 }, { [9407] = 38, [9408] = 20, [9409] = 38 } },
            { "Obsidian Sentinel", 7023, 7023, "42", { 9413, 9414, 274430, 274428, 274425, 274485, 251400 }, { [9413] = 50, [9414] = 50 } },
            { "Ancient Stone Keeper", 10798, 7206, "44", { 9410, 9411, 274431 }, { [9410] = 48, [9411] = 47 } },
            { "Galgann Firehammer", 6059, 7291, "45", { 9412, 9419, 11310, 11311, 251402 }, { [11310] = 19, [11311] = 39, [9412] = 18, [9419] = 20 } },
            { "Grimlok", 11165, 4854, "45", { 9414, 9415, 9416 }, { [9414] = 29, [9415] = 39, [9416] = 19 } },
            { "Archaedas", 5988, 2748, "47", { 9413, 9418, 11118, 274432, 252868, 254100, 252871, 254096, 254106, 252870, 252919, 251404, 251405 }, { [11118] = 62, [9413] = 19, [9418] = 19 } },
            { "The Lost Dwarves", 5710, 6906, "41", { 9400, 9401, 9398, 9394, 9403, 9404, 9399, 251400, 252896 } },
        },
        q = {
            { 2198, "The Shattered Necklace", 41, 37, "Alliance", "Shattered Necklace, dropped inside Uldaman", "Talvash del Kissel, Ironforge", true, false, "Search for the original creator of the shattered necklace in Ironforge.", {}, "30s" },
            { 2278, "The Platinum Discs", 47, 40, "Both", "The Discs of Norgannon, inside Uldaman", "The Discs of Norgannon", true, true, "Speak with the stone watcher and activate the Discs of Norgannon.", {}, "60s" },
            { 2240, "The Hidden Chamber", 40, 35, "Alliance", "Baelog, inside Uldaman", "Prospector Stormpike, Ironforge", true, true, "Read Baelog's Journal and report to Prospector Stormpike.", { 9626, 9627 }, "35s" },
            { 2398, "The Lost Dwarves", 40, 35, "Alliance", "Prospector Stormpike, Hall of Explorers, Ironforge", "Baelog, Uldaman", false, true, "Find Baelog in Uldaman.", {}, "5s" },
            { 721, "A Sign of Hope", 35, 35, "Alliance", "Prospector Ryedol, Badlands", "Hammertoe Grez, Uldaman", false, true, "Find Hammertoe Grez in Uldaman.", {}, "" },
            { 722, "Amulet of Secrets", 40, 35, "Alliance", "Hammertoe Grez, Uldaman excavation (outside the instance)", "Hammertoe Grez, Uldaman excavation (outside the instance)", false, true, "Find Hammertoe's Amulet and return it to him in Uldaman.", {}, "", true, 721, nil, { { 720, "A Sign of Hope", "Crumpled Map", 35, { 1418, 0.53, 0.341 } }, { 721, "A Sign of Hope", "Prospector Ryedol, Badlands", 35, { 1418, 0.534, 0.432 } }, { 722, "Amulet of Secrets", "Hammertoe Grez, Uldaman excavation (outside the instance)", 35, nil, true } }, { 720, "A Sign of Hope", "Crumpled Map", 35, "Alliance", { 1418, 0.53, 0.341 } } },
            { 707, "Ironband Wants You!", 37, 30, "Alliance", "Prospector Stormpike, Hall of Explorers, Ironforge", "Prospector Ironband, Ironband's Excavation Site, Loch Modan", false, true, "Speak with Prospector Ironband at Ironband's Excavation Site in Loch Modan.", {}, "" },
            { 704, "Agmond's Fate", 38, 30, "Alliance", "Prospector Ironband, Loch Modan", "Prospector Ironband, Loch Modan", false, true, "Bring 4 Carved Stone Urns to Prospector Ironband in Loch Modan.", { 4980, 270059, 270060 }, "", true, 739, nil, { { 738, "Find Agmond", "Prospector Ironband, Loch Modan", 30, { 1432, 0.658, 0.654 } }, { 739, "Murdaloc", "Battered Dwarven Skeleton", 30, { 1418, 0.509, 0.624 } }, { 704, "Agmond's Fate", "Prospector Ironband, Loch Modan", 30, nil, true } }, { 738, "Find Agmond", "Prospector Ironband, Loch Modan", 30, "Alliance", { 1432, 0.658, 0.654 } } },
            { 17, "Uldaman Reagent Run", 42, 38, "Alliance", "Ghak Healtouch, Thelsamar, Loch Modan", "Ghak Healtouch, Thelsamar, Loch Modan", false, true, "Bring 12 Magenta Fungus Caps to Ghak Healtouch in Thelsamar.", { 250947 }, "55s", true, 2500, nil, { { 2500, "Badlands Reagent Run", "Ghak Healtouch, Loch Modan", 36, { 1432, 0.37, 0.492 } }, { 17, "Uldaman Reagent Run", "Ghak Healtouch, Thelsamar, Loch Modan", 38, nil, true } }, { 2500, "Badlands Reagent Run", "Ghak Healtouch, Loch Modan", 36, "Alliance", { 1432, 0.37, 0.492 } } },
            { 2202, "Uldaman Reagent Run", 42, 36, "Horde", "Jarkal Mossmeld, Kargath, Badlands", "Jarkal Mossmeld, Kargath, Badlands", false, true, "Bring 12 Magenta Fungus Caps to Jarkal Mossmeld in Kargath.", { 250947 }, "55s", true, 2258, nil, { { 2258, "Badlands Reagent Run", "Jarkal Mossmeld, Badlands", 36, { 1418, 0.024, 0.46 } }, { 2202, "Uldaman Reagent Run", "Jarkal Mossmeld, Kargath, Badlands", 36, nil, true } }, { 2258, "Badlands Reagent Run", "Jarkal Mossmeld, Badlands", 36, "Horde", { 1418, 0.024, 0.46 } } },
            { 709, "Solution to Doom", 40, 30, "Both", "Theldurin the Lost, Badlands", "Theldurin the Lost, Badlands", false, true, "Bring the Tablet of Ryun'eh to Theldurin the Lost.", { 4746, 270074, 270075 }, "" },
            { 2418, "Power Stones", 36, 30, "Both", "Rigglefuzz, Badlands", "Rigglefuzz, Badlands", false, true, "Bring 8 Dentrium Power Stones and 8 An'Alleum Power Stones to Rigglefuzz in the Badlands.", { 9522, 10358, 10359, 270055 }, "Booty Bay +150 • Bloodsail Buccaneers -750" },
            { 1360, "Reclaimed Treasures", 43, 33, "Alliance", "Krom Stoutarm, Ironforge", "Krom Stoutarm, Ironforge", false, true, "Get Krom Stoutarm's treasured possession from his chest in the North Common Hall of Uldaman, and bring it to him in Ironforge.", {}, "60s" },
            { 2342, "Reclaimed Treasures", 43, 33, "Horde", "Patrick Garrett, Undercity", "Patrick Garrett, Undercity", false, true, "Get Patrick Garrett's family treasure from their family chest in the South Common Hall of Uldaman, and bring it to him in the Undercity.", {}, "60s" },
            { 1139, "The Lost Tablets of Will", 45, 35, "Alliance", "Advisor Belgrum, Ironforge", "Advisor Belgrum, Ironforge", false, true, "Find the Tablet of Will, and return them to Advisor Belgrum in Ironforge.", { 6723, 270095 }, "1g 30s", true, 762, nil, { { 720, "A Sign of Hope", "Crumpled Map", 35, { 1418, 0.53, 0.341 } }, { 721, "A Sign of Hope", "Prospector Ryedol, Badlands", 35, { 1418, 0.534, 0.432 } }, { 722, "Amulet of Secrets", "Hammertoe Grez, Uldaman excavation (outside the instance)", 35, { 1418, 0.379, 0.106 } }, { 723, "Prospect of Faith", "Hammertoe Grez", 35 }, { 724, "Prospect of Faith", "Prospector Ryedol, Badlands", 35, { 1418, 0.534, 0.432 } }, { 725, "Passing Word of a Threat", "Historian Karnik, Ironforge", 35, { 1455, 0.764, 0.122 } }, { 726, "Passing Word of a Threat", "Advisor Belgrum, Ironforge", 35, { 1455, 0.764, 0.108 } }, { 762, "An Ambassador of Evil", "Historian Karnik, Ironforge", 35, { 1455, 0.764, 0.122 } }, { 1139, "The Lost Tablets of Will", "Advisor Belgrum, Ironforge", 35, nil, true } }, { 720, "A Sign of Hope", "Crumpled Map", 35, "Alliance", { 1418, 0.53, 0.341 } } },
            { 2200, "Back to Uldaman", 42, 37, "Alliance", "Talvash del Kissel, Ironforge", "Remains of a Paladin, Uldaman", false, true, "Search for clues as to the current disposition of Talvash's necklace within Uldaman. The slain paladin he mentioned was the person who has it last.", {}, "" },
            { 2201, "Find the Gems", 43, 37, "Alliance", "Remains of a Paladin, Uldaman", "Talvash del Kissel (Phial of Scrying)", false, true, "Find the ruby, sapphire, and topaz that are scattered throughout Uldaman. Once acquired, contact Talvash del Kissel remotely by using the Phial of Scrying he previously gave you.", {}, "", true, 2200, nil, { { 2198, "The Shattered Necklace", "Shattered Necklace (drops outside and in Uldaman)", 37, { 1418, 0.473, 0.12 } }, { 2199, "Lore for a Price", "Talvash del Kissel, Ironforge", 37, { 1455, 0.36, 0.04 } }, { 2200, "Back to Uldaman", "Talvash del Kissel, Ironforge", 37, { 1455, 0.36, 0.04 } }, { 2201, "Find the Gems", "Remains of a Paladin, Uldaman", 37, nil, true } }, { 2198, "The Shattered Necklace", "Shattered Necklace (drops outside and in Uldaman)", 37, "Alliance", { 1418, 0.473, 0.12 } } },
            { 2204, "Restoring the Necklace", 44, 37, "Alliance", "Talvash's Scrying Bowl, Uldaman", "Talvash del Kissel, Ironforge", false, true, "Obtain a power source from the most powerful construct you can find in Uldaman, and deliver it to Talvash del Kissel in Ironforge.", {}, "", true, 2201, nil, { { 2198, "The Shattered Necklace", "Shattered Necklace (drops outside and in Uldaman)", 37, { 1418, 0.473, 0.12 } }, { 2199, "Lore for a Price", "Talvash del Kissel, Ironforge", 37, { 1455, 0.36, 0.04 } }, { 2200, "Back to Uldaman", "Talvash del Kissel, Ironforge", 37, { 1455, 0.36, 0.04 } }, { 2201, "Find the Gems", "Remains of a Paladin, Uldaman", 37 }, { 2204, "Restoring the Necklace", "Talvash's Scrying Bowl, Uldaman", 37, nil, true } }, { 2198, "The Shattered Necklace", "Shattered Necklace (drops outside and in Uldaman)", 37, "Alliance", { 1418, 0.473, 0.12 } } },
            { 2361, "Restoring the Necklace", 44, 37, "Alliance", "Talvash del Kissel, Mystic Ward, Ironforge (36.0, 4.0)", "Talvash del Kissel, Mystic Ward, Ironforge (36.0, 4.0)", false, true, "Let Talvash del Kissel finish restoring the necklace, then take it from him.", { 7673 }, "Gnomeregan Exiles +200", true, 2204, nil, { { 2198, "The Shattered Necklace", "Shattered Necklace (drops outside and in Uldaman)", 37, { 1418, 0.473, 0.12 } }, { 2199, "Lore for a Price", "Talvash del Kissel, Ironforge", 37, { 1455, 0.36, 0.04 } }, { 2200, "Back to Uldaman", "Talvash del Kissel, Ironforge", 37, { 1455, 0.36, 0.04 } }, { 2201, "Find the Gems", "Remains of a Paladin, Uldaman", 37 }, { 2204, "Restoring the Necklace", "Talvash's Scrying Bowl, Uldaman", 37 }, { 2361, "Restoring the Necklace", "Talvash del Kissel, Mystic Ward, Ironforge (36.0, 4.0)", 37, nil, true } }, { 2198, "The Shattered Necklace", "Shattered Necklace (drops outside and in Uldaman)", 37, "Alliance", { 1418, 0.473, 0.12 } } },
            { 2283, "Necklace Recovery", 41, 37, "Horde", "Dran Droffers, Orgrimmar", "Dran Droffers, Orgrimmar", false, true, "Look for a valuable necklace within the Uldaman dig site and bring it back to Dran Droffers in Orgrimmar. The necklace may be damaged.", {}, "" },
            { 2284, "Necklace Recovery, Take 2", 41, 37, "Horde", "Dran Droffers, Orgrimmar", "Remains of a Paladin, Uldaman", false, true, "Find a clue as to the gems' whereabouts in the depths of Uldaman.", {}, "" },
            { 2339, "Find the Gems and Power Source", 44, 37, "Horde", "Jarkal Mossmeld, Kargath, Badlands", "Jarkal Mossmeld, Kargath, Badlands", false, true, "Recover all three gems and a power source for the necklace from Uldaman, and then bring them to Jarkal Mossmeld in Kargath. Jarkal believes a power source might be found on the strongest construct present in Uldaman.", {}, "", true, 2338, nil, { { 2283, "Necklace Recovery", "Dran Droffers, Orgrimmar", 37, { 1454, 0.594, 0.368 } }, { 2284, "Necklace Recovery, Take 2", "Dran Droffers, Orgrimmar", 37, { 1454, 0.594, 0.368 } }, { 2318, "Translating the Journal", "Remains of a Paladin", 37 }, { 2338, "Translating the Journal", "Jarkal Mossmeld, Badlands", 37, { 1418, 0.024, 0.46 } }, { 2339, "Find the Gems and Power Source", "Jarkal Mossmeld, Kargath, Badlands", 37, nil, true } }, { 2283, "Necklace Recovery", "Dran Droffers, Orgrimmar", 37, "Horde", { 1454, 0.594, 0.368 } } },
            { 2341, "Necklace Recovery, Take 3", 44, 37, "Horde", "Dran Droffers, The Drag, Orgrimmar (59.4, 36.8)", "Jarkal Mossmeld, Kargath, Badlands (2.6, 46.0)", false, true, "Visit Jarkal Mossmeld in Kargath to see if he was successful.", { 7888 }, "Darkspear Trolls +100", true, 2340, nil, { { 2283, "Necklace Recovery", "Dran Droffers, Orgrimmar", 37, { 1454, 0.594, 0.368 } }, { 2284, "Necklace Recovery, Take 2", "Dran Droffers, Orgrimmar", 37, { 1454, 0.594, 0.368 } }, { 2318, "Translating the Journal", "Remains of a Paladin", 37 }, { 2338, "Translating the Journal", "Jarkal Mossmeld, Badlands", 37, { 1418, 0.024, 0.46 } }, { 2339, "Find the Gems and Power Source", "Jarkal Mossmeld, Kargath, Badlands", 37, { 1418, 0.024, 0.46 } }, { 2340, "Deliver the Gems", "Jarkal Mossmeld, Kargath, Badlands (2.6, 46.0)", 37, { 1418, 0.026, 0.46 } }, { 2341, "Necklace Recovery, Take 3", "Dran Droffers, The Drag, Orgrimmar (59.4, 36.8)", 37, nil, true } }, { 2283, "Necklace Recovery", "Dran Droffers, Orgrimmar", 37, "Horde", { 1454, 0.594, 0.368 } } },
            { 2279, "The Platinum Discs", 47, 40, "Alliance", "The Discs of Norgannon, Uldaman", "High Explorer Magellas, Ironforge", false, true, "Take the miniature version of the Discs of Norgannon to the Explorers' League in Ironforge.", {}, "Ironforge +150", true, 2278, nil, { { 2278, "The Platinum Discs", "The Discs of Norgannon, Uldaman", 40 }, { 2279, "The Platinum Discs", "The Discs of Norgannon, Uldaman", 40, nil, true } }, { 2278, "The Platinum Discs", "The Discs of Norgannon, Uldaman", 40, "Alliance" } },
            { 2439, "The Platinum Discs", 47, 40, "Alliance", "High Explorer Magellas, Hall of Explorers, Ironforge (69.6, 18.6)", "Dinita Stonemantle, The Vault, Ironforge (33.8, 60.2)", false, true, "Take your reward voucher to Dinita Stonemantle in the Vault of Ironforge.", { 3928, 6149 }, "", true, 2279, nil, { { 2278, "The Platinum Discs", "The Discs of Norgannon, Uldaman", 40 }, { 2279, "The Platinum Discs", "The Discs of Norgannon, Uldaman", 40 }, { 2439, "The Platinum Discs", "High Explorer Magellas, Hall of Explorers, Ironforge (69.6, 18.6)", 40, nil, true } }, { 2278, "The Platinum Discs", "The Discs of Norgannon, Uldaman", 40, "Alliance" } },
            { 2280, "The Platinum Discs", 47, 40, "Horde", "The Discs of Norgannon, Uldaman", "Sage Truthseeker, Thunder Bluff", false, true, "Take the miniature version of the Discs of Norgannon to the one of the sages in Thunder Bluff.", {}, "Thunder Bluff +150", true, 2278, nil, { { 2278, "The Platinum Discs", "The Discs of Norgannon, Uldaman", 40 }, { 2280, "The Platinum Discs", "The Discs of Norgannon, Uldaman", 40, nil, true } }, { 2278, "The Platinum Discs", "The Discs of Norgannon, Uldaman", 40, "Horde" } },
            { 2440, "The Platinum Discs", 47, 40, "Horde", "Sage Truthseeker, Thunder Bluff (34.4, 47.2)", "Bena Winterhoof, Thunder Bluff (46.8, 33.4)", false, true, "Take the reward voucher to Bena Winterhoof in Thunder Bluff.", { 3928, 6149 }, "Thunder Bluff +10", true, 2280, nil, { { 2278, "The Platinum Discs", "The Discs of Norgannon, Uldaman", 40 }, { 2280, "The Platinum Discs", "The Discs of Norgannon, Uldaman", 40 }, { 2440, "The Platinum Discs", "Sage Truthseeker, Thunder Bluff (34.4, 47.2)", 40, nil, true } }, { 2278, "The Platinum Discs", "The Discs of Norgannon, Uldaman", 40, "Horde" } },
            { 1956, "Power in Uldaman", 40, 35, "Both", "Tabetha, Dustwallow Marsh", "Tabetha, Dustwallow Marsh", false, true, "Retrieve an Obsidian Power Source and bring it to Tabetha in Dustwallow Marsh.", {}, "", true, 1955, nil, { { 1954, "The Infernal Orb", "Tabetha, Dustwallow Marsh", 35, { 1445, 0.46, 0.57 } }, { 1955, "The Exorcism", "Tabetha, Dustwallow Marsh", 35, { 1445, 0.46, 0.57 } }, { 1956, "Power in Uldaman", "Tabetha, Dustwallow Marsh", 35, nil, true } }, { 1954, "The Infernal Orb", "Tabetha, Dustwallow Marsh", 35, "Both", { 1445, 0.46, 0.57 } } },
        },
    },
    ["alcaz_prison"] = {
        e = { 1445, 0.753, 0.141, "Alcaz Prison Entrance", "On Alcaz Island, off north-east Dustwallow Marsh: from the dock take the path up the hill to the prison building at the north end; the portal is in its cellar" },
        b = {
            { "Overseer Wrex", 7914, 255391, "50", { 276733, 276734, 276732 } },
            { "The Questioner", 140092, 256236, "51", { 276742, 276743, 276741, 274029 } },
            { "Tidemistress Ca'zass", 4973, 255997, "50", { 276736, 276737, 276735, 273883 } },
            { "Katerina the Cleaner", 2317, 257016, "52", { 276739, 276738, 276740 } },
            { "Blazeroar", 6374, 255702, "53", { 276744, 276745, 276746, 276890 } },
        },
        q = {
            { 96772, "The Dragon's Journal", 53, 46, "Alliance", "Archmage Lan'dalock, Violet Hold entrance, Dalaran", "Archmage Lan'dalock, Dalaran", false, true, "Recover Zarla's Journal from Blazeroar in the depths of Alcaz Prison.", {}, "80s • Kirin Tor +300" },
            { 95483, "Thrall Needs to Know", 53, 48, "Horde", "Commander Folkar, inside Alcaz Prison", "Thrall, Valley of Wisdom, Orgrimmar (32.0, 37.8)", false, true, "Bring word of Varian Wrynn's fate to Thrall in Orgrimmar.", { 279831, 279833, 279474 }, "", true, 96369, nil, { { 95283, "The Missing Kor'kron", "Eitrigg, Grommash Hold (Thrall's room), Orgrimmar", 48, { 1454, 0.344, 0.386 } }, { 95284, "The Elite of the Elite", "Nazeer Bloodpike, Brackenwall Village, Dustwallow Marsh", 48, { 1445, 0.352, 0.307 } }, { 95285, "Right Place, Wrong Time", "Sergeant Ulka, outside Alcaz Prison, Alcaz Island, Dustwallow Marsh (70.2, 18.8)", 48, { 1445, 0.702, 0.188 } }, { 95309, "No Orc Left Behind", "Sergeant Ulka, outside Alcaz Prison, Dustwallow Marsh (70.2, 18.8)", 48, { 1445, 0.702, 0.188 } }, { 95454, "The Honor of the Kor'kron", "Commander Folkar, inside Alcaz Prison", 48 }, { 96369, "Bad News for Folkar", "Perfumed Note, after Blazeroar, inside Alcaz Prison", 48 }, { 95483, "Thrall Needs to Know", "Commander Folkar, inside Alcaz Prison", 48, nil, true } }, { 95283, "The Missing Kor'kron", "Eitrigg, Grommash Hold (Thrall's room), Orgrimmar", 48, "Horde", { 1454, 0.344, 0.386 } } },
            { 96334, "Blood Red Bandanas", 50, 48, "Horde", "Sergeant Ulka, outside Alcaz Prison, Alcaz Island, Dustwallow Marsh (70.2, 18.8)", "Eitrigg, Grommash Hold, Orgrimmar", false, true, "Enter Alcaz Prison and collect 8 Blood Red Bandanas from the human guards there.", { 279448, 279473 }, "Orgrimmar +75", true, 95285, nil, { { 95283, "The Missing Kor'kron", "Eitrigg, Grommash Hold (Thrall's room), Orgrimmar", 48, { 1454, 0.344, 0.386 } }, { 95284, "The Elite of the Elite", "Nazeer Bloodpike, Brackenwall Village, Dustwallow Marsh", 48, { 1445, 0.352, 0.307 } }, { 95285, "Right Place, Wrong Time", "Sergeant Ulka, outside Alcaz Prison, Alcaz Island, Dustwallow Marsh (70.2, 18.8)", 48, { 1445, 0.702, 0.188 } }, { 96334, "Blood Red Bandanas", "Sergeant Ulka, outside Alcaz Prison, Alcaz Island, Dustwallow Marsh (70.2, 18.8)", 48, nil, true } }, { 95283, "The Missing Kor'kron", "Eitrigg, Grommash Hold (Thrall's room), Orgrimmar", 48, "Horde", { 1454, 0.344, 0.386 } } },
            { 96332, "A Little Payback", 53, 48, "Horde", "Sergeant Ulka, outside Alcaz Prison, Alcaz Island, Dustwallow Marsh (70.2, 18.8)", "Sergeant Ulka, outside Alcaz Prison, Alcaz Island, Dustwallow Marsh (70.2, 18.8)", false, true, "Enter the Alcaz Prison and slay 15 Strashaz Soldiers, 8 Strashaz Enchantresses, and bring the head of Tidemistress Ca'zass to Sergeant Ulka.", { 279824, 279826, 279829 }, "Orgrimmar +75", true, 95285, nil, { { 95283, "The Missing Kor'kron", "Eitrigg, Grommash Hold (Thrall's room), Orgrimmar", 48, { 1454, 0.344, 0.386 } }, { 95284, "The Elite of the Elite", "Nazeer Bloodpike, Brackenwall Village, Dustwallow Marsh", 48, { 1445, 0.352, 0.307 } }, { 95285, "Right Place, Wrong Time", "Sergeant Ulka, outside Alcaz Prison, Alcaz Island, Dustwallow Marsh (70.2, 18.8)", 48, { 1445, 0.702, 0.188 } }, { 96332, "A Little Payback", "Sergeant Ulka, outside Alcaz Prison, Alcaz Island, Dustwallow Marsh (70.2, 18.8)", 48, nil, true } }, { 95283, "The Missing Kor'kron", "Eitrigg, Grommash Hold (Thrall's room), Orgrimmar", 48, "Horde", { 1454, 0.344, 0.386 } } },
            { 95263, "Somber News", 53, 48, "Alliance", "Inside Alcaz Prison, once you learn what became of King Varian Wrynn", "Sully McCleary, outside Theramore across the bridge, Dustwallow Marsh (63.4, 42.4)", false, true, "Return to Sully McCleary in Dustwallow Marsh.", {}, "Stormwind +75", true, 95262, nil, { { 95194, "Our Man in Theramore", "Master Mathias Shaw, SI:7, Old Town, Stormwind City (78.3, 70.7)", 48, { 1453, 0.783, 0.707 } }, { 95196, "Watch Yer Back", "Sully McCleary, in the inn in Theramore, Dustwallow Marsh (66.2, 45.2)", 48, { 1445, 0.662, 0.452 } }, { 95198, "The Return of the King?", "Sully McCleary, outside Theramore across the bridge, Dustwallow Marsh (63.4, 42.4)", 48, { 1445, 0.634, 0.424 } }, { 95262, "The Secret Prison", "Sully McCleary, outside Theramore across the bridge, Dustwallow Marsh (63.4, 42.4)", 48, { 1445, 0.634, 0.424 } }, { 95263, "Somber News", "Inside Alcaz Prison, once you learn what became of King Varian Wrynn", 48, nil, true } }, { 95194, "Our Man in Theramore", "Master Mathias Shaw, SI:7, Old Town, Stormwind City (78.3, 70.7)", 48, "Alliance", { 1453, 0.783, 0.707 } } },
            { 96381, "A Bit of Wet Work", 53, 48, "Alliance", "Sully McCleary, outside Theramore across the bridge, Dustwallow Marsh (63.4, 42.4)", "Sully McCleary, outside Theramore across the bridge, Dustwallow Marsh (63.4, 42.4)", false, true, "Enter the Alcaz Prison and slay 15 Strashaz Soldiers, 8 Strashaz Enchantresses, and bring the head of Tidemistress Ca'zass to Sully McCleary.", { 279825, 279826, 279829 }, "Stormwind +100 • Ironforge +100", true, 95198, nil, { { 95194, "Our Man in Theramore", "Master Mathias Shaw, SI:7, Old Town, Stormwind City (78.3, 70.7)", 48, { 1453, 0.783, 0.707 } }, { 95196, "Watch Yer Back", "Sully McCleary, in the inn in Theramore, Dustwallow Marsh (66.2, 45.2)", 48, { 1445, 0.662, 0.452 } }, { 95198, "The Return of the King?", "Sully McCleary, outside Theramore across the bridge, Dustwallow Marsh (63.4, 42.4)", 48, { 1445, 0.634, 0.424 } }, { 96381, "A Bit of Wet Work", "Sully McCleary, outside Theramore across the bridge, Dustwallow Marsh (63.4, 42.4)", 48, nil, true } }, { 95194, "Our Man in Theramore", "Master Mathias Shaw, SI:7, Old Town, Stormwind City (78.3, 70.7)", 48, "Alliance", { 1453, 0.783, 0.707 } } },
            { 96337, "More Valuable Than Gold", 53, 48, "Both", "Mason Connery, inside Alcaz Prison, once you free him", "Mason Connery's treasure: a loose floorboard upstairs in the middle room of the Moonbrook inn, Westfall (43.4, 67.8)", false, true, "Use the note provided by Mason Connery to find his hidden treasure.", { 274041 }, "", true, 96335, nil, { { 96335, "The Man in the Iron Chains", "Mason Connery, the man in iron chains, inside Alcaz Prison", 48 }, { 96337, "More Valuable Than Gold", "Mason Connery, inside Alcaz Prison, once you free him", 48, nil, true } }, { 96335, "The Man in the Iron Chains", "Mason Connery, the man in iron chains, inside Alcaz Prison", 48, "Both" } },
            { 96377, "State Secrets", 53, 48, "Alliance", "Renzik \"The Shiv\", upstairs in SI:7, Old Town, Stormwind (78.3, 71.1)", "Renzik \"The Shiv\", upstairs in SI:7, Old Town, Stormwind (78.3, 71.1)", false, true, "Show the Document Box to Renzik \"The Shiv\".", { 279450 }, "1g 60s" },
            { 96376, "State Secrets", 53, 48, "Horde", "Nazgrel, Grommash Hold, Orgrimmar (32.3, 35.8)", "Nazgrel, Grommash Hold, Orgrimmar (32.3, 35.8)", false, true, "Show the Document Box to Nazgrel.", { 279450 }, "1g 60s • Orgrimmar +150" },
        },
    },
    ["zulfarrak"] = {
        e = { 1446, 0.387, 0.2, "Zul'Farrak Entrance", "North-west Tanaris, at the gate of the troll city" },
        b = {
            { "Antu'sul", 7353, 8127, "48", { 9379, 9639, 9640, 9641, 9484, 251407, 252920, 252869, 252868, 252870, 251403, 251405 }, { [9379] = 25, [9639] = 25, [9640] = 25, [9641] = 25 } },
            { "Theka the Martyr", 7272, 7272, "48", { 9445, 9446, 9447, 274641, 274639, 274638, 254098, 254096, 252920, 251403 }, { [9445] = 33, [9446] = 33, [9447] = 33 } },
            { "Witch Doctor Zum'rah", 6434, 7271, "48", { 18082, 18083, 274642, 252868, 252918, 252869, 251403, 252871, 254106, 252870, 251404, 251405 }, { [18082] = 50, [18083] = 50 } },
            { "Nekrum Gutchewer", 6690, 7796, "49", { 5616, 274644, 274645, 274643, 252871, 252868, 251400 }, { [5616] = 100 } },
            { "Shadowpriest Sezz'ziz", 6441, 7275, "49", { 9470, 9473, 9474, 9475, 9481, 254102, 251404, 254098, 252919, 252918, 251407, 251403 }, { [9470] = 20, [9473] = 20, [9474] = 20, [9475] = 20, [9481] = 20 } },
            { "Gahz'rilla", 7271, 7273, "50", { 9467, 9469, 274657, 254096, 252871, 254106, 254098, 252867, 252868, 252869 }, { [9467] = 50, [9469] = 50 } },
            { "Chief Ukorz Sandscalp", 6439, 7267, "50", { 9476, 9477, 9478, 9479, 11086, 254100, 254096, 254102, 251407, 254098, 252871, 252867, 254106, 251404, 251405 }, { [11086] = 20, [9476] = 20, [9477] = 20, [9478] = 20, [9479] = 20 } },
            { "Sergeant Bly", 6433, 7604, "45", { 274646, 274647, 274648, 8548, 252896, 251399, 251400, 251402 } },
            { "Hydromancer Velratha", 6685, 7795, "46", { 274653, 274651, 274652 } },
            { "Zerillis", 9293, 10082, "45", { 274658, 12470, 251400 }, nil, true },
            { "Sandarr Dunereaver", 9291, 10080, "45", { 274660, 274659 }, nil, true },
            { "Dustwraith", 9292, 10081, "45", { 12471, 12469, 251399 }, nil, true },
            { "Ruuzlu", 6687, 7797, "46", { 274654, 274655, 9511, 252919, 254100, 252869, 254102, 254096, 252870, 252918, 251407, 251405 } },
        },
        q = {
            { 2770, "Gahz'rilla", 50, 40, "Both", "Wizzle Brassbolts, Shimmering Flats, Thousand Needles", "Wizzle Brassbolts, Shimmering Flats", false, true, "Summon and defeat Gahz'rilla using the Mallet of Zul'Farrak and bring Gahz'rilla's Electrified Scale.", { 11122 }, "75s" },
            { 2846, "Tiara of the Deep", 46, 40, "Both", "Tabetha, Dustwallow Marsh", "Tabetha, Dustwallow Marsh", false, true, "Recover the Tiara of the Deep from Hydromancer Velratha in Zul'Farrak.", { 9527, 9531 }, "65s" },
            { 2768, "Divino-matic Rod", 47, 40, "Both", "Chief Engineer Bilgewhizzle, Gadgetzan, Tanaris", "Chief Engineer Bilgewhizzle, Gadgetzan", false, true, "Bring the Divino-matic Rod dropped by Sergeant Bly in Zul'Farrak to Chief Engineer Bilgewhizzle.", { 9533, 9534 }, "55s" },
            { 3527, "The Prophecy of Mosh'aru", 47, 40, "Both", "Yeh'kinya, Steamwheedle Port", "Yeh'kinya", false, true, "Obtain the First and Second Mosh'aru Tablets from Zul'Farrak.", {}, "65s", true, nil, "Requires Screecher Spirits in Feralas", { { 3520, "Screecher Spirits", "Yeh'kinya, Steamwheedle Port, Tanaris", nil, { 1446, 0.67, 0.224 } }, { 3527, "The Prophecy of Mosh'aru", "Yeh'kinya, Steamwheedle Port", nil, { 1446, 0.67, 0.224 }, true } }, { 3520, "Screecher Spirits", "Yeh'kinya, Steamwheedle Port, Tanaris", 40, "Both", { 1446, 0.67, 0.224 } } },
            { 2769, "The Brassbolts Brothers", 46, 40, "Alliance", "Klockmort Spannerspan, Tinker Town, Ironforge", "Wizzle Brassbolts, Mirage Raceway, Thousand Needles", false, true, "Speak with Wizzle Brassbolts in the Shimmering Flats.", {}, "" },
            { 2861, "Tabetha's Task", 46, 40, "Both", "Mage trainers (mages only)", "Tabetha, Dustwallow Marsh", false, true, "Speak with Tabetha in Dustwallow Marsh.", {}, "" },
            { 2864, "Tran'rek", 45, 40, "Both", "Krazek, Booty Bay, Stranglethorn Vale", "Tran'rek, Gadgetzan, Tanaris", false, true, "Speak with Tran'rek in Gadgetzan.", {}, "" },
            { 2865, "Scarab Shells", 45, 40, "Both", "Tran'rek, Gadgetzan, Tanaris", "Tran'rek, Gadgetzan, Tanaris", false, true, "Bring 5 Uncracked Scarab Shells to Tran'rek in Gadgetzan.", {}, "65s" },
            { 3042, "Troll Temper", 45, 40, "Both", "Trenton Lighthammer, Gadgetzan, Tanaris", "Trenton Lighthammer, Gadgetzan, Tanaris", false, true, "Bring 20 Vials of Troll Temper to Trenton Lighthammer in Gadgetzan.", {}, "1g 95s" },
            { 2991, "Nekrum's Medallion", 47, 40, "Alliance", "Thadius Grimshade, Blasted Lands", "Thadius Grimshade, Blasted Lands", false, true, "Bring Nekrum's Medallion to Thadius Grimshade in the Blasted Lands.", {}, "70s", true, 2990, nil, { { 2988, "Witherbark Cages", "Gryphon Master Talonaxe, The Hinterlands", 40, { 1425, 0.098, 0.444 } }, { 2989, "The Altar of Zul", "Gryphon Master Talonaxe, The Hinterlands", 40, { 1425, 0.098, 0.444 } }, { 2990, "Thadius Grimshade", "Gryphon Master Talonaxe, The Hinterlands", 40, { 1425, 0.098, 0.444 } }, { 2991, "Nekrum's Medallion", "Thadius Grimshade, Blasted Lands", 40, nil, true } }, { 2988, "Witherbark Cages", "Gryphon Master Talonaxe, The Hinterlands", 40, "Alliance", { 1425, 0.098, 0.444 } } },
            { 2936, "The Spider God", 45, 40, "Horde", "Master Gadrin, Sen'jin Village, Durotar", "Master Gadrin, Sen'jin Village, Durotar", false, true, "Read from the Tablet of Theka to learn the name of the Witherbark spider god, then return to Master Gadrin.", {}, "Darkspear Trolls +150", true, 2935, nil, { { 2933, "Venom Bottles", "Venom Bottle", 40, { 1425, 0.23, 0.578 } }, { 2934, "Undamaged Venom Sac", "Apothecary Lydon, Hillsbrad Foothills", 40, { 1424, 0.614, 0.192 } }, { 2935, "Consult Master Gadrin", "Apothecary Lydon, Hillsbrad Foothills", 40, { 1424, 0.614, 0.192 } }, { 2936, "The Spider God", "Master Gadrin, Sen'jin Village, Durotar", 40, nil, true } }, { 2933, "Venom Bottles", "Venom Bottle", 40, "Horde", { 1425, 0.23, 0.578 } } },
            { 82084, "A Lesson in Literacy", 45, 42, "Both", "Garion Wendell, Stormwind (Alliance) or Owen Thadd, Undercity (Horde)", "Garion Wendell, Stormwind (Alliance) or Owen Thadd, Undercity (Horde)", false, true, "Track down and collect the spellbook materials requested by the librarian.", { 221344 }, "" },
            { 80411, "The Talisman of Kazdor", 50, 45, "Both", "Fahrad, Ravenholdt Manor, Alterac Mountains", "Fahrad, Ravenholdt Manor, Alterac Mountains", false, true, "Find The Talisman of Kazdor inside of Zul'Farrak. Then, bring it to Fahrad at Ravenholdt Manor. You must complete the job alone.", {}, "1g 4s 12c", true, 80526, nil, { { 6681, "The Manor, Ravenholdt", "Elegant Letter, from a rogue trainer", 24 }, { 78261, "The Horn of Xelthos", "Dead Drop, Pyrewood Village, Silverpine Forest", 20, { 1421, 0.471, 0.711 } }, { 78307, "The Horn of Xelthos", "Dead Drop, Pyrewood Village, Silverpine Forest", 20, { 1421, 0.471, 0.711 } }, { 78676, "The Eye of Bhossca", "Dead Drop, Pyrewood Village, Silverpine Forest", 25, { 1421, 0.471, 0.711 } }, { 78699, "The Eye of Bhossca", "Dead Drop, Pyrewood Village, Silverpine Forest", 25, { 1421, 0.471, 0.711 } }, { 80526, "Fool Me Twice", "Fahrad, Ravenholdt Manor, Alterac Mountains", 45, { 1416, 0.845, 0.803 } }, { 80411, "The Talisman of Kazdor", "Fahrad, Ravenholdt Manor, Alterac Mountains", 45, nil, true } }, { 6681, "The Manor, Ravenholdt", "Elegant Letter, from a rogue trainer", 24, "Both" } },
            { 96770, "The Witch Doctor's Head", 46, 39, "Alliance", "Archmage Lan'dalock, Dalaran, Alterac Mountains", "Archmage Lan'dalock, Dalaran, Alterac Mountains", false, true, "Slay Witch Doctor Zum'rah and bring Zum'rah's Head to Archmage Lan'dalock in Dalaran.", {}, "1g 30s • Kirin Tor +300" },
            { 96775, "Zum'rah's Head", 46, 42, "Horde", "Mazu'kon, Skywatcher Plateau, Mulgore", "Mazu'kon, Skywatcher Plateau, Mulgore", false, true, "Slay Witch Doctor Zum'rah and bring Zum'rah's Head to Mazu'kon in Mulgore.", {}, "65s • Earthen Ring +300 • Darkspear Trolls +150" },
        },
    },
    ["maraudon"] = {
        e = { 1443, 0.291, 0.625, "Maraudon Entrance", "Western Desolace: through the Valley of Spears into the cave mouth below the Maraudon cliffs" },
        b = {
            { "Noxxion", 5489, 13280, "48", { 17744, 17745, 17746, 254100, 254096, 252918, 251405 }, { [17744] = 33, [17745] = 33, [17746] = 33 } },
            { "Razorlash", 12389, 12258, "48", { 17748, 17749, 17750, 17751, 252869, 254100, 254096, 252871, 251407 }, { [17748] = 25, [17749] = 25, [17750] = 25, [17751] = 25 } },
            { "Lord Vyletongue", 12334, 12236, "49", { 17752, 17754, 17755, 275864 }, { [17752] = 33, [17754] = 33, [17755] = 33 } },
            { "Celebras the Cursed", 12350, 12225, "49", { 17738, 17739, 17740, 251405, 254098, 252920, 252868 }, { [17738] = 33, [17739] = 33, [17740] = 33 } },
            { "Landslide", 12293, 12203, "50", { 17734, 17736, 17737, 17943, 252868, 252918, 254098, 252867, 254106, 252920, 252919, 251404 }, { [17734] = 25, [17736] = 25, [17737] = 25, [17943] = 25 } },
            { "Tinkerer Gizlock", 7125, 13601, "50", { 17717, 17718, 17719, 254098, 252867, 254106, 252920, 252868, 251404 }, { [17717] = 33, [17718] = 33, [17719] = 33 } },
            { "Princess Theradras", 12292, 12201, "51", { 17707, 17710, 17711, 17713, 17714, 17715, 17766, 17780, 254100, 252868, 252869, 251407, 251403 }, { [17707] = 12, [17710] = 12, [17711] = 12, [17713] = 12, [17714] = 12, [17715] = 12, [17766] = 12, [17780] = 12 } },
            { "Meshlok the Harvester", 9014, 12237, "48", { 17767, 17741, 17742, 251407 }, nil, true },
            { "Rotgrip", 13589, 13596, "50", { 17732, 17728, 17730, 252918, 254102, 254100, 252919 } },
        },
        q = {
            { 7044, "Legends of Maraudon", 49, 41, "Both", "Cavindra, outside Maraudon", "Celebras the Redeemed, inside Maraudon", false, true, "Retrieve the Celebrian Rod and Diamond from Lord Vyletongue and Noxxion.", { 17191 }, "70s" },
            { 7065, "Corruption of Earth and Seed", 51, 45, "Alliance", "Keeper Marandis, Nijel's Point, Desolace", "Keeper Marandis, Nijel's Point", false, true, "Slay Princess Theradras in Maraudon.", { 17705, 17743, 17753 }, "90s" },
            { 7064, "Corruption of Earth and Seed", 51, 45, "Horde", "Selendra, Shadowprey Village, Desolace", "Selendra, Shadowprey Village", false, true, "Slay Princess Theradras in Maraudon.", { 17705, 17743, 17753 }, "90s" },
            { 7067, "The Pariah's Instructions", 48, 39, "Both", "Centaur Pariah, southern Desolace", "Centaur Pariah, southern Desolace", false, true, "Read the Pariah's Instructions. Afterwards, obtain the Amulet of Union from Maraudon and return it to the Centaur Pariah in southern Desolace.", { 17774 }, "1g 40s" },
            { 7068, "Shadowshard Fragments", 42, 39, "Horde", "Uthel'nay, Orgrimmar", "Uthel'nay, Orgrimmar", false, true, "Collect 10 Shadowshard Fragments from Maraudon and return them to Uthel'nay in Orgrimmar.", { 17772, 17773 }, "Darkspear Trolls +150" },
            { 7070, "Shadowshard Fragments", 42, 39, "Alliance", "Archmage Tervosh, Theramore, Dustwallow Marsh", "Archmage Tervosh, Theramore, Dustwallow Marsh", false, true, "Collect 10 Shadowshard Fragments from Maraudon and return them to Archmage Tervosh in Theramore on the coast of Dustwallow Marsh.", { 17772, 17773 }, "" },
            { 7029, "Vyletongue Corruption", 47, 41, "Horde", "Vark Battlescar, Shadowprey Village, Desolace", "Vark Battlescar, Shadowprey Village, Desolace", false, true, "Fill the Coated Cerulean Vial at the orange crystal pool in Maraudon. Use the Filled Cerulean Vial on the Vylestem Vines to force the corrupted Noxxious Scion to emerge. Heal 8 plants by killing these Noxxious Scion, then return to Vark Battlescar in Shadowprey Village.", { 17768, 17778, 17770 }, "" },
            { 7041, "Vyletongue Corruption", 47, 41, "Alliance", "Talendria, Nijel's Point, Desolace", "Talendria, Nijel's Point, Desolace", false, true, "Fill the Coated Cerulean Vial at the orange crystal pool in Maraudon. Use the Filled Cerulean Vial on the Vylestem Vines to force the corrupted Noxxious Scion to emerge. Heal 8 plants by killing these Noxxious Scion, then return to Talendria in Nijel's Point.", { 17768, 17778, 17770 }, "" },
            { 7028, "Twisted Evils", 47, 41, "Both", "Willow, Desolace", "Willow, Desolace", false, true, "Collect 25 Theradric Crystal Carvings for Willow in Desolace.", { 17775, 17776, 17777, 17779 }, "" },
            { 7046, "The Scepter of Celebras", 49, 41, "Both", "Celebras the Redeemed, Maraudon", "Celebras the Redeemed, Maraudon", false, true, "Assist Celebras the Redeemed while he creates the Scepter of Celebras. Speak with him when the ritual is complete.", { 17191 }, "" },
            { 93404, "Rot and Regret", 49, 35, "Both", "Woodwyrd, Forlorn Gardens, Shen'dralas (69.9, 72.1)", "Woodwyrd, Forlorn Gardens, Shen'dralas (69.9, 72.1)", false, true, "Venture to Maraudon and recover a Vial of Earth Song Water, then use it to put out Woodwyrd's flame at the Forlorn Gardens.", { 272186, 272187 }, "", true, 93594, nil, { { 92914, "Strange Pylons", "Shen'dralar Pylon, Shen'dralas (43.6, 34.2)", 35, { 2652, 0.436, 0.342 } }, { 96010, "Fragments of the Pylons", "Mordent Evenshade, Evenshade's Overlook, Shen'dralas (35.0, 46.4)", 35, { 2652, 0.35, 0.464 } }, { 96018, "Powering the Pylons", "Mordent Evenshade, Evenshade's Overlook, Shen'dralas (35.0, 46.4)", 35, { 2652, 0.35, 0.464 } }, { 93016, "A Brief History Lesson", "Mordent Evenshade, Evenshade's Overlook, Shen'dralas (35.0, 46.4)", 35, { 2652, 0.35, 0.464 } }, { 93394, "Meeting the Magister", "Mordent Evenshade, Evenshade's Overlook, Shen'dralas (35.0, 46.4)", 35, { 2652, 0.35, 0.464 } }, { 93341, "Forlorn Gardens", "Mithera, by the Forlorn Gardens, Shen'dralas (52.8, 76.0)", 35, { 2652, 0.528, 0.76 } }, { 93594, "Word of the Woods", "Mithera, by the Forlorn Gardens, Shen'dralas (52.8, 76.0)", 35, { 2652, 0.528, 0.76 } }, { 93404, "Rot and Regret", "Woodwyrd, Forlorn Gardens, Shen'dralas (69.9, 72.1)", 35, nil, true } }, { 92914, "Strange Pylons", "Shen'dralar Pylon, Shen'dralas (43.6, 34.2)", 35, "Both", { 2652, 0.436, 0.342 } } },
            { 96776, "An'she's Radiance", 51, 43, "Horde", "Olana Brighthoof, Skywatcher Plateau, Mulgore", "Olana Brighthoof, Skywatcher Plateau, Mulgore", false, true, "Recover the crystal known as An'she's Radiance from Maraudon and return it to Olana Brighthoof in Mulgore.", {}, "75s" },
            { 7066, "Seed of Life", 51, 39, "Both", "Zaetar's Spirit, Maraudon", "Keeper Remulos, Moonglade", false, true, "Seek out Remulos in Moonglade and give him the Seed of Life.", {}, "1g 50s • Cenarion Circle +150" },
            { 81790, "Materials of Significance", 53, 45, "Alliance", "Gregory, near Bloodvenom Falls, Felwood (44.6, 52.0)", "Gregory, near Bloodvenom Falls, Felwood (44.6, 52.0)", false, true, "Use the hints in Gregory's Note to determine where to find the magical components needed for the ritual. You will need help from allies for this.", {}, "1g 67s 52c", true, 96476, nil, { { 78088, "A Strange Artifact", "Strange Orb, top of the Tower of Althalaxx, Darkshore", nil, { 1439, 0.562, 0.264 } }, { 78089, "Advice From Stormwind", "Delgren the Purifier, Ashenvale", nil, { 1440, 0.262, 0.387 } }, { 78090, "A Second Opinion", "Katherine the Pure, Cathedral of Light, Stormwind", nil, { 1453, 0.485, 0.491 } }, { 78091, "Earning Your Salt", "Ursula Deline, Mage Quarter, Stormwind" }, { 78092, "It Must Be Destroyed", "Ursula Deline, Mage Quarter, Stormwind" }, { 78093, "Return to Delgren", "Shattered Orb, Demon Fall Canyon, Ashenvale", nil, { 1440, 0.89, 0.77 } }, { 96438, "Battle at the Mannoroc Coven", "Katherine the Pure, Cathedral of Light, Stormwind", 35, { 1453, 0.485, 0.491 } }, { 79939, "The Broken Hammer", "Broken Warhammer, Mannoroc Coven, Desolace", 35, { 1443, 0.527, 0.848 } }, { 79940, "A Lost Brother", "Katherine the Pure, Cathedral of Light, Stormwind", 35, { 1453, 0.485, 0.491 } }, { 79945, "Orders from the Grand Crusader", "Orders, looted from the assassin at Aeonas's hut, Wetlands coast", 35 }, { 79946, "A Brother In Need", "Katherine the Pure, Cathedral of Light, Stormwind", 35, { 1453, 0.486, 0.492 } }, { 79963, "By The Light's Grace", "Aeonas, rear chamber of the Cathedral, Scarlet Monastery", 35 }, { 79970, "Aeonas the Vindicated", "Aeonas, rear chamber of the Cathedral, Scarlet Monastery", 35, nil, true }, { 81762, "Some Good News", "Aeonas the Vindicated, Cathedral of Light, Stormwind", 45, { 1453, 0.486, 0.492 } }, { 81764, "The Mysterious Merchant", "Katherine the Pure, Cathedral of Light, Stormwind", 45, { 1453, 0.486, 0.492 } }, { 81765, "Elrick, Paladin of the Silver Hand", "Elrick, Theramore Inn, Dustwallow Marsh (66.4, 45.4)", 45, { 1445, 0.664, 0.454 } }, { 81766, "The Bloody Missive", "Bloody Missive, found on the body of the \"paladin\"", 45 }, { 96476, "In Search of Aeonas", "Katherine the Pure, Cathedral of Light, Stormwind", 45, { 1453, 0.486, 0.492 } }, { 81790, "Materials of Significance", "Gregory, near Bloodvenom Falls, Felwood (44.6, 52.0)", 45, nil, true } }, { 78088, "A Strange Artifact", "Strange Orb, top of the Tower of Althalaxx, Darkshore", nil, "Alliance", { 1439, 0.562, 0.264 } } },
        },
    },
    ["sunken_temple"] = {
        e = { 1435, 0.695, 0.535, "Sunken Temple Entrance", "Swamp of Sorrows: dive into the Pool of Tears and follow the stairs down to the temple door" },
        b = {
            { "Atal'alarion", 7873, 8580, "53", { 10798, 10799, 10800 }, { [10798] = 33, [10799] = 33, [10800] = 33 } },
            { "Dreamscythe & Weaver", 7553, 5721, "54", { 10795, 10796, 10797, 12243, 12463, 12464, 12465, 12466 }, { [10795] = 12, [10796] = 12, [10797] = 12, [12243] = 12, [12463] = 12, [12464] = 12, [12465] = 12, [12466] = 12 } },
            { "Jammal'an the Prophet", 6708, 5710, "54", { 10806, 10807, 10808, 254102, 252919, 252918, 252869, 251405, 273119 }, { [10806] = 33, [10807] = 33, [10808] = 33 } },
            { "Ogom the Wretched", 6709, 5711, "53", { 10803, 10804, 10805 }, { [10803] = 34, [10804] = 32, [10805] = 33 } },
            { "Morphaz & Hazzas", 6375, 5720, "54", { 10795, 10796, 10797, 12243, 12463, 12464, 12465, 12466, 20019, 20022, 20025, 20085 }, { [10795] = 12, [10796] = 12, [10797] = 12, [12243] = 12, [12463] = 12, [12464] = 12, [12465] = 12, [12466] = 12 } },
            { "Shade of Eranikus", 7806, 5709, "55", { 10828, 10829, 10833, 10835, 10836, 10837, 10847, 254106, 252919, 251403, 10454 }, { [10828] = 14, [10829] = 14, [10833] = 14, [10835] = 14, [10836] = 14, [10837] = 14, [10847] = 14 } },
            { "Avatar of Hakkar", 8053, 8443, "55", { 10838, 10842, 10843, 10844, 10845, 10846, 12462, 252871, 10663 }, { [10838] = 17, [10842] = 17, [10843] = 17, [10844] = 17, [10845] = 17, [10846] = 17 } },
            { "Gasher", 6698, 5713, "51", { 10783, 10784, 10787, 10785, 10786, 10788 } },
            { "Hukku", 6702, 5715, "52", { 10783, 10784, 10787, 10785, 10786, 10788 } },
            { "Loro", 6700, 5714, "51", { 10783, 10784, 10787, 10785, 10786, 10788 } },
            { "Mijan", 6707, 5717, "52", { 10783, 10784, 10787, 10785, 10786, 10788 } },
            { "Zolo", 6699, 5712, "51", { 10783, 10784, 10787, 10785, 10786, 10788 } },
            { "Zul'Lor", 6701, 5716, "52", { 10783, 10784, 10787, 10785, 10786, 10788 } },
        },
        q = {
            { 3373, "The Essence of Eranikus", 55, 44, "Both", "Essence of Eranikus, dropped by Shade of Eranikus", "Essence Font, Sunken Temple", true, true, "Place the Essence of Eranikus into the Essence Font within the Temple of Atal'Hakkar.", { 10455 }, "85s" },
            { 1446, "Jammal'an the Prophet", 53, 38, "Both", "Atal'ai Exile, The Hinterlands", "Atal'ai Exile, The Hinterlands", false, true, "Slay Jammal'an the Prophet and bring his head to the Atal'ai Exile.", { 11123, 11124 }, "75s" },
            { 1475, "Into The Temple of Atal'Hakkar", 50, 38, "Alliance", "Brohann Caskbelly, Stormwind", "Brohann Caskbelly, Stormwind", false, true, "Gather 10 Atal'ai Tablets for Brohann Caskbelly in Stormwind.", { 1490 }, "", true, 1469, nil, { { 1448, "In Search of The Temple", "Brohann Caskbelly, Stormwind", 38, { 1453, 0.695, 0.404 } }, { 1449, "To The Hinterlands", "Brohann Caskbelly, Stormwind", 38, { 1453, 0.695, 0.404 } }, { 1450, "Gryphon Master Talonaxe", "Falstad Wildhammer, The Hinterlands", 38, { 1425, 0.118, 0.468 } }, { 1451, "Rhapsody Shindigger", "Gryphon Master Talonaxe, The Hinterlands", 38, { 1425, 0.098, 0.444 } }, { 1452, "Rhapsody's Kalimdor Kocktail", "Rhapsody Shindigger, The Hinterlands", 38, { 1425, 0.268, 0.484 } }, { 1469, "Rhapsody's Tale", "Rhapsody Shindigger, The Hinterlands", 38, { 1425, 0.268, 0.484 } }, { 1475, "Into The Temple of Atal'Hakkar", "Brohann Caskbelly, Stormwind", 38, nil, true } }, { 1448, "In Search of The Temple", "Brohann Caskbelly, Stormwind", 38, "Alliance", { 1453, 0.695, 0.404 } } },
            { 1445, "The Temple of Atal'Hakkar", 50, 38, "Horde", "Fel'Zerul, Stonard, Swamp of Sorrows", "Fel'Zerul, Stonard, Swamp of Sorrows", false, true, "Collect 20 Fetishes of Hakkar and bring them to Fel'Zerul in Stonard.", { 1490 }, "", true, 1444, nil, { { 1424, "Pool of Tears", "Fel'zerul, Swamp of Sorrows", 38, { 1435, 0.48, 0.55 } }, { 1429, "The Atal'ai Exile", "Fel'zerul, Swamp of Sorrows", 38, { 1435, 0.48, 0.55 } }, { 1444, "Return to Fel'Zerul", "Atal'ai Exile, The Hinterlands", 38, { 1425, 0.336, 0.752 } }, { 1445, "The Temple of Atal'Hakkar", "Fel'Zerul, Stonard, Swamp of Sorrows", 38, nil, true } }, { 1424, "Pool of Tears", "Fel'zerul, Swamp of Sorrows", 38, "Horde", { 1435, 0.48, 0.55 } } },
            { 3446, "Into the Depths", 51, 46, "Both", "Marvon Rivetseeker, Tanaris", "Altar of Hakkar, Sunken Temple", false, true, "Find the Altar of Hakkar in the Sunken Temple in Swamp of Sorrows.", {}, "", true, 3444, nil, { { 3445, "The Sunken Temple", "Angelas Moonbreeze, Feathermoon Stronghold, Feralas (31.8, 45.6)", 46, { 1444, 0.318, 0.456 } }, { 3444, "The Stone Circle", "Marvon Rivetseeker, Tanaris", 46, { 1446, 0.526, 0.458 } }, { 3446, "Into the Depths", "Marvon Rivetseeker, Tanaris", 46, nil, true } }, { 3445, "The Sunken Temple", "Angelas Moonbreeze, Feathermoon Stronghold, Feralas (31.8, 45.6)", 46, "Both", { 1444, 0.318, 0.456 } } },
            { 3447, "Secret of the Circle", 51, 46, "Both", "Marvon Rivetseeker, Tanaris", "Altar of Hakkar, Sunken Temple", false, true, "Travel into the Sunken Temple and discover the secret hidden in the circle of statues.", { 10773 }, "", true, 3444, nil, { { 3445, "The Sunken Temple", "Angelas Moonbreeze, Feathermoon Stronghold, Feralas (31.8, 45.6)", 46, { 1444, 0.318, 0.456 } }, { 3444, "The Stone Circle", "Marvon Rivetseeker, Tanaris", 46, { 1446, 0.526, 0.458 } }, { 3447, "Secret of the Circle", "Marvon Rivetseeker, Tanaris", 46, nil, true } }, { 3445, "The Sunken Temple", "Angelas Moonbreeze, Feathermoon Stronghold, Feralas (31.8, 45.6)", 46, "Both", { 1444, 0.318, 0.456 } } },
            { 3528, "The God Hakkar", 53, 40, "Both", "Yeh'kinya, Steamwheedle Port, Tanaris", "Yeh'kinya, Steamwheedle Port, Tanaris", false, true, "Bring the Filled Egg of Hakkar to Yeh'kinya in Tanaris.", { 10749, 10750, 10751, 270117 }, "2g 40s", true, 4787, nil, { { 3520, "Screecher Spirits", "Yeh'kinya, Tanaris", 40, { 1446, 0.67, 0.224 } }, { 3527, "The Prophecy of Mosh'aru", "Yeh'kinya, Steamwheedle Port, Tanaris", 40, { 1446, 0.67, 0.224 } }, { 4787, "The Ancient Egg", "Yeh'kinya, Tanaris", 40, { 1446, 0.67, 0.224 } }, { 3528, "The God Hakkar", "Yeh'kinya, Steamwheedle Port, Tanaris", 40, nil, true } }, { 3520, "Screecher Spirits", "Yeh'kinya, Tanaris", 40, "Both", { 1446, 0.67, 0.224 } } },
            { 4143, "Haze of Evil", 52, 47, "Alliance", "Gregan Brewspewer, Twin Colossals, Feralas", "Muigin, Marshal's Refuge, Un'Goro Crater", false, true, "Collect 5 samples of Atal'ai Haze, then return to Muigin in Un'Goro Crater.", {}, "75s", true, 4142, nil, { { 4141, "Muigin and Larion", "Muigin, Un'Goro Crater", 47, { 1449, 0.43, 0.094 } }, { 4142, "A Visit to Gregan", "Muigin, Un'Goro Crater", 47, { 1449, 0.43, 0.094 } }, { 4143, "Haze of Evil", "Gregan Brewspewer, Twin Colossals, Feralas", 47, nil, true } }, { 4141, "Muigin and Larion", "Muigin, Un'Goro Crater", 47, "Alliance", { 1449, 0.43, 0.094 } } },
            { 4146, "Zapper Fuel", 52, 47, "Horde", "Liv Rizzlefix, Ratchet, The Barrens", "Larion, Marshal's Refuge, Un'Goro Crater", false, true, "Deliver the Unloaded Zapper and 5 samples of Atal'ai Haze to Larion in Marshal's Refuge.", {}, "", true, 4147, nil, { { 4145, "Larion and Muigin", "Larion, Un'Goro Crater", 47, { 1449, 0.454, 0.086 } }, { 4147, "Marvon's Workshop", "Larion, Un'Goro Crater", 47, { 1449, 0.454, 0.086 } }, { 4146, "Zapper Fuel", "Liv Rizzlefix, Ratchet, The Barrens", 47, nil, true } }, { 4145, "Larion and Muigin", "Larion, Un'Goro Crater", 47, "Horde", { 1449, 0.454, 0.086 } } },
            { 9063, "Torwa Pathfinder", 52, 50, "Both", "Druid trainers", "Torwa Pathfinder, Un'Goro Crater", false, true, "Speak with Torwa Pathfinder in Un'Goro Crater.", {}, "" },
            { 9053, "A Better Ingredient", 52, 50, "Both", "Torwa Pathfinder, Un'Goro Crater", "Torwa Pathfinder, Un'Goro Crater", false, true, "Retrieve a Putrid Vine from the guardian at the bottom of the Sunken Temple and return to Torwa Pathfinder.", { 22274, 22272, 22458 }, "", true, 9051, nil, { { 9052, "Bloodpetal Poison", "Torwa Pathfinder, Un'Goro Crater", 50, { 1449, 0.716, 0.76 } }, { 9051, "Toxic Test", "Torwa Pathfinder, Un'Goro Crater", 50, { 1449, 0.716, 0.76 } }, { 9053, "A Better Ingredient", "Torwa Pathfinder, Un'Goro Crater", 50, nil, true } }, { 9052, "Bloodpetal Poison", "Torwa Pathfinder, Un'Goro Crater", 50, "Both", { 1449, 0.716, 0.76 } } },
            { 8151, "The Hunter's Charm", 52, 50, "Both", "Hunter trainers", "Ogtinc, Azshara", false, true, "Speak to Ogtinc in Azshara.", {}, "" },
            { 8232, "The Green Drake", 52, 50, "Both", "Ogtinc, Azshara", "Ogtinc, Azshara", false, true, "Bring the Tooth of Morphaz to Ogtinc in Azshara. Ogtinc resides atop the cliffs northeast the Ruins of Eldarath.", { 20083, 19991, 19992 }, "", true, 8231, nil, { { 8153, "Courser Antlers", "Ogtinc, Azshara", 50, { 1447, 0.424, 0.426 } }, { 8231, "Wavethrashing", "Ogtinc, Azshara", 50, { 1447, 0.424, 0.426 } }, { 8232, "The Green Drake", "Ogtinc, Azshara", 50, nil, true } }, { 8153, "Courser Antlers", "Ogtinc, Azshara", 50, "Both", { 1447, 0.424, 0.426 } } },
            { 8250, "Magecraft", 52, 50, "Both", "Mage trainers", "Sanath Lim-yo, Azshara", false, true, "Seek out Sanath Lim-yo and gain passage to see Archmage Xylem.", {}, "" },
            { 8253, "Destroy Morphaz", 52, 50, "Both", "Archmage Xylem, Azshara", "Archmage Xylem, Azshara", false, true, "Retrieve the Arcane Shard from Morphaz and return to Archmage Xylem.", { 20035, 20037, 20036 }, "1g 55s", true, 8252, nil, { { 8251, "Magic Dust", "Archmage Xylem, Azshara", 50, { 1447, 0.292, 0.402 } }, { 8252, "The Siren's Coral", "Archmage Xylem, Azshara", 50, { 1447, 0.292, 0.402 } }, { 8253, "Destroy Morphaz", "Archmage Xylem, Azshara", 50, nil, true } }, { 8251, "Magic Dust", "Archmage Xylem, Azshara", 50, "Both", { 1447, 0.292, 0.402 } } },
            { 8415, "Chillwind Point", 52, 50, "Alliance", "Lord Grayson Shadowbreaker, Cathedral of Light, Stormwind", "Commander Ashlam Valorfist, Chillwind Camp, Western Plaguelands", false, true, "Speak to Commander Ashlam Valorfist at Chillwind Point.", {}, "" },
            { 8418, "Forging the Mightstone", 52, 50, "Alliance", "Commander Ashlam Valorfist, Chillwind Camp, Western Plaguelands", "Commander Ashlam Valorfist, Chillwind Camp, Western Plaguelands", false, true, "Bring the voodoo feathers to Ashlam Valorfist.", { 20504, 20512, 20505, 20620 }, "1g 55s", true, 8416, nil, { { 8414, "Dispelling Evil", "Commander Ashlam Valorfist, Western Plaguelands", 50, { 1422, 0.428, 0.84 } }, { 8416, "Inert Scourgestones", "High Priest Thel'danis, Western Plaguelands", 50, { 1422, 0.518, 0.824 } }, { 8418, "Forging the Mightstone", "Commander Ashlam Valorfist, Chillwind Camp, Western Plaguelands", 50, nil, true } }, { 8414, "Dispelling Evil", "Commander Ashlam Valorfist, Western Plaguelands", 50, "Alliance", { 1422, 0.428, 0.84 } } },
            { 8254, "Cenarion Aid", 52, 50, "Both", "Priest trainers", "Ogtinc, Azshara", false, true, "Seek out Ogtinc in Azshara.", {}, "" },
            { 8257, "Blood of Morphaz", 52, 50, "Both", "Ogtinc, Azshara", "Greta Mosshoof, Emerald Sanctuary, Felwood", false, true, "Kill Morphaz in the sunken temple of Atal'Hakkar, and return his blood to Greta Mosshoof in Felwood. The entrance to the sunken temple can be found in the Swamp of Sorrows.", { 19990, 20082, 20006 }, "1g 55s", true, 8256, nil, { { 8255, "Of Coursers We Know", "Ogtinc, Azshara", 50, { 1447, 0.424, 0.426 } }, { 8256, "The Ichor of Undeath", "Ogtinc, Azshara", 50, { 1447, 0.424, 0.426 } }, { 8257, "Blood of Morphaz", "Ogtinc, Azshara", 50, nil, true } }, { 8255, "Of Coursers We Know", "Ogtinc, Azshara", 50, "Both", { 1447, 0.424, 0.426 } } },
            { 8233, "A Simple Request", 52, 50, "Both", "Rogue trainers", "Lord Jorach Ravenholdt, Ravenholdt Manor, Alterac Mountains", false, true, "Speak with Lord Jorach Ravenholdt in Ravenholdt Manor.", {}, "" },
            { 8236, "The Azure Key", 52, 50, "Both", "Archmage Xylem, Azshara", "Lord Jorach Ravenholdt, Ravenholdt Manor, Alterac Mountains", false, true, "Return the Azure Key to Lord Jorach Ravenholdt.", { 19984, 20255, 19982 }, "75s", true, 8235, nil, { { 8234, "Sealed Azure Bag", "Lord Jorach Ravenholdt, Alterac Mountains", 50, { 1416, 0.86, 0.79 } }, { 8235, "Encoded Fragments", "Archmage Xylem, Azshara", 50, { 1447, 0.292, 0.402 } }, { 8236, "The Azure Key", "Archmage Xylem, Azshara", 50, nil, true } }, { 8234, "Sealed Azure Bag", "Lord Jorach Ravenholdt, Alterac Mountains", 50, "Both", { 1416, 0.86, 0.79 } } },
            { 8413, "Da Voodoo", 52, 50, "Both", "Bath'rah the Windwatcher, Alterac Mountains", "Bath'rah the Windwatcher, Alterac Mountains", false, true, "Bring the voodoo feathers to Bath'rah the Windwatcher.", { 20369, 20503, 20556 }, "1g 55s", true, 8412, nil, { { 8410, "Elemental Mastery", "Beram Skychaser, Thunder Bluff", 50, { 1456, 0.222, 0.19 } }, { 8412, "Spirit Totem", "Bath'rah the Windwatcher, Alterac Mountains", 50, { 1416, 0.804, 0.668 } }, { 8413, "Da Voodoo", "Bath'rah the Windwatcher, Alterac Mountains", 50, nil, true } }, { 8410, "Elemental Mastery", "Beram Skychaser, Thunder Bluff", 50, "Both", { 1456, 0.222, 0.19 } } },
            { 8422, "Trolls of a Feather", 52, 50, "Both", "Impsy, Bloodvenom Falls, Felwood", "Impsy, Bloodvenom Falls, Felwood", false, true, "Bring a total of 6 Voodoo Feathers from the trolls in sunken temple.", { 20536, 20534, 20530 }, "1g 55s", true, 8421, nil, { { 8420, "Hot and Itchy", "Impsy, Felwood", 50, { 1448, 0.414, 0.448 } }, { 8419, "An Imp's Request", "Your class trainer", 50 }, { 8421, "The Wrong Stuff", "Impsy, Felwood", 50, { 1448, 0.414, 0.448 } }, { 8422, "Trolls of a Feather", "Impsy, Bloodvenom Falls, Felwood", 50, nil, true } }, { 8420, "Hot and Itchy", "Impsy, Felwood", 50, "Both", { 1448, 0.414, 0.448 } } },
            { 8417, "A Troubled Spirit", 52, 50, "Both", "Warrior trainers", "Fallen Hero of the Horde, Swamp of Sorrows", false, true, "Speak with the Fallen Hero of the Horde at the entrance to the Blasted Lands.", {}, "" },
            { 8425, "Voodoo Feathers", 52, 50, "Both", "Fallen Hero of the Horde, Swamp of Sorrows", "Fallen Hero of the Horde, Swamp of Sorrows", false, true, "Bring the Voodoo Feathers from the trolls in the Sunken Temple to the Fallen Hero of the Horde.", { 20521, 20130, 20517 }, "", true, 8424, nil, { { 8423, "Warrior Kinship", "Fallen Hero of the Horde, Swamp of Sorrows", 50, { 1435, 0.342, 0.66 } }, { 8424, "War on the Shadowsworn", "Fallen Hero of the Horde, Swamp of Sorrows", 50, { 1435, 0.342, 0.66 } }, { 8425, "Voodoo Feathers", "Fallen Hero of the Horde, Swamp of Sorrows", 50, nil, true } }, { 8423, "Warrior Kinship", "Fallen Hero of the Horde, Swamp of Sorrows", 50, "Both", { 1435, 0.342, 0.66 } } },
        },
    },
    ["blackrock_depths"] = {
        e = { 1427, 0.348, 0.84, "Blackrock Depths Entrance", "Blackrock Mountain, between Searing Gorge and the Burning Steppes: take the chain down from the Blackrock Spire ledge and follow the lower path to the Depths portal" },
        b = {
            { "High Interrogator Gerstahn", 8761, 9018, "52", { 11624, 11625, 11626, 22240 }, { [11624] = 25, [11625] = 25, [11626] = 25, [22240] = 25 } },
            { "Lord Roccor", 5781, 9025, "53", { 11631, 11632, 22234, 22397, 11630, 11813 }, { [11631] = 25, [11632] = 25, [22234] = 25, [22397] = 25 } },
            { "Houndmaster Grebmar", 9212, 9319, "54", { 11623, 11627, 11628, 11629 }, { [11623] = 25, [11627] = 25, [11628] = 25, [11629] = 25 } },
            { "Ring of Law", 3004, 9031, "54", { 22305, 22317, 22318, 22330, 11675, 11677, 11678, 11731 }, { [22305] = 25, [22317] = 25, [22318] = 25, [22330] = 25 } },
            { "Pyromancer Loregrain", 8762, 9024, "54", { 11747, 11748, 11749, 11750, 11207 }, { [11747] = 25, [11748] = 25, [11749] = 25, [11750] = 25 } },
            { "Lord Incendius", 1204, 9017, "55", { 11765, 11766, 11768, 11764, 11767 }, { [11765] = 33, [11766] = 33, [11768] = 33 } },
            { "Warder Stilgiss", 9089, 9041, "55", { 11782, 11783, 11784, 22241, 11755, 22242 }, { [11782] = 25, [11783] = 25, [11784] = 25, [22241] = 25 } },
            { "Fineous Darkvire", 8704, 9056, "55", { 11839, 11841, 11842, 22223 }, { [11839] = 25, [11841] = 25, [11842] = 25, [22223] = 25 } },
            { "Bael'Gar", 12162, 9016, "56", { 11802, 11803, 11807, 11805 }, { [11802] = 33, [11803] = 33, [11807] = 33 } },
            { "General Angerforge", 8759, 8983, "57", { 11810, 11816, 11817, 11820, 11821 }, { [11810] = 20, [11816] = 20, [11817] = 20, [11820] = 20, [11821] = 20 } },
            { "Golem Lord Argelmach", 8705, 8929, "57", { 11669, 11819, 11822, 11823, 273113, 273127 }, { [11669] = 25, [11819] = 25, [11822] = 25, [11823] = 25 } },
            { "Hurley Blackbreath", 8658, 9537, "56", { 11735, 18044, 22275, 18043 }, { [11735] = 33, [18044] = 33, [22275] = 33 } },
            { "Phalanx", 8177, 9502, "56", { 11743, 11744, 11745, 22212, 11746, 276879 }, { [11743] = 25, [11744] = 25, [11745] = 25, [22212] = 25 } },
            { "Ribbly Screwspigot", 9543, 9543, "56", { 11603, 11604, 11605, 11606, 11742, 2662, 2663, 11612 }, { [11603] = 25, [11604] = 25, [11605] = 25, [11606] = 25 } },
            { "Plugger Spazzring", 8652, 9499, "56", { 12791, 12793, 276877, 18653 }, { [12791] = 50, [12793] = 50 } },
            { "Ambassador Flamelash", 8329, 9156, "57", { 11808, 11809, 11812, 11814, 11832, 273122 }, { [11808] = 20, [11809] = 20, [11812] = 20, [11814] = 20, [11832] = 20 } },
            { "The Seven", 12162, 9938, "57", { 11925, 11926, 11927, 11928, 11929, 11933, 11935, 11920, 11921, 11922, 11923 }, { [11925] = 14, [11926] = 14, [11927] = 14, [11928] = 14, [11929] = 14, [11933] = 14, [11935] = 14 } },
            { "Magmus", 12162, 9938, "57", { 22208, 22395, 22400, 11935, 11746, 277129 }, { [22208] = 33, [22395] = 33, [22400] = 33 } },
            { "Emperor Dagran Thaurissan", 8705, 8929, "59", { 11684, 11815, 11924, 11928, 11930, 11931, 11932, 11933, 11934, 22204, 22207 }, { [11684] = 9, [11815] = 9, [11924] = 9, [11928] = 9, [11930] = 9, [11931] = 9, [11932] = 9, [11933] = 9, [11934] = 9, [22204] = 9, [22207] = 9 } },
            { "Princess Moira Bronzebeard", 8705, 8929, "58", { 12553, 12554, 12556, 12557 }, { [12553] = 25, [12554] = 25, [12556] = 25, [12557] = 25 } },
            { "Gorosh the Dervish", 8760, 9027, "56", { 11726, 22257, 22266, 22271 } },
            { "Grizzle", 7873, 9028, "54", { 11702, 11703, 11722, 22270, 277117, 11610 } },
            { "Eviscerator", 523, 9029, "54", { 11679, 11685, 11686, 11730 } },
            { "Ok'thor the Breaker", 11538, 9030, "53", { 11662, 11665, 11824, 11728 } },
            { "Hedrum the Creeper", 8271, 9032, "53", { 11633, 11634, 11635, 11729 } },
            { "Theldren", 15981, 16059, "60", { 22330, 22305, 22317, 22318 }, nil, true },
            { "Panzor the Invincible", 8270, 8923, "57", { 11787, 11786, 11785, 22245 }, nil, true },
        },
        q = {
            { 4322, "Jail Break!", 58, 50, "Alliance", "Marshal Windsor, inside Blackrock Depths", "Marshal Maxwell, Morgan's Vigil, Burning Steppes", true, true, "Help Marshal Windsor recover his gear and free his friends from the cells.", { 12061, 12062, 12065 }, "1g 80s", true, 4282, "Requires Dragonkin Menace chain, Abandoned Hope, A Crumpled Up Note, and A Shred of Hope", { { 4182, "Dragonkin Menace", "Helendis Riverhorn, Morgan's Vigil", 48, { 1428, 0.854, 0.688 } }, { 4183, "The True Masters", "Helendis Riverhorn, Morgan's Vigil", 48, { 1428, 0.854, 0.688 } }, { 4184, "The True Masters", "Magistrate Solomon, Lakeshire, Redridge", 48, { 1433, 0.298, 0.446 } }, { 4185, "The True Masters", "Highlord Bolvar Fordragon, Stormwind Keep", 48, { 1453, 0.774, 0.188 } }, { 4186, "The True Masters", "Highlord Bolvar Fordragon, Stormwind Keep", 48, { 1453, 0.774, 0.188 } }, { 4223, "The True Masters", "Magistrate Solomon, Lakeshire, Redridge", 48, { 1433, 0.298, 0.446 } }, { 4224, "The True Masters", "Marshal Maxwell, Morgan's Vigil", 48, { 1428, 0.846, 0.688 } }, { 4241, "Marshal Windsor", "Marshal Maxwell, Morgan's Vigil", 48, { 1428, 0.846, 0.688 } }, { 4242, "Abandoned Hope", "Marshal Windsor, inside Blackrock Depths", 48, nil, nil, nil, nil, true }, { 4264, "A Crumpled Up Note", "A Crumpled Up Note, dropped inside Blackrock Depths", 50, nil, nil, nil, nil, true }, { 4282, "A Shred of Hope", "Marshal Windsor, inside Blackrock Depths", 50, nil, nil, nil, nil, true }, { 4322, "Jail Break!", "Marshal Windsor, inside Blackrock Depths", 50, nil, true, nil, nil, true } }, { 4182, "Dragonkin Menace", "Helendis Riverhorn, Morgan's Vigil", 48, "Alliance", { 1428, 0.854, 0.688 } } },
            { 3982, "What Is Going On?", 54, 48, "Horde", "Commander Gor'shak, inside Blackrock Depths", "Commander Gor'shak", true, true, "Defend Commander Gor'shak from the Dark Iron attack.", {}, "75s", true, 3981, "Requires Disharmony of Flame and Commander Gor'shak from Kargath", { { 3906, "Disharmony of Flame", "Thunderheart, Kargath, Badlands", 48, { 1418, 0.034, 0.482 } }, { 3981, "Commander Gor'shak", "Galamav the Marksman, Kargath, Badlands", 48, { 1418, 0.058, 0.474 } }, { 3982, "What Is Going On?", "Commander Gor'shak, inside Blackrock Depths", 48, nil, true, nil, nil, true } }, { 3906, "Disharmony of Flame", "Thunderheart, Kargath, Badlands", 48, "Horde", { 1418, 0.034, 0.482 } } },
            { 4201, "The Love Potion", 54, 50, "Both", "Mistress Nagmara, inside Blackrock Depths", "Mistress Nagmara", true, true, "Bring 4 Gromsblood, 10 Giant Silver Veins and Nagmara's Filled Vial to Mistress Nagmara.", { 11962, 11866 }, "65s" },
            { 4083, "The Spectral Chalice", 55, 40, "Both", "Gloom'rel, inside Blackrock Depths", "Gloom'rel, inside Blackrock Depths", true, true, "Smelt Dark Iron at the Black Forge for the spectral blacksmith (requires Mining 230).", {}, "Smelt Dark Iron" },
            { 3802, "Dark Iron Legacy", 52, 48, "Both", "Franclorn Forgewright, Blackrock Mountain", "Franclorn Forgewright, Blackrock Mountain", false, true, "Slay Fineous Darkvire and recover the great hammer, Ironfel. Take Ironfel to the Shrine of Thaurissan and place it on the statue of Franclorn Forgewright.", { 11000 }, "", true, 3801, nil, { { 3801, "Dark Iron Legacy", "Franclorn Forgewright, Blackrock Mountain", 48 }, { 3802, "Dark Iron Legacy", "Franclorn Forgewright, Blackrock Mountain", 48, nil, true } }, { 3801, "Dark Iron Legacy", "Franclorn Forgewright, Blackrock Mountain", 48, "Both" } },
            { 4123, "The Heart of the Mountain", 55, 50, "Both", "Maxwort Uberglint, Burning Steppes", "Maxwort Uberglint, Burning Steppes", false, true, "Bring the Heart of the Mountain to Maxwort Uberglint in the Burning Steppes.", {}, "" },
            { 4324, "Yuka Screwspigot", 53, 48, "Both", "Yorba Screwspigot, Steamwheedle Port, Tanaris", "Yuka Screwspigot, Flame Crest, Burning Steppes", false, true, "Speak with Yuka Screwspigot in the Burning Steppes.", {}, "" },
            { 4136, "Ribbly Screwspigot", 53, 48, "Both", "Yuka Screwspigot, Flame Crest, Burning Steppes", "Yuka Screwspigot, Flame Crest, Burning Steppes", false, true, "Bring Ribbly's Head to Yuka Screwspigot in the Burning Steppes.", { 11865, 11963, 12049 }, "" },
            { 4128, "Ragnar Thunderbrew", 55, 50, "Alliance", "Enohar Thunderbrew, Nethergarde Keep, Blasted Lands", "Ragnar Thunderbrew, Kharanos, Dun Morogh", false, true, "Speak with Ragnar Thunderbrew.", {}, "" },
            { 4126, "Hurley Blackbreath", 55, 50, "Alliance", "Ragnar Thunderbrew, Kharanos, Dun Morogh", "Ragnar Thunderbrew, Kharanos, Dun Morogh", false, true, "Bring the Lost Thunderbrew Recipe to Ragnar Thunderbrew in Kharanos.", { 11964, 12000, 270123 }, "1g 65s" },
            { 4133, "Vivian Lagrave", 55, 50, "Horde", "Apothecary Zinge, The Apothecarium, Undercity", "Shadowmage Vivian Lagrave, Kargath, Badlands", false, true, "Speak with Shadowmage Vivian Lagrave in Kargath.", {}, "" },
            { 4134, "Lost Thunderbrew Recipe", 55, 50, "Horde", "Shadowmage Vivian Lagrave, Kargath, Badlands", "Shadowmage Vivian Lagrave, Kargath, Badlands", false, true, "Bring the Lost Thunderbrew Recipe to Vivian Lagrave in Kargath.", { 11964, 12000, 270123 }, "85s" },
            { 4263, "Incendius!", 56, 48, "Alliance", "Jalinda Sprig, Morgan's Vigil, Burning Steppes", "Jalinda Sprig, Morgan's Vigil, Burning Steppes", false, true, "Find Lord Incendius in Blackrock Depths and destroy him!", { 12113, 12114, 12112, 12115 }, "", true, 4262, nil, { { 4262, "Overmaster Pyron", "Jalinda Sprig, Burning Steppes", 48, { 1428, 0.854, 0.7 } }, { 4263, "Incendius!", "Jalinda Sprig, Morgan's Vigil, Burning Steppes", 48, nil, true } }, { 4262, "Overmaster Pyron", "Jalinda Sprig, Burning Steppes", 48, "Alliance", { 1428, 0.854, 0.7 } } },
            { 3907, "Disharmony of Fire", 56, 48, "Horde", "Thunderheart, Kargath, Badlands", "Thunderheart, Kargath, Badlands", false, true, "Enter Blackrock Depths and track down Lord Incendius. Slay him and return any source of information you may find to Thunderheart.", { 12113, 12114, 12112, 12115 }, "2g 55s", true, 3906, nil, { { 3906, "Disharmony of Flame", "Thunderheart, Badlands", 48, { 1418, 0.034, 0.482 } }, { 3907, "Disharmony of Fire", "Thunderheart, Kargath, Badlands", 48, nil, true } }, { 3906, "Disharmony of Flame", "Thunderheart, Badlands", 48, "Horde", { 1418, 0.034, 0.482 } } },
            { 7201, "The Last Element", 54, 48, "Horde", "Shadowmage Vivian Lagrave, Kargath, Badlands", "Shadowmage Vivian Lagrave, Kargath, Badlands", false, true, "Travel to Blackrock Depths and recover 10 Essence of the Elements. Your first inclination is to search the golems and golem makers. You remember Vivian Lagrave also muttering something about elementals.", { 12038, 270119 }, "2g 45s", true, 3906, nil, { { 3906, "Disharmony of Flame", "Thunderheart, Badlands", 48, { 1418, 0.034, 0.482 } }, { 7201, "The Last Element", "Shadowmage Vivian Lagrave, Kargath, Badlands", 48, nil, true } }, { 3906, "Disharmony of Flame", "Thunderheart, Badlands", 48, "Horde", { 1418, 0.034, 0.482 } } },
            { 4063, "The Rise of the Machines", 58, 52, "Horde", "Lotwil Veriatus, Badlands", "Lotwil Veriatus, Badlands", false, true, "Find and slay Golem Lord Argelmach. Return his head to Lotwil. You will also need to collect 10 Intact Elemental Cores from the Ragereaver Golems and Warbringer Constructs protecting Argelmach.", { 12109, 12110, 12108, 12111 }, "", true, 4062, nil, { { 4061, "The Rise of the Machines", "Hierophant Theodora Mulvadania, Badlands", 52, { 1418, 0.03, 0.478 } }, { 4062, "The Rise of the Machines", "Hierophant Theodora Mulvadania, Badlands", 52, { 1418, 0.03, 0.478 } }, { 4063, "The Rise of the Machines", "Lotwil Veriatus, Badlands", 52, nil, true } }, { 4061, "The Rise of the Machines", "Hierophant Theodora Mulvadania, Badlands", 52, "Horde", { 1418, 0.03, 0.478 } } },
            { 4081, "KILL ON SIGHT: Dark Iron Dwarves", 52, 48, "Horde", "Wanted Poster, Kargath, Badlands", "Warlord Goretooth, Kargath, Badlands", false, true, "Venture to Blackrock Depths and destroy the vile aggressors! Warlord Goretooth wants you to kill 15 Anvilrage Guardsmen, 10 Anvilrage Wardens and 5 Anvilrage Footmen. Return to him once your task is complete.", {}, "" },
            { 4082, "KILL ON SIGHT: High Ranking Dark Iron Officials", 54, 50, "Horde", "Wanted Poster, Kargath, Badlands", "Warlord Goretooth, Kargath, Badlands", false, true, "Venture to Blackrock Depths and destroy the vile aggressors! Warlord Goretooth wants you to kill 10 Anvilrage Medics, 10 Anvilrage Soldiers and 10 Anvilrage Officers. Return to him once your task is complete.", {}, "", true, 4081, nil, { { 4081, "KILL ON SIGHT: Dark Iron Dwarves", "Wanted poster, Kargath, Badlands", 48, { 1418, 0.038, 0.475 } }, { 4082, "KILL ON SIGHT: High Ranking Dark Iron Officials", "Wanted Poster, Kargath, Badlands", 50, nil, true } }, { 4081, "KILL ON SIGHT: Dark Iron Dwarves", "Wanted poster, Kargath, Badlands", 48, "Horde", { 1418, 0.038, 0.475 } } },
            { 4132, "Operation: Death to Angerforge", 58, 52, "Horde", "Warlord Goretooth, Kargath, Badlands", "Warlord Goretooth, Kargath, Badlands", false, true, "Travel to Blackrock Depths and slay General Angerforge! Return to Warlord Goretooth when the task is complete.", { 12059, 270126 }, "2g 65s • Orgrimmar +150", true, 4121, nil, { { 4081, "KILL ON SIGHT: Dark Iron Dwarves", "Wanted poster, Kargath, Badlands", 48, { 1418, 0.038, 0.475 } }, { 4082, "KILL ON SIGHT: High Ranking Dark Iron Officials", "Wanted poster, Kargath, Badlands", 50, { 1418, 0.04, 0.468 } }, { 4122, "Grark Lorkrub", "Lexlort, Badlands", 52, { 1418, 0.058, 0.474 } }, { 4121, "Precarious Predicament", "Grark Lorkrub, Burning Steppes", 52, { 1428, 0.4, 0.346 } }, { 4132, "Operation: Death to Angerforge", "Warlord Goretooth, Kargath, Badlands", 52, nil, true } }, { 4081, "KILL ON SIGHT: Dark Iron Dwarves", "Wanted poster, Kargath, Badlands", 48, "Horde", { 1418, 0.038, 0.475 } } },
            { 4024, "A Taste of Flame", 58, 52, "Both", "Cyrus Therepentous, Burning Steppes", "Cyrus Therepentous, Burning Steppes", false, true, "Travel to Blackrock Depths and slay Bael'Gar. Use the Altered Black Dragonflight Molt on Bael'Gar's remains to capture the Fiery Essence. Return the Encased Fiery Essence to Cyrus Therepentous.", { 12066, 12082, 12083 }, "2g 65s", true, 4022, nil, { { 3441, "Divine Retribution", "Velarok Windblade, Searing Gorge (39.0, 39.0)", 40, { 1427, 0.39, 0.39 } }, { 3442, "The Flawless Flame", "Velarok Windblade, Searing Gorge (39.0, 39.0)", 40, { 1427, 0.39, 0.39 } }, { 3443, "Forging the Shaft", "Velarok Windblade, Searing Gorge (39.0, 39.0)", 40, { 1427, 0.39, 0.39 } }, { 3452, "The Flame's Casing", "Velarok Windblade, Searing Gorge (39.0, 39.0)", 40, { 1427, 0.39, 0.39 } }, { 3453, "The Torch of Retribution", "Velarok Windblade, Searing Gorge (39.0, 39.0)", 40, { 1427, 0.39, 0.39 } }, { 3454, "The Torch of Retribution", "Velarok Windblade, Searing Gorge (39.0, 39.0)", 40, { 1427, 0.39, 0.39 } }, { 3462, "Squire Maltrake", "Velarok Windblade, Searing Gorge (39.0, 39.0)", 40, { 1427, 0.39, 0.39 } }, { 3463, "Set Them Ablaze!", "Squire Maltrake, Searing Gorge (39.0, 39.0)", 40, { 1427, 0.39, 0.39 } }, { 3481, "Trinkets...", "Hoard of the Black Dragonflight, Searing Gorge (39.0, 38.9)", 40, { 1427, 0.39, 0.389 } }, { 4022, "A Taste of Flame", "Cyrus Therepentous, Burning Steppes (94.8, 31.6)", 52, { 1428, 0.948, 0.316 } }, { 4024, "A Taste of Flame", "Cyrus Therepentous, Burning Steppes", 52, nil, true } }, { 3441, "Divine Retribution", "Velarok Windblade, Searing Gorge (39.0, 39.0)", 40, "Both", { 1427, 0.39, 0.39 } } },
            { 4362, "The Fate of the Kingdom", 59, 50, "Alliance", "King Magni Bronzebeard, Ironforge", "Princess Moira Bronzebeard, Blackrock Depths", false, true, "Return to Blackrock Depths and rescue Princess Moira Bronzebeard from the evil clutches of Emperor Dagran Thaurissan.", { 12548, 12543 }, "2g 65s", true, 4361, nil, { { 3702, "The Smoldering Ruins of Thaurissan", "Royal Historian Archesonus, Ironforge", 50, { 1455, 0.384, 0.554 } }, { 3701, "The Smoldering Ruins of Thaurissan", "Royal Historian Archesonus, Ironforge", 50, { 1455, 0.384, 0.554 } }, { 4341, "Kharan Mighthammer", "King Magni Bronzebeard, Ironforge", 50, { 1455, 0.394, 0.558 } }, { 4342, "Kharan's Tale", "Kharan Mighthammer", 50 }, { 4361, "The Bearer of Bad News", "Kharan Mighthammer", 50 }, { 4362, "The Fate of the Kingdom", "King Magni Bronzebeard, Ironforge", 50, nil, true } }, { 3702, "The Smoldering Ruins of Thaurissan", "Royal Historian Archesonus, Ironforge", 50, "Alliance", { 1455, 0.384, 0.554 } } },
            { 4003, "The Royal Rescue", 59, 48, "Horde", "Thrall, Grommash Hold, Orgrimmar", "Princess Moira Bronzebeard, Blackrock Depths", false, true, "Slay Emperor Dagran Thaurissan and free Princess Moira Bronzebeard from his evil spell.", { 12544, 12545 }, "2g 70s", true, 4002, nil, { { 3906, "Disharmony of Flame", "Thunderheart, Badlands", 48, { 1418, 0.034, 0.482 } }, { 3981, "Commander Gor'shak", "Galamav the Marksman, Badlands", 48, { 1418, 0.058, 0.474 } }, { 3982, "What Is Going On?", "Commander Gor'shak, Blackrock Depths", 48 }, { 4001, "What Is Going On?", "Commander Gor'shak", 48 }, { 4002, "The Eastern Kingdoms", "Thrall, Orgrimmar", 48, { 1454, 0.32, 0.378 } }, { 4003, "The Royal Rescue", "Thrall, Grommash Hold, Orgrimmar", 48, nil, true } }, { 3906, "Disharmony of Flame", "Thunderheart, Badlands", 48, "Horde", { 1418, 0.034, 0.482 } } },
            { 4286, "The Good Stuff", 56, 50, "Alliance", "Oralius, Morgan's Vigil, Burning Steppes", "Oralius, Morgan's Vigil, Burning Steppes", false, true, "Travel to Blackrock Depths and recover 20 Dark Iron Fanny Packs. Return to Oralius when you have completed this task. You assume that the Dark Iron dwarves inside Blackrock Depths carry these 'fanny pack' contraptions.", { 11883 }, "85s" },
            { 7848, "Attunement to the Core", 60, 55, "Both", "Lothos Riftwaker, Blackrock Mountain", "Lothos Riftwaker, Blackrock Mountain", false, true, "Venture to the Molten Core entry portal in Blackrock Depths and recover a Core Fragment. Return to Lothos Riftwaker in Blackrock Mountain when you have recovered the Core Fragment.", {}, "" },
            { 7604, "A Binding Contract", 60, 60, "Both", "Thorium Brotherhood Contract (from Lokhtos Darkbargainer with a Sulfuron Ingot)", "Lokhtos Darkbargainer, Grim Guzzler, Blackrock Depths", false, true, "Turn the Thorium Brotherhood Contract in to Lokhtos Darkbargainer if you would like to receive the plans for Sulfuron.", { 18592 }, "" },
            { 97197, "Fragment of the Firelands", 55, 49, "Horde", "Alaana Stormwalker, Skywatcher Plateau, Mulgore (33.4, 22.5)", "Alaana Stormwalker, Skywatcher Plateau, Mulgore (33.4, 22.5)", false, true, "Recover a Fragment of the Firelands from Magmus in Blackrock Depths for Alaana Stormwalker in Mulgore.", {}, "85s • Cenarion Circle +300" },
            { 82062, "Ever After", 56, 48, "Both", "Rugged Traveler, on a hidden ledge above the lava, Blackrock Depths", "Rugged Traveler, Blackrock Depths", false, true, "Speak with the Rugged Traveler.", { 221316, 216619, 221315 }, "85s • Faction capitals +300" },
            { 81790, "Materials of Significance", 53, 45, "Alliance", "Gregory, near Bloodvenom Falls, Felwood (44.6, 52.0)", "Gregory, near Bloodvenom Falls, Felwood (44.6, 52.0)", false, true, "Use the hints in Gregory's Note to determine where to find the magical components needed for the ritual. You will need help from allies for this.", {}, "1g 67s 52c", true, 96476, nil, { { 78088, "A Strange Artifact", "Strange Orb, top of the Tower of Althalaxx, Darkshore", nil, { 1439, 0.562, 0.264 } }, { 78089, "Advice From Stormwind", "Delgren the Purifier, Ashenvale", nil, { 1440, 0.262, 0.387 } }, { 78090, "A Second Opinion", "Katherine the Pure, Cathedral of Light, Stormwind", nil, { 1453, 0.485, 0.491 } }, { 78091, "Earning Your Salt", "Ursula Deline, Mage Quarter, Stormwind" }, { 78092, "It Must Be Destroyed", "Ursula Deline, Mage Quarter, Stormwind" }, { 78093, "Return to Delgren", "Shattered Orb, Demon Fall Canyon, Ashenvale", nil, { 1440, 0.89, 0.77 } }, { 96438, "Battle at the Mannoroc Coven", "Katherine the Pure, Cathedral of Light, Stormwind", 35, { 1453, 0.485, 0.491 } }, { 79939, "The Broken Hammer", "Broken Warhammer, Mannoroc Coven, Desolace", 35, { 1443, 0.527, 0.848 } }, { 79940, "A Lost Brother", "Katherine the Pure, Cathedral of Light, Stormwind", 35, { 1453, 0.485, 0.491 } }, { 79945, "Orders from the Grand Crusader", "Orders, looted from the assassin at Aeonas's hut, Wetlands coast", 35 }, { 79946, "A Brother In Need", "Katherine the Pure, Cathedral of Light, Stormwind", 35, { 1453, 0.486, 0.492 } }, { 79963, "By The Light's Grace", "Aeonas, rear chamber of the Cathedral, Scarlet Monastery", 35 }, { 79970, "Aeonas the Vindicated", "Aeonas, rear chamber of the Cathedral, Scarlet Monastery", 35, nil, true }, { 81762, "Some Good News", "Aeonas the Vindicated, Cathedral of Light, Stormwind", 45, { 1453, 0.486, 0.492 } }, { 81764, "The Mysterious Merchant", "Katherine the Pure, Cathedral of Light, Stormwind", 45, { 1453, 0.486, 0.492 } }, { 81765, "Elrick, Paladin of the Silver Hand", "Elrick, Theramore Inn, Dustwallow Marsh (66.4, 45.4)", 45, { 1445, 0.664, 0.454 } }, { 81766, "The Bloody Missive", "Bloody Missive, found on the body of the \"paladin\"", 45 }, { 96476, "In Search of Aeonas", "Katherine the Pure, Cathedral of Light, Stormwind", 45, { 1453, 0.486, 0.492 } }, { 81790, "Materials of Significance", "Gregory, near Bloodvenom Falls, Felwood (44.6, 52.0)", 45, nil, true } }, { 78088, "A Strange Artifact", "Strange Orb, top of the Tower of Althalaxx, Darkshore", nil, "Alliance", { 1439, 0.562, 0.264 } } },
        },
    },
    ["blackmaw_hold"] = {
        e = { 1447, 0.386, 0.332, "Blackmaw Hold Entrance", "Northern Azshara, at the old furbolg gate: follow the long tunnel into the mountain; the portal is at its far end, under Darkwhisper Gorge by the Winterspring border" },
        b = {
            { "Impaan the Imprisoner", 130432, 247206, "57", { 280057, 280056, 280058 } },
            { "Bonesnout the Unbroken", 130427, 247198, "58", { 280059, 280060, 280061 } },
            { "Moontouched Wanderer", 12235, 269104, "55", { 280080, 280079 }, nil, true },
            { "Gortek the Apprentice", 145808, 269111, "55", { 280077, 280078 }, nil, true },
            { "Withermaw", 140708, 247195, "58", { 280064, 280063, 280062 } },
            { "Elder Shaman Bloodmane", 130440, 247209, "59", { 280068, 280070, 280069 } },
            { "Blackmaw Behemoth", 130436, 247207, "59", { 280065, 280066, 280067 } },
            { "Unbound Spirit", 131644, 247231, "59", { 280071, 280072, 280073 } },
            { "Varrox Bleakhoof", 130447, 247234, "60", { 280074, 280076, 280075 } },
            { "Tunnelweb Matriarch", 2424, 250034, "55", { 280085, 280086 }, nil, true },
            { "Sabella No-Eyes", 6829, 269151, nil, { 280083, 280084 }, nil, true },
            { "Mopes", 130499, 247412, nil, { 280082, 280081 }, nil, true },
        },
        q = {
            { 92343, "Get to the Roots of It", 55, 45, "Horde", "Nara Wildmane, Elder Rise, Thunder Bluff", "Nara Wildmane, Thunder Bluff", false, true, "Collect 10 Nordrassil Root Caps in Blackmaw Hold.", {}, "Thunder Bluff +150", true, 92346, "Requires Beneath Nordrassil from Jediga at Valormok in Azshara", { { 92346, "Beneath Nordrassil", "Jediga, Valormok, Azshara", 45, { 1447, 0.225, 0.514 } }, { 92343, "Get to the Roots of It", "Nara Wildmane, Elder Rise, Thunder Bluff", 45, { 1456, 0.756, 0.31 }, true } }, { 92346, "Beneath Nordrassil", "Jediga, Valormok, Azshara", 45, "Horde", { 1447, 0.225, 0.514 } } },
            { 92344, "Get to the Roots of It", 55, 45, "Alliance", "Mathrengyl Bearwalker, Cenarion Enclave, Darnassus", "Mathrengyl Bearwalker, Darnassus", false, true, "Collect 10 Nordrassil Root Caps in Blackmaw Hold.", {}, "Darnassus +150", true, 92345, "Requires Beneath Nordrassil from Commander Truesong in Southern Azshara", { { 92345, "Beneath Nordrassil", "Commander Truesong, Southern Azshara", 45, { 1447, 0.1181, 0.7836 } }, { 92344, "Get to the Roots of It", "Mathrengyl Bearwalker, Cenarion Enclave, Darnassus", 45, { 1457, 0.354, 0.084 }, true } }, { 92345, "Beneath Nordrassil", "Commander Truesong, Southern Azshara", 45, "Alliance", { 1447, 0.1181, 0.7836 } } },
            { 97173, "Blackmaw Magic", 59, 52, "Alliance", "Archmage Timear, Dalaran, Alterac Mountains", "Archmage Timear, Dalaran", false, true, "Obtain a Blackmaw Ritual Totem from Elder Shaman Bloodmane in Blackmaw Hold.", {}, "90s • Kirin Tor +300" },
            { 97198, "Blackmaw Magic", 59, 52, "Horde", "Muln Earthfury, Mulgore", "Muln Earthfury, Mulgore", false, true, "Obtain a Blackmaw Ritual Totem from Elder Shaman Bloodmane in Blackmaw Hold.", {}, "90s • Earthen Ring +300" },
            { 92069, "Claws That Rend, Tusks that Gore", 58, 45, "Both", "Ogtinc, Azshara", "Ogtinc, Azshara", false, true, "Bring the Claws of the Great Bear (Withermaw) and the Tusks of the Unbroken (Bonesnout) to Ogtinc in Azshara.", { 260213, 260214, 260215 }, "Timbermaw Hold +150" },
            { 92070, "A Lost Memento", 55, 47, "Both", "Item start: Feathered Charm Necklace, looted in Blackmaw Hold", "Unele, Ursolan, Azshara (43.4, 17.4)", false, true, "Find the owner of the Feathered Charm Necklace.", { 279893 }, "" },
            { 97327, "Blackmaw Pouches", 60, 55, "Both", "Ekkal, Ruins of Eldarath, Azshara (42.0, 38.9)", "Ekkal, Ruins of Eldarath, Azshara (42.0, 38.9)", false, true, "Enter Blackmaw Hold and recover 5 Blackmaw Pouches for Ekkal at the Ruins of Eldarath in Azshara.", {}, "90s • Timbermaw Hold +150" },
            { 92066, "The Twin Bears", 55, 47, "Both", "Lorekeeper Nok, Ursolan, Azshara (41.4, 20.0)", "Lorekeeper Nok, Ursolan, Azshara (41.4, 20.0)", false, true, "Find the Totem of Ursoc and the Totem of Ursol inside Blackmaw Hold. Then, return them to Lorekeeper Nok at Ursolan.", { 279891, 279892 }, "Timbermaw Hold +150" },
            { 92065, "Blackmaw Reclamation", 60, 47, "Both", "Gatekeeper Rageroar, Ursolan, Azshara (42.4, 20.2)", "Gatekeeper Rageroar, Ursolan, Azshara (42.4, 20.2)", false, true, "Bring Varrox Bleakhoof's Head to Gatekeeper Rageroar at Ursolan.", { 260216, 260217, 260218, 260219 }, "Timbermaw Hold +150", true, 86814, nil, { { 86746, "The Legashi Threat", "Ekkal, Ruins of Eldarath, Azshara (42.0, 38.9)", 47, { 1447, 0.42, 0.389 } }, { 86752, "Report to Rageroar", "Ekkal, Ruins of Eldarath, Azshara (42.0, 38.9)", 47, { 1447, 0.42, 0.389 } }, { 86791, "Missing Blackmaw Scouts", "Gatekeeper Rageroar, Ursolan, Azshara (42.4, 20.2)", 47, { 1447, 0.424, 0.202 } }, { 86777, "Master Feardred", "Korsa, outside Legashi Stronghold, Azshara (62.9, 21.1)", 47, { 1447, 0.629, 0.211 } }, { 86792, "Thinning Their Forces", "Korsa, outside Legashi Stronghold, Azshara (62.9, 21.1)", 47, { 1447, 0.629, 0.211 } }, { 86796, "Later, Satyr", "Graal, caged in Legashi Stronghold, Azshara (65.9, 14.4)", 47, { 1447, 0.659, 0.144 } }, { 86797, "Return to Rageroar", "Korsa, outside Legashi Stronghold, Azshara (62.9, 21.1)", 47, { 1447, 0.629, 0.211 } }, { 86798, "Timbermaw Reinforcements", "Gatekeeper Rageroar, Ursolan, Azshara (42.4, 20.2)", 47, { 1447, 0.424, 0.202 } }, { 87346, "Chieftain Bloodmaw", "Gorn One Eye, Timbermaw Hold", 47, { 1448, 0.652, 0.026 } }, { 86814, "Blackmaw Counter-Offensive", "Gorn One Eye, Timbermaw Hold", 47, { 1448, 0.652, 0.026 } }, { 92065, "Blackmaw Reclamation", "Gatekeeper Rageroar, Ursolan, Azshara (42.4, 20.2)", 47, nil, true } }, { 86746, "The Legashi Threat", "Ekkal, Ruins of Eldarath, Azshara (42.0, 38.9)", 47, "Both", { 1447, 0.42, 0.389 } } },
            { 96246, "Blackmaw Pouches", 60, 55, "Both", "Ekkal, Ruins of Eldarath, Azshara (42.0, 38.9)", "Ekkal, Ruins of Eldarath, Azshara (42.0, 38.9)", false, true, "Enter Blackmaw Hold and recover 5 Blackmaw Pouches for Ekkal at the Ruins of Eldarath in Azshara.", {}, "Timbermaw Hold +100" },
            { 92067, "Feeding Time!", 55, 45, "Both", "Not known yet", "Not known yet", false, true, "Bring Fel-Tainted Flesh.", { 249900 }, "Regurgitated Seed Pod" },
            { 99187, "The Reliquary of Tyr", 58, 50, "Horde", "Knight of Mourning, Tirisfal Glades (17.6, 67.4)", "Knight of Mourning, Tirisfal Glades (17.6, 67.4)", false, true, "Travel to Blackmaw Hold in Kalimdor, and recover the Reliquary of Tyr.", { 286408 }, "", true, 93030, nil, { { 93030, "The Knight of Mourning", "Knight of Mourning, Tirisfal Glades (17.6, 67.4)", 50, { 1420, 0.176, 0.674 } }, { 99187, "The Reliquary of Tyr", "Knight of Mourning, Tirisfal Glades (17.6, 67.4)", 50, nil, true } }, { 93030, "The Knight of Mourning", "Knight of Mourning, Tirisfal Glades (17.6, 67.4)", 50, "Horde", { 1420, 0.176, 0.674 } } },
        },
    },
    ["dire_maul_east"] = {
        e = { 1444, 0.59, 0.45, "Dire Maul Entrance", "Central Feralas, inside the ruins of Eldre'Thalas: the East wing is reached through the Broken Commons and the gate on the east side" },
        b = {
            { "Pusillin", 14354, 14354, "57", { 18258, 18249, 18316, 18320, 18267 }, { [18249] = 81, [18258] = 19 } },
            { "Zevrim Thornhoof", 11335, 11490, "57", { 18306, 18308, 18313, 18319, 18323 }, { [18306] = 20, [18308] = 20, [18313] = 20, [18319] = 20, [18323] = 20 } },
            { "Hydrospawn", 5489, 13280, "57", { 18305, 18307, 18317, 18322, 18324, 7091 }, { [18305] = 20, [18307] = 20, [18317] = 20, [18322] = 20, [18324] = 20 } },
            { "Lethtendris", 14378, 14327, "57", { 18301, 18302, 18311, 18325, 18354 }, { [18301] = 25, [18302] = 25, [18311] = 25, [18325] = 25 } },
            { "Alzzin the Wildshaper", 14416, 11492, "58", { 18309, 18310, 18312, 18314, 18315, 18318, 18321, 18326, 18327, 18328 }, { [18309] = 10, [18310] = 10, [18312] = 10, [18314] = 10, [18315] = 10, [18318] = 10, [18321] = 10, [18326] = 10, [18327] = 10, [18328] = 10 } },
            { "Isalien", 16000, 16097, nil, { 22314, 22472, 22315, 22304, 22401, 22345, 21984, 22046 }, nil, true },
        },
        q = {
            { 7441, "Pusillin and the Elder Azj'Tordin", 58, 54, "Both", "Azj'Tordin, Lariss Pavilion, Feralas", "Azj'Tordin, Lariss Pavilion", false, true, "Chase Pusillin through Dire Maul East and recover Azj'Tordin's Book of Incantations.", { 18411, 18410 }, "1g 75s" },
            { 7488, "Lethtendris's Web", 57, 54, "Alliance", "Latronicus Moonspear, Feathermoon Stronghold, Feralas", "Latronicus Moonspear, Feathermoon Stronghold", false, true, "Slay Lethtendris and retrieve Lethtendris's Web.", { 18491 }, "1g 70s" },
            { 7489, "Lethtendris's Web", 57, 54, "Horde", "Talo Thornhoof, Camp Mojache, Feralas", "Talo Thornhoof, Camp Mojache", false, true, "Slay Lethtendris and retrieve Lethtendris's Web.", { 18491 }, "1g 70s" },
            { 7494, "Feathermoon Stronghold", 57, 54, "Alliance", "Crier Goodman, Stormwind (or Courier Hammerfall, Ironforge / Herald Moonstalker, Darnassus)", "Latronicus Moonspear, Feathermoon Stronghold, Feralas", false, true, "Speak with Latronicus Moonspear at the Feathermoon Stronghold in Feralas.", {}, "" },
            { 7492, "Camp Mojache", 57, 54, "Horde", "Harbinger Balthazad, Undercity (or Warcaller Gorlach, Orgrimmar / Bluff Runner Windstrider, Thunder Bluff)", "Talo Thornhoof, Camp Mojache, Feralas", false, true, "Speak with Talo Thornhoof at Camp Mojache in Feralas.", {}, "" },
            { 5526, "Shards of the Felvine", 60, 56, "Both", "Rabine Saturna, Nighthaven, Moonglade", "Rabine Saturna, Nighthaven, Moonglade", false, true, "Find the Felvine in Dire Maul and acquire a shard from it. Chances are you'll only be able to procure one with the demise of Alzzin the Wildshaper. Use the Reliquary of Purity to securely seal the shard inside, and return it to Rabine Saturna in Nighthaven, Moonglade.", { 18535, 18536 }, "", true, 5527, nil, { { 5527, "A Reliquary of Purity", "Rabine Saturna, Moonglade", 56, { 1450, 0.516, 0.444 } }, { 5526, "Shards of the Felvine", "Rabine Saturna, Nighthaven, Moonglade", 56, nil, true } }, { 5527, "A Reliquary of Purity", "Rabine Saturna, Moonglade", 56, "Both", { 1450, 0.516, 0.444 } } },
            { 7463, "Arcane Refreshment", 60, 60, "Both", "Lorekeeper Lydros, Dire Maul", "Lorekeeper Lydros, Dire Maul", false, true, "Travel to the Warpwood Quarter of Dire Maul and slay the water elemental, Hydrospawn. Return to Lorekeeper Lydros in the Athenaeum with the Hydrospawn Essence.", {}, "" },
        },
    },
    ["lower_blackrock_spire"] = {
        e = { 1427, 0.348, 0.84, "Lower Blackrock Spire Entrance", "Blackrock Mountain, between Searing Gorge and the Burning Steppes: climb to the upper ledge to the Blackrock Spire portal" },
        b = {
            { "Highlord Omokk", 11565, 9196, "58", { 13166, 13167, 13168, 13169, 13170, 16670, 12336 }, { [13166] = 18, [13167] = 18, [13168] = 18, [13169] = 18, [13170] = 18, [16670] = 11 } },
            { "Shadow Hunter Vosh'gajin", 9732, 9236, "58", { 12626, 12651, 12653, 13255, 13257, 16712, 12654 }, { [12626] = 16, [12651] = 16, [12653] = 16, [13255] = 16, [13257] = 16, [16712] = 18 } },
            { "War Master Voone", 9733, 9237, "59", { 12582, 13173, 13175, 13177, 13179, 16676, 22231, 12335 }, { [12582] = 14, [13173] = 14, [13175] = 14, [13177] = 14, [13179] = 14, [16676] = 18, [22231] = 14 } },
            { "Mother Smolderweb", 9929, 10596, "59", { 13183, 13213, 13244, 16715, 249521 }, { [13183] = 28, [13213] = 28, [13244] = 28, [16715] = 16 } },
            { "Urok Doomhowl", 11583, 10584, "60", { 13178, 13259, 22232, 13258, 13053 }, { [13178] = 33, [13259] = 33, [22232] = 33 } },
            { "Quartermaster Zigris", 9738, 9736, "59", { 13252, 13253, 16673, 16680, 16683, 16696, 16703, 16713, 16735, 16716, 12835, 273115 }, { [13252] = 50, [13253] = 50 } },
            { "Gizrul the Slavener", 9564, 10268, "59", { 13205, 13206, 13208, 16718 }, { [13205] = 27, [13206] = 27, [13208] = 27, [16718] = 18 } },
            { "Halycon", 9567, 10220, "58", { 13210, 13211, 13212, 22313 }, { [13210] = 25, [13211] = 25, [13212] = 25, [22313] = 25 } },
            { "Overlord Wyrmthalak", 8711, 9568, "60", { 13143, 13148, 13161, 13162, 13163, 16679, 22321, 12337, 13164 }, { [13143] = 14, [13148] = 14, [13161] = 14, [13162] = 14, [13163] = 14, [16679] = 17, [22321] = 14 } },
            { "Spirestone Butcher", 11574, 9219, "57", { 12608, 13286 }, nil, true },
            { "Spirestone Battle Lord", 11576, 9218, "58", { 13284, 13285 }, nil, true },
            { "Spirestone Lord Magus", 11578, 9217, "58", { 13283, 13282, 13261 }, nil, true },
            { "Mor Grayhoof", 15997, 16080, nil, { 22306, 22319, 22322, 22325, 22398 }, nil, true },
            { "Crystal Fang", 9755, 10376, "60", { 13185, 13184, 13218 }, nil, true },
            { "Bannok Grimaxe", 9668, 9596, "59", { 12634, 12637, 12621, 12838 }, nil, true },
            { "Burning Felguard", 5047, 10263, nil, { 13181, 13182 }, nil, true },
            { "Ghok Bashguud", 11809, 9718, "59", { 13203, 13204, 13198 }, nil, true },
        },
        q = {
            { 4742, "Seal of Ascension", 60, 57, "Both", "Scarshield Infiltrator, inside Blackrock Spire", "Scarshield Infiltrator", true, true, "Find the three gemstones of command from Omokk, Voone, and Wyrmthalak.", { 12344 }, "Key to UBRS" },
            { 4867, "Urok Doomhowl", 60, 55, "Both", "Warosh, inside Blackrock Spire", "Warosh", true, true, "Summon and slay Urok Doomhowl with Warosh's Mojo.", { 15867 }, "1g 50s" },
            { 5001, "Bijou's Belongings", 59, 55, "Alliance", "Bijou, inside Lower Blackrock Spire", "Bijou, inside Lower Blackrock Spire", true, true, "Recover Bijou's Belongings from Lower Blackrock Spire.", {}, "1g 20s" },
            { 4982, "Bijou's Belongings", 59, 55, "Horde", "Bijou, inside Lower Blackrock Spire", "Bijou, inside Lower Blackrock Spire", true, true, "Recover Bijou's Belongings from Lower Blackrock Spire.", { 15858, 15859 }, "1g 80s" },
            { 4866, "Mother's Milk", 60, 55, "Both", "Ragged John, Flame Crest, Burning Steppes", "Ragged John, Flame Crest, Burning Steppes", false, true, "Get poisoned by Mother Smolderweb in Lower Blackrock Spire and return to Ragged John while poisoned.", { 15873 }, "1g 50s" },
            { 4981, "Operative Bijou", 59, 55, "Horde", "Lexlort, Kargath, Badlands", "Bijou, inside Lower Blackrock Spire", false, true, "Travel to Blackrock Spire and find out what happened to Bijou.", {}, "" },
            { 5081, "Maxwell's Mission", 60, 55, "Alliance", "Marshal Maxwell, Morgan's Vigil, Burning Steppes", "Marshal Maxwell, Morgan's Vigil, Burning Steppes", false, true, "Travel to Blackrock Spire and destroy War Master Voone, Highlord Omokk, and Overlord Wyrmthalak. Return to Marshal Maxwell when the job is done.", { 13958, 13959, 13961, 13962, 13963 }, "", true, 5002, nil, { { 5001, "Bijou's Belongings", "Bijou, Lower Blackrock Spire", 55 }, { 5002, "Message to Maxwell", "Bijou", 55 }, { 5081, "Maxwell's Mission", "Marshal Maxwell, Morgan's Vigil, Burning Steppes", 55, nil, true } }, { 5001, "Bijou's Belongings", "Bijou, Lower Blackrock Spire", 55, "Alliance" } },
            { 4903, "Warlord's Command", 60, 55, "Horde", "Warlord Goretooth, Kargath, Badlands", "Warlord Goretooth, Kargath, Badlands", false, true, "Slay Highlord Omokk, War Master Voone, and Overlord Wyrmthalak. Recover Important Blackrock Documents. Return to Warlord Goretooth in Kargath when the mission has been accomplished.", { 13958, 13959, 13961, 13962, 13963 }, "", true, 98325, nil, { { 98325, "Blood and Thunder", "Warlord Goretooth, Kargath, Badlands (5.8, 47.4)", 55, { 1418, 0.058, 0.474 } }, { 4903, "Warlord's Command", "Warlord Goretooth, Kargath, Badlands", 55, nil, true } }, { 98325, "Blood and Thunder", "Warlord Goretooth, Kargath, Badlands (5.8, 47.4)", 55, "Horde", { 1418, 0.058, 0.474 } } },
            { 4701, "Put Her Down", 59, 55, "Alliance", "Helendis Riverhorn, Morgan's Vigil, Burning Steppes", "Helendis Riverhorn, Morgan's Vigil, Burning Steppes", false, true, "Travel to Blackrock Spire and destroy the source of the worg menace. As you left Helendis, he shouted a name: Halycon. It is what the orcs refer to in regards to the worg.", { 15824, 15825, 15827 }, "" },
            { 4724, "The Pack Mistress", 59, 55, "Horde", "Galamav the Marksman, Kargath, Badlands", "Galamav the Marksman, Kargath, Badlands", false, true, "Slay Halycon, pack mistress of the Bloodaxe worg.", { 15824, 15825, 15827 }, "" },
            { 4729, "Kibler's Exotic Pets", 59, 55, "Both", "Kibler, Flame Crest, Burning Steppes", "Kibler, Flame Crest, Burning Steppes", false, true, "Travel to Blackrock Spire and find Bloodaxe Worg Pups. Use the cage to carry the ferocious little beasts. Bring back a Caged Worg Pup to Kibler.", { 12264 }, "" },
            { 4862, "En-Ay-Es-Tee-Why", 59, 55, "Both", "Kibler, Flame Crest, Burning Steppes", "Kibler, Flame Crest, Burning Steppes", false, true, "Travel to Blackrock Spire and collect 15 Spire Spider Eggs for Kibler. By the sound of it, these eggs could be found near spiders.", { 12529 }, "" },
            { 5089, "General Drakkisath's Command", 60, 55, "Alliance", "General Drakkisath's Command (drops from Overlord Wyrmthalak)", "Marshal Maxwell, Morgan's Vigil, Burning Steppes", true, true, "Take General Drakkisath's Command to Marshal Maxwell in Burning Steppes.", {}, "" },
            { 4788, "The Final Tablets", 58, 40, "Both", "Prospector Ironboot, Steamwheedle Port, Tanaris", "Prospector Ironboot, Steamwheedle Port, Tanaris", false, true, "Bring the Fifth and Sixth Mosh'aru Tablets to Prospector Ironboot in Tanaris.", {}, "", true, 5065, nil, { { 3520, "Screecher Spirits", "Yeh'kinya, Tanaris", 40, { 1446, 0.67, 0.224 } }, { 3527, "The Prophecy of Mosh'aru", "Yeh'kinya, Steamwheedle Port, Tanaris", 40, { 1446, 0.67, 0.224 } }, { 4787, "The Ancient Egg", "Yeh'kinya, Tanaris", 40, { 1446, 0.67, 0.224 } }, { 3528, "The God Hakkar", "Yeh'kinya, Steamwheedle Port, Tanaris", 40, { 1446, 0.67, 0.224 } }, { 5065, "The Lost Tablets of Mosh'aru", "Prospector Ironboot, Tanaris", 40, { 1446, 0.668, 0.24 } }, { 4788, "The Final Tablets", "Prospector Ironboot, Steamwheedle Port, Tanaris", 40, nil, true } }, { 3520, "Screecher Spirits", "Yeh'kinya, Tanaris", 40, "Both", { 1446, 0.67, 0.224 } } },
        },
    },
    ["dire_maul_west"] = {
        e = { 1444, 0.59, 0.45, "Dire Maul Entrance", "Central Feralas, inside the ruins of Eldre'Thalas: the West wing door, opened with the Crescent Key" },
        b = {
            { "Tendris Warpwood", 14383, 11489, "58", { 18352, 18353, 18390, 18393, 273120 }, { [18352] = 25, [18353] = 25, [18390] = 25, [18393] = 25 } },
            { "Illyanna Ravenoak", 11270, 11488, "58", { 18347, 18349, 18383, 18386 }, { [18347] = 25, [18349] = 25, [18383] = 25, [18386] = 25 } },
            { "Magister Kalendris", 14384, 11487, "58", { 18350, 18351, 18371, 18374, 18397, 22309 }, { [18350] = 20, [18351] = 20, [18371] = 20, [18374] = 20, [18397] = 20 } },
            { "Immol'thar", 14173, 11496, "59", { 18370, 18372, 18377, 18379, 18381, 18384, 18385, 18389, 18391, 18394 }, { [18370] = 10, [18372] = 10, [18377] = 10, [18379] = 10, [18381] = 10, [18384] = 10, [18385] = 10, [18389] = 10, [18391] = 10, [18394] = 10 } },
            { "Prince Tortheldrin", 11256, 11486, "60", { 18373, 18375, 18376, 18378, 18380, 18382, 18388, 18392, 18395, 18396 }, { [18373] = 10, [18375] = 10, [18376] = 10, [18378] = 10, [18380] = 10, [18382] = 10, [18388] = 10, [18392] = 10, [18395] = 10, [18396] = 10 } },
            { "Tsu'zee", 11250, 11467, "59", { 18387, 18345, 18346 }, nil, true },
            { "Lord Hel'nurath", 14556, 14506, "62", { 18755, 18756, 18754, 18757 }, nil, true },
        },
        q = {
            { 7461, "The Madness Within", 60, 56, "Both", "Shen'dralar Ancient, inside Dire Maul West", "Shen'dralar Ancient", true, true, "Free Immol'thar and defeat Prince Tortheldrin.", { 18420, 18421, 18424 }, "2g 70s" },
            { 7481, "Elven Legends", 60, 54, "Horde", "Sage Korolusk, Camp Mojache, Feralas", "Sage Korolusk, Camp Mojache, Feralas", false, true, "Search Dire Maul for Kariel Winthalus. Report back to Sage Korolusk at Camp Mojache with whatever information that you may find.", {}, "1g 80s" },
            { 7482, "Elven Legends", 60, 54, "Alliance", "Scholar Runethorn, Feathermoon Stronghold, Feralas", "Scholar Runethorn, Feathermoon Stronghold, Feralas", false, true, "Search Dire Maul for Kariel Winthalus. Report back to Scholar Runethorn at Feathermoon with whatever information that you may find.", {}, "1g 80s" },
            { 5250, "Starfall", 56, 53, "Alliance", "Daryn Lightwind, Rut'theran Village, Teldrassil", "Wynd Nightchaser, Starfall Village, Winterspring", false, true, "Find Starfall in Winterspring and speak with Wynd Nightchaser.", {}, "" },
            { 5247, "Fragments of the Past", 57, 53, "Alliance", "Aurora Skycaller, Northpass Tower, Eastern Plaguelands", "Aurora Skycaller, Northpass Tower, Eastern Plaguelands", false, true, "Bring an Enchanted Thorium Bar, 5 Crystal Restore, and a Vial of Dire Water to Aurora Skycaller near the Northpass Tower in Eastern Plaguelands.", {}, "", true, 5246, nil, { { 5244, "The Ruins of Kel'Theril", "Wynd Nightchaser, Winterspring", 53, { 1452, 0.52, 0.302 } }, { 5245, "Troubled Spirits of Kel'Theril", "Jaron Stoneshaper, Winterspring", 53, { 1452, 0.52, 0.304 } }, { 5246, "Fragments of the Past", "Aurora Skycaller, Eastern Plaguelands", 53, { 1423, 0.475, 0.168 } }, { 5247, "Fragments of the Past", "Aurora Skycaller, Northpass Tower, Eastern Plaguelands", 53, nil, true } }, { 5244, "The Ruins of Kel'Theril", "Wynd Nightchaser, Winterspring", 53, "Alliance", { 1452, 0.52, 0.302 } } },
            { 7643, "Ancient Equine Spirit", 60, 60, "Alliance", "Lord Grayson Shadowbreaker, Cathedral of Light, Stormwind", "Ancient Equine Spirit, Dire Maul", false, true, "Acquire special horse feed used for feeding a spirit horse. Merideth Carlson in Southshore apparently is the source for such food. Travel to the Dire Maul dungeon in Feralas and slay Tendris Warpwood. Doing so will free the Ancient Equine Spirit. Feed it the special horse feed, thereby soothing the spirit. Finally, give it the Arcanite Barding so it may bless it.", {}, "", true, 7645, nil, { { 7637, "Emphasis on Sacrifice", "Lord Grayson Shadowbreaker, Stormwind", 60, { 1453, 0.484, 0.502 } }, { 7639, "To Show Due Judgment", "High Priest Rohan, Ironforge", 60, { 1455, 0.247, 0.082 } }, { 7640, "Exorcising Terrordale", "Lord Grayson Shadowbreaker, Stormwind", 60, { 1453, 0.484, 0.502 } }, { 7641, "The Work of Grimand Elmore", "Lord Grayson Shadowbreaker, Stormwind", 60, { 1453, 0.484, 0.502 } }, { 7642, "Collection of Goods", "Grimand Elmore, Stormwind", 60, { 1453, 0.597, 0.338 } }, { 7648, "Grimand's Finest Work", "Grimand Elmore, Stormwind", 60, { 1453, 0.597, 0.338 } }, { 7645, "Manna-Enriched Horse Feed", "Merideth Carlson, Hillsbrad Foothills", 60, { 1424, 0.52, 0.556 } }, { 7643, "Ancient Equine Spirit", "Lord Grayson Shadowbreaker, Cathedral of Light, Stormwind", 60, nil, true } }, { 7637, "Emphasis on Sacrifice", "Lord Grayson Shadowbreaker, Stormwind", 60, "Alliance", { 1453, 0.484, 0.502 } } },
            { 7703, "Unfinished Gordok Business", 60, 56, "Both", "Captain Kromcrush, Dire Maul", "Captain Kromcrush, Dire Maul", false, true, "Find the Gauntlet of Gordok Might and return it to Captain Kromcrush in Dire Maul. According to Kromcrush, the \"old timey story\" says that Tortheldrin - a \"creepy\" elf who called himself a prince - stole it from one of the Gordok kings.", { 18366, 18367, 18368, 18369 }, "" },
            { 7631, "Dreadsteed of Xoroth", 60, 60, "Both", "Mor'zul Bloodbringer, Altar of Storms, Burning Steppes", "Dreadsteed Spirit, Dire Maul", false, true, "Read Mor'zul's Instructions. Summon a Xorothian Dreadsteed, defeat it, then bind its spirit to you.", {}, "", true, 7630, nil, { { 7563, "Rage of Blood", "Mor'zul Bloodbringer, Burning Steppes", 60, { 1428, 0.126, 0.314 } }, { 7564, "Wildeyes", "Mor'zul Bloodbringer, Burning Steppes", 60, { 1428, 0.126, 0.314 } }, { 7623, "Lord Banehollow", "Gorzeeki Wildeyes, Burning Steppes", 60, { 1428, 0.124, 0.314 } }, { 7624, "Ulathek the Traitor", "Lord Banehollow, Felwood", 60, { 1448, 0.36, 0.444 } }, { 7625, "Xorothian Stardust", "Lord Banehollow, Felwood", 60, { 1448, 0.36, 0.444 } }, { 7626, "Bell of Dethmoora", "Mor'zul Bloodbringer, Burning Steppes", 60, { 1428, 0.126, 0.314 } }, { 7627, "Wheel of the Black March", "Mor'zul Bloodbringer, Burning Steppes", 60, { 1428, 0.126, 0.314 } }, { 7628, "Doomsday Candle", "Mor'zul Bloodbringer, Burning Steppes", 60, { 1428, 0.126, 0.314 } }, { 7629, "Imp Delivery", "Gorzeeki Wildeyes, Altar of Storms, Burning Steppes", 60, { 1428, 0.124, 0.314 } }, { 7630, "Arcanite", "Gorzeeki Wildeyes, Burning Steppes", 60, { 1428, 0.124, 0.314 } }, { 7631, "Dreadsteed of Xoroth", "Mor'zul Bloodbringer, Altar of Storms, Burning Steppes", 60, nil, true } }, { 7563, "Rage of Blood", "Mor'zul Bloodbringer, Burning Steppes", 60, "Both", { 1428, 0.126, 0.314 } } },
        },
    },
    ["dire_maul_north"] = {
        e = { 1444, 0.59, 0.45, "Dire Maul Entrance", "Central Feralas, inside the ruins of Eldre'Thalas: the North (Gordok) wing door, opened with the Crescent Key" },
        b = {
            { "Guard Mol'dar", 11561, 14326, "58", { 18450, 18451, 18458, 18459, 18460, 18462, 18463, 18464, 18493, 18494, 18496, 18497, 18498 }, { [18450] = 8, [18451] = 8, [18458] = 8, [18459] = 8, [18460] = 8, [18462] = 8, [18463] = 8, [18464] = 8, [18493] = 8, [18494] = 8, [18496] = 8, [18497] = 8, [18498] = 8 } },
            { "Stomper Kreeg", 11545, 14322, "58", { 18425 }, { [18425] = 100 } },
            { "Guard Fengus", 11561, 14321, "58", { 18450, 18451, 18458, 18459, 18460, 18462, 18463, 18464, 18494, 18493, 18496, 18497, 18498 }, { [18450] = 12, [18451] = 12, [18458] = 12, [18459] = 12, [18460] = 12, [18462] = 12, [18463] = 12, [18464] = 12 } },
            { "Guard Slip'kik", 11561, 14323, "58", { 18450, 18451, 18458, 18459, 18460, 18462, 18463, 18464, 18493, 18494, 18496, 18497, 18498 }, { [18450] = 8, [18451] = 8, [18458] = 8, [18459] = 8, [18460] = 8, [18462] = 8, [18463] = 8, [18464] = 8, [18493] = 8, [18494] = 8, [18496] = 8, [18497] = 8, [18498] = 8 } },
            { "Captain Kromcrush", 11564, 14325, "59", { 18502, 18503, 18505, 18507 }, { [18502] = 25, [18503] = 25, [18505] = 25, [18507] = 25 } },
            { "King Gordok & Cho'Rush", 11583, 11501, "60", { 18520, 18521, 18522, 18523, 18524, 18525, 18526, 18527, 18483, 18484, 18485, 18490 }, { [18483] = 8, [18484] = 8, [18485] = 8, [18490] = 8, [18520] = 8, [18521] = 8, [18522] = 8, [18523] = 8, [18524] = 8, [18525] = 8, [18526] = 8, [18527] = 8 } },
            { "Cho'Rush the Observer", 11537, 14324, "60", { 18483, 18484, 18485, 18490 } },
        },
        q = {
            { 7703, "Unfinished Gordok Business", 60, 56, "Both", "Captain Kromcrush, inside Dire Maul North", "Captain Kromcrush", true, true, "Find the Gauntlet of Gordok Might in Dire Maul West and return it to Captain Kromcrush.", { 18366, 18367, 18368, 18369 }, "Gordok Tribute" },
            { 5525, "Free Knot!", 60, 56, "Both", "Knot Thimblejack, Dire Maul", "Knot Thimblejack, Dire Maul", false, true, "Find a Gordok Shackle Key on the ogres of the Gordok wing and use it to free Knot Thimblejack.", {}, "" },
            { 5518, "The Gordok Ogre Suit", 60, 56, "Both", "Knot Thimblejack, Dire Maul", "Knot Thimblejack, Dire Maul", false, true, "Bring 4 Bolts of Runecloth, 8 Rugged Leather, 2 Rune Threads, and Ogre Tannin to Knot Thimblejack. He is currently chained inside the Gordok wing of Dire Maul.", { 18258 }, "" },
            { 7482, "Elven Legends", 60, 54, "Alliance", "Scholar Runethorn, Feathermoon Stronghold, Feralas", "Scholar Runethorn, Feathermoon Stronghold, Feralas", false, true, "Search Dire Maul for Kariel Winthalus. Report back to Scholar Runethorn at Feathermoon with whatever information that you may find.", {}, "1g 80s" },
            { 7481, "Elven Legends", 60, 54, "Horde", "Sage Korolusk, Camp Mojache, Feralas", "Sage Korolusk, Camp Mojache, Feralas", false, true, "Search Dire Maul for Kariel Winthalus. Report back to Sage Korolusk at Camp Mojache with whatever information that you may find.", {}, "1g 80s" },
            { 7506, "The Emerald Dream...", 60, 54, "Both", "The Emerald Dream (book, Dire Maul drop)", "Lorekeeper Javon, Dire Maul", false, true, "Return the book to its rightful owners.", { 18470 }, "" },
            { 7503, "The Greatest Race of Hunters", 60, 54, "Both", "The Greatest Race of Hunters (book, Dire Maul drop)", "Lorekeeper Mykos, Dire Maul", false, true, "Return the book to its rightful owners.", { 18473 }, "" },
            { 7500, "The Arcanist's Cookbook", 60, 54, "Both", "The Arcanist's Cookbook (book, Dire Maul drop)", "Lorekeeper Kildrath, Dire Maul", false, true, "Return the book to its rightful owners.", { 18468 }, "" },
            { 7501, "The Light and How To Swing It", 60, 54, "Alliance", "The Light and How To Swing It (book, Dire Maul drop)", "Lorekeeper Mykos, Dire Maul", false, true, "Return the book to its rightful owners.", { 18472 }, "" },
            { 7504, "Holy Bologna: What the Light Won't Tell You", 60, 54, "Both", "Holy Bologna: What the Light Won't Tell You (book, Dire Maul drop)", "Lorekeeper Javon, Dire Maul", false, true, "Return the book to its rightful owners.", { 18469 }, "" },
            { 7498, "Garona: A Study on Stealth and Treachery", 60, 54, "Both", "Garona: A Study on Stealth and Treachery (book, Dire Maul drop)", "Lorekeeper Kildrath, Dire Maul", false, true, "Return the book to its rightful owners.", { 18465 }, "" },
            { 7505, "Frost Shock and You", 60, 54, "Horde", "Frost Shock and You (book, Dire Maul drop)", "Lorekeeper Javon, Dire Maul", false, true, "Return the book to its rightful owners.", { 18471 }, "" },
            { 7502, "Harnessing Shadows", 60, 54, "Both", "Harnessing Shadows (book, Dire Maul drop)", "Lorekeeper Mykos, Dire Maul", false, true, "Return the book to its rightful owners.", { 18467 }, "" },
            { 7499, "Codex of Defense", 60, 54, "Both", "Codex of Defense (book, Dire Maul drop)", "Lorekeeper Kildrath, Dire Maul", false, true, "Return the book to its rightful owners.", { 18466 }, "" },
            { 7507, "Nostro's Compendium", 60, 60, "Both", "Nostro's Compendium of Dragon Slaying (rare Dire Maul drop)", "Lorekeeper Lydros, Athenaeum, Dire Maul", false, true, "Return Nostro's Compendium of Dragon Slaying to the Athenaeum.", {}, "" },
            { 7483, "Libram of Rapidity", 60, 54, "Both", "Lorekeeper Lydros, Athenaeum, Dire Maul", "Lorekeeper Lydros, Athenaeum, Dire Maul", false, true, "Bring a Libram of Rapidity, 1 Pristine Black Diamond, 2 Large Brilliant Shards, and 2 Blood of Heroes to Lorekeeper Lydros in Dire Maul to receive an Arcanum of Rapidity.", { 18329 }, "" },
            { 7484, "Libram of Focus", 60, 54, "Both", "Lorekeeper Lydros, Athenaeum, Dire Maul", "Lorekeeper Lydros, Athenaeum, Dire Maul", false, true, "Bring a Libram of Focus, 1 Pristine Black Diamond, 4 Large Brilliant Shards, and 2 Skin of Shadow to Lorekeeper Lydros in Dire Maul to receive an Arcanum of Focus.", { 18330 }, "" },
            { 7485, "Libram of Protection", 60, 54, "Both", "Lorekeeper Lydros, Athenaeum, Dire Maul", "Lorekeeper Lydros, Athenaeum, Dire Maul", false, true, "Bring a Libram of Protection, 1 Pristine Black Diamond, 2 Large Brilliant Shards, and 1 Frayed Abomination Stitching to Lorekeeper Lydros in Dire Maul to receive an Arcanum of Protection.", { 18331 }, "" },
        },
    },
    ["scholomance"] = {
        e = { 1422, 0.697, 0.732, "Scholomance Entrance", "Caer Darrow, the island in Darrowmere Lake, Western Plaguelands: the crypt door at the back of the keep" },
        b = {
            { "Kirtonos the Herald", 7534, 10506, "60", { 13955, 13956, 13957, 13960, 13967, 13969, 13983, 14024, 16734 }, { [13955] = 10, [13956] = 10, [13957] = 10, [13960] = 10, [13967] = 10, [13969] = 10, [13983] = 10, [14024] = 10, [16734] = 19 } },
            { "Jandice Barov", 11073, 10503, "60", { 14541, 14543, 14545, 14548, 16701, 18689, 18690, 22394 }, { [14541] = 12, [14543] = 12, [14545] = 12, [14548] = 12, [16701] = 17, [18689] = 12, [18690] = 12, [22394] = 12 } },
            { "Rattlegore", 12073, 11622, "60", { 14528, 14531, 14537, 14538, 14539, 16711, 18686 }, { [14528] = 14, [14531] = 14, [14537] = 14, [14538] = 14, [14539] = 14, [16711] = 18, [18686] = 14 } },
            { "Marduk Blackpool", 10248, 10433, "58", { 14576, 18692, 276069, 276071 }, { [14576] = 50, [18692] = 50 } },
            { "Vectus", 2606, 10432, "60", { 14577, 18691, 276073, 276072, 273121 }, { [14577] = 50, [18691] = 50 } },
            { "Ras Frostwhisper", 7919, 10508, "60", { 13314, 13952, 14340, 14487, 14502, 14503, 14522, 14525, 16689, 18693, 18694, 18695, 18696, 13521, 273112 }, { [13314] = 7, [13952] = 7, [14340] = 7, [14487] = 7, [14502] = 7, [14503] = 7, [14522] = 7, [14525] = 7, [16689] = 19, [18693] = 7, [18694] = 7, [18695] = 7, [18696] = 7 } },
            { "Instructor Malicia", 11069, 10505, "60", { 14611, 14612, 14614, 14615, 14616, 14620, 14621, 14622, 14623, 14624, 14626, 14629, 14631, 14632, 14633, 14636, 14637, 14638, 14640, 14641, 18680, 18681, 18682, 18683, 18684, 23200, 23201, 16710 }, { [14611] = 4, [14612] = 4, [14614] = 4, [14615] = 4, [14616] = 4, [14620] = 4, [14621] = 4, [14622] = 4, [14623] = 4, [14624] = 4, [14626] = 4, [14629] = 4, [14631] = 4, [14632] = 4, [14633] = 4, [14636] = 4, [14637] = 4, [14638] = 4, [14640] = 4, [14641] = 4, [18680] = 4, [18681] = 4, [18682] = 4, [18683] = 4, [18684] = 4, [23200] = 4, [23201] = 4 } },
            { "Doctor Theolen Krastinov", 10901, 11261, "60", { 14611, 14612, 14614, 14615, 14616, 14617, 14620, 14621, 14622, 14623, 14624, 14626, 14629, 14631, 14632, 14633, 14636, 14637, 14638, 14640, 14641, 16684, 18680, 18681, 18682, 18683, 18684, 23200, 23201, 273118 }, { [14611] = 3, [14612] = 3, [14614] = 3, [14615] = 3, [14616] = 3, [14617] = 1, [14620] = 3, [14621] = 3, [14622] = 3, [14623] = 3, [14624] = 3, [14626] = 3, [14629] = 3, [14631] = 3, [14632] = 3, [14633] = 3, [14636] = 3, [14637] = 3, [14638] = 3, [14640] = 3, [14641] = 3, [16684] = 8, [18680] = 3, [18681] = 3, [18682] = 3, [18683] = 3, [18684] = 3, [23200] = 3, [23201] = 3 } },
            { "Lorekeeper Polkelt", 11492, 10901, "60", { 14611, 14612, 14614, 14615, 14616, 14620, 14621, 14622, 14623, 14624, 14626, 14629, 14631, 14632, 14633, 14636, 14637, 14638, 14640, 14641, 16705, 18680, 18681, 18682, 18683, 18684, 23201, 23200 }, { [14611] = 4, [14612] = 4, [14614] = 4, [14615] = 4, [14616] = 4, [14620] = 4, [14621] = 4, [14622] = 4, [14623] = 4, [14624] = 4, [14626] = 4, [14629] = 4, [14631] = 4, [14632] = 4, [14633] = 4, [14636] = 4, [14637] = 4, [14638] = 4, [14640] = 4, [14641] = 4, [16705] = 8, [18680] = 4, [18681] = 4, [18682] = 4, [18683] = 4, [18684] = 4 } },
            { "The Ravenian", 10433, 10507, "60", { 14611, 14612, 14614, 14615, 14616, 14620, 14621, 14622, 14623, 14624, 14626, 14629, 14631, 14632, 14633, 14636, 14637, 14638, 14640, 14641, 18680, 18681, 18682, 18683, 18684, 23200, 23201, 16716 }, { [14611] = 4, [14612] = 4, [14614] = 4, [14615] = 4, [14616] = 4, [14620] = 4, [14621] = 4, [14622] = 4, [14623] = 4, [14624] = 4, [14626] = 4, [14629] = 4, [14631] = 4, [14632] = 4, [14633] = 4, [14636] = 4, [14637] = 4, [14638] = 4, [14640] = 4, [14641] = 4, [18680] = 4, [18681] = 4, [18682] = 4, [18683] = 4, [18684] = 4, [23200] = 4, [23201] = 4 } },
            { "Lord Alexei Barov", 11072, 10504, "60", { 14611, 14616, 14620, 14622, 14623, 14624, 14626, 14629, 14631, 14632, 14633, 14636, 14637, 14638, 14640, 14641, 16722, 18680, 18681, 18682, 18683, 18684, 23200, 23201, 14614, 14615, 14612, 14621 }, { [14611] = 4, [14616] = 4, [14620] = 4, [14622] = 4, [14623] = 4, [14624] = 4, [14626] = 4, [14629] = 4, [14631] = 4, [14632] = 4, [14633] = 4, [14636] = 4, [14637] = 4, [14638] = 4, [14640] = 4, [14641] = 4, [16722] = 4, [18680] = 4, [18681] = 4, [18682] = 4, [18683] = 4, [18684] = 4, [23200] = 4, [23201] = 4 } },
            { "Lady Illucia Barov", 11835, 10502, "60", { 14611, 14612, 14614, 14615, 14616, 14620, 14621, 14622, 14623, 14624, 14626, 14629, 14631, 14632, 14633, 14636, 14637, 14638, 14640, 14641, 18680, 18681, 18682, 18683, 18684, 23200, 23201 }, { [14611] = 4, [14612] = 4, [14614] = 4, [14615] = 4, [14616] = 4, [14620] = 4, [14621] = 4, [14622] = 4, [14623] = 4, [14624] = 4, [14626] = 4, [14629] = 4, [14631] = 4, [14632] = 4, [14633] = 4, [14636] = 4, [14637] = 4, [14638] = 4, [14640] = 4, [14641] = 4, [18680] = 4, [18681] = 4, [18682] = 4, [18683] = 4, [18684] = 4, [23200] = 4, [23201] = 4 } },
            { "Darkmaster Gandling", 11070, 1853, "61", { 13398, 13937, 13938, 13944, 13950, 13951, 13953, 13964, 16667, 16677, 16686, 16693, 16698, 16707, 16720, 16727, 16731, 22433, 14514, 13501 }, { [13398] = 1, [13937] = 1, [13938] = 1, [13944] = 1, [13950] = 1, [13951] = 1, [13953] = 1, [13964] = 1, [16667] = 5, [16677] = 13, [16686] = 13, [16693] = 12, [16698] = 12, [16707] = 11, [16720] = 11, [16727] = 6, [16731] = 12, [22433] = 1 } },
            { "Death Knight Darkreaver", 14591, 14516, "62", { 18758, 18759, 18760, 18761, 18749, 18880 }, nil, true },
            { "Kormok", 16020, 16118, "60", { 22332, 22303, 22326, 22331, 22333, 21984, 22046 }, nil, true },
        },
        q = {
            { 5343, "Barov Family Fortune", 60, 52, "Alliance", "Weldon Barov, Chillwind Camp, Western Plaguelands", "Weldon Barov, Chillwind Camp", false, true, "Retrieve the four Barov deeds from Scholomance.", {}, "1g 80s" },
            { 5341, "Barov Family Fortune", 60, 52, "Horde", "Alexi Barov, The Bulwark, Tirisfal Glades", "Alexi Barov, The Bulwark", false, true, "Retrieve the four Barov deeds from Scholomance.", {}, "1g 80s" },
            { 4771, "Dawn's Gambit", 60, 57, "Both", "Betina Bigglezink, Light's Hope Chapel, Eastern Plaguelands", "Betina Bigglezink, Light's Hope Chapel", false, true, "Place Dawn's Gambit inside the Viewing Room in Scholomance and defeat Vectus.", { 15853, 15854 }, "2g 70s", true, 5531, "Requires Tinkee Steamboil's Broodling Essence & Frozen Eggs questline", { { 4726, "Broodling Essence", "Tinkee Steamboil, Flame Crest, Burning Steppes", 50, { 1428, 0.652, 0.238 } }, { 4808, "Felnok Steelspring", "Tinkee Steamboil, Flame Crest, Burning Steppes", 50, { 1428, 0.652, 0.238 } }, { 4809, "Chillwind Horns", "Felnok Steelspring, Everlook, Winterspring", 50, { 1452, 0.614, 0.384 } }, { 4810, "Return to Tinkee", "Felnok Steelspring, Everlook, Winterspring", 50, { 1452, 0.614, 0.384 } }, { 4907, "Tinkee Steamboil", "Felnok Steelspring, Everlook, Winterspring", 57, { 1452, 0.614, 0.384 } }, { 4734, "Egg Freezing", "Tinkee Steamboil, Flame Crest, Burning Steppes", 57, { 1428, 0.652, 0.238 } }, { 4735, "Egg Collection", "Tinkee Steamboil, Flame Crest, Burning Steppes", 57, { 1428, 0.652, 0.238 } }, { 5522, "Leonid Barthalomew", "Tinkee Steamboil, Flame Crest, Burning Steppes", 57, { 1428, 0.652, 0.238 } }, { 5531, "Betina Bigglezink", "Leonid Barthalomew the Revered, Light's Hope Chapel", 57, { 1423, 0.739, 0.49 } }, { 4771, "Dawn's Gambit", "Betina Bigglezink, Light's Hope Chapel", 57, { 1423, 0.737, 0.505 }, true } }, { 4726, "Broodling Essence", "Tinkee Steamboil, Flame Crest, Burning Steppes", 50, "Both", { 1428, 0.652, 0.238 } } },
            { 5382, "Doctor Theolen Krastinov, the Butcher", 60, 55, "Both", "Eva Sarkhoff, Caer Darrow, Western Plaguelands", "Eva Sarkhoff, Caer Darrow", false, true, "Slay Doctor Theolen Krastinov and burn the remains of Eva and Lucien Sarkhoff.", {}, "1g 40s" },
            { 5384, "Kirtonos the Herald", 60, 55, "Both", "Eva Sarkhoff, Caer Darrow, Western Plaguelands", "Eva Sarkhoff, Caer Darrow", false, true, "Summon and destroy Kirtonos the Herald on the Scholomance porch using the Blood of Innocents.", { 15805, 15806 }, "Spectral Essence", true, 5515, "Requires Doctor Theolen Krastinov, the Butcher and Krastinov's Bag of Horrors", { { 5382, "Doctor Theolen Krastinov, the Butcher", "Eva Sarkhoff, Caer Darrow, Western Plaguelands", 55, { 1422, 0.702, 0.738 } }, { 5515, "Krastinov's Bag of Horrors", "Eva Sarkhoff, Caer Darrow, Western Plaguelands", 55, { 1422, 0.702, 0.738 } }, { 5384, "Kirtonos the Herald", "Eva Sarkhoff, Caer Darrow, Western Plaguelands", 55, { 1422, 0.702, 0.738 }, true } }, { 5382, "Doctor Theolen Krastinov, the Butcher", "Eva Sarkhoff, Caer Darrow, Western Plaguelands", 55, "Both", { 1422, 0.702, 0.738 } } },
            { 5515, "Krastinov's Bag of Horrors", 60, 55, "Both", "Eva Sarkhoff, Caer Darrow, Western Plaguelands", "Eva Sarkhoff, Caer Darrow, Western Plaguelands", false, true, "Locate Jandice Barov in the Scholomance and destroy her. From her corpse recover Krastinov's Bag of Horrors. Return the bag to Eva Sarkhoff.", {}, "", true, 5382, nil, { { 5382, "Doctor Theolen Krastinov, the Butcher", "Eva Sarkhoff, Caer Darrow, Western Plaguelands", 55, { 1422, 0.702, 0.738 } }, { 5515, "Krastinov's Bag of Horrors", "Eva Sarkhoff, Caer Darrow, Western Plaguelands", 55, nil, true } }, { 5382, "Doctor Theolen Krastinov, the Butcher", "Eva Sarkhoff, Caer Darrow, Western Plaguelands", 55, "Both", { 1422, 0.702, 0.738 } } },
            { 5466, "The Lich, Ras Frostwhisper", 60, 57, "Both", "Magistrate Marduke, Caer Darrow, Western Plaguelands", "Magistrate Marduke, Caer Darrow, Western Plaguelands", false, true, "Find Ras Frostwhisper in the Scholomance. When you have found him, use the Soulbound Keepsake on his undead visage. Should you succeed in reverting him to a mortal, strike him down and recover the Human Head of Ras Frostwhisper. Take the head back to Magistrate Marduke.", { 13982, 13986, 13984 }, "", true, 5465, nil, { { 5382, "Doctor Theolen Krastinov, the Butcher", "Eva Sarkhoff, Caer Darrow, Western Plaguelands", 55, { 1422, 0.702, 0.738 } }, { 5515, "Krastinov's Bag of Horrors", "Eva Sarkhoff, Caer Darrow, Western Plaguelands", 55, { 1422, 0.702, 0.738 } }, { 5384, "Kirtonos the Herald", "Eva Sarkhoff, Caer Darrow, Western Plaguelands", 55, { 1422, 0.702, 0.738 } }, { 5461, "The Human, Ras Frostwhisper", "Magistrate Marduke, Western Plaguelands", 57, { 1422, 0.704, 0.74 } }, { 5462, "The Dying, Ras Frostwhisper", "Magistrate Marduke, Western Plaguelands", 57, { 1422, 0.704, 0.74 } }, { 5463, "Menethil's Gift", "Leonid Barthalomew the Revered, Light's Hope Chapel, Eastern Plaguelands", 57, { 1423, 0.739, 0.49 } }, { 5464, "Menethil's Gift", "Menethil's Gift", 57 }, { 5465, "Soulbound Keepsake", "Leonid Barthalomew the Revered, Eastern Plaguelands", 57, { 1423, 0.739, 0.49 } }, { 5466, "The Lich, Ras Frostwhisper", "Magistrate Marduke, Caer Darrow, Western Plaguelands", 57, nil, true } }, { 5382, "Doctor Theolen Krastinov, the Butcher", "Eva Sarkhoff, Caer Darrow, Western Plaguelands", 55, "Both", { 1422, 0.702, 0.738 } } },
            { 5529, "Plagued Hatchlings", 58, 55, "Both", "Betina Bigglezink, Light's Hope Chapel, Eastern Plaguelands", "Betina Bigglezink, Light's Hope Chapel, Eastern Plaguelands", false, true, "Kill 20 Plagued Hatchlings, then return to Betina Bigglezink at the Light's Hope Chapel.", {}, "90s" },
            { 7629, "Imp Delivery", 60, 60, "Both", "Gorzeeki Wildeyes, Altar of Storms, Burning Steppes", "Gorzeeki Wildeyes, Altar of Storms, Burning Steppes", false, true, "Bring the Imp in a Jar to the alchemy lab in the Scholomance. After the parchment is created, return the jar to Gorzeeki Wildeyes.", {}, "", true, 7625, nil, { { 7562, "Mor'zul Bloodbringer", "Your demon trainer in a capital city: Spackle Thornberry (Stormwind), Jubahl Corpseseeker (Ironforge), Martha Strain (Undercity) or Kurgul (Orgrimmar)", 60 }, { 7563, "Rage of Blood", "Mor'zul Bloodbringer, Burning Steppes", 60, { 1428, 0.126, 0.314 } }, { 7564, "Wildeyes", "Mor'zul Bloodbringer, Burning Steppes", 60, { 1428, 0.126, 0.314 } }, { 7623, "Lord Banehollow", "Gorzeeki Wildeyes, Burning Steppes", 60, { 1428, 0.124, 0.314 } }, { 7624, "Ulathek the Traitor", "Lord Banehollow, Felwood", 60, { 1448, 0.36, 0.444 } }, { 7625, "Xorothian Stardust", "Lord Banehollow, Felwood", 60, { 1448, 0.36, 0.444 } }, { 7629, "Imp Delivery", "Gorzeeki Wildeyes, Altar of Storms, Burning Steppes", 60, nil, true } }, { 7562, "Mor'zul Bloodbringer", "Your demon trainer in a capital city: Spackle Thornberry (Stormwind), Jubahl Corpseseeker (Ironforge), Martha Strain (Undercity) or Kurgul (Orgrimmar)", 60, "Both" } },
            { 7647, "Judgment and Redemption", 60, 60, "Alliance", "Lord Grayson Shadowbreaker, Cathedral of Light, Stormwind", "Darkreaver's Fallen Charger, Scholomance", false, true, "Use the Divination Scryer in the heart of the Great Ossuary's basement in the Scholomance. Doing so will bring forth the spirits you must judge. Defeating these spirits will summon forth Death Knight Darkreaver. Defeat him and reclaim the lost soul of the fallen charger. Give the Charger's Redeemed Soul and the Blessed Enchanted Barding to Darkreaver's Fallen Charger.", {}, "", true, 7646, nil, { { 7637, "Emphasis on Sacrifice", "Lord Grayson Shadowbreaker, Stormwind", 60, { 1453, 0.484, 0.502 } }, { 7639, "To Show Due Judgment", "High Priest Rohan, Ironforge", 60, { 1455, 0.247, 0.082 } }, { 7640, "Exorcising Terrordale", "Lord Grayson Shadowbreaker, Stormwind", 60, { 1453, 0.484, 0.502 } }, { 7641, "The Work of Grimand Elmore", "Lord Grayson Shadowbreaker, Stormwind", 60, { 1453, 0.484, 0.502 } }, { 7642, "Collection of Goods", "Grimand Elmore, Stormwind", 60, { 1453, 0.597, 0.338 } }, { 7648, "Grimand's Finest Work", "Grimand Elmore, Stormwind", 60, { 1453, 0.597, 0.338 } }, { 7645, "Manna-Enriched Horse Feed", "Merideth Carlson, Hillsbrad Foothills", 60, { 1424, 0.52, 0.556 } }, { 7643, "Ancient Equine Spirit", "Lord Grayson Shadowbreaker, Cathedral of Light, Stormwind", 60, { 1453, 0.484, 0.502 } }, { 7644, "Blessed Arcanite Barding", "Ancient Equine Spirit", 60 }, { 7646, "The Divination Scryer", "Lord Grayson Shadowbreaker, Stormwind", 60, { 1453, 0.484, 0.502 } }, { 7647, "Judgment and Redemption", "Lord Grayson Shadowbreaker, Cathedral of Light, Stormwind", 60, nil, true } }, { 7637, "Emphasis on Sacrifice", "Lord Grayson Shadowbreaker, Stormwind", 60, "Alliance", { 1453, 0.484, 0.502 } } },
            { 8258, "The Darkreaver Menace", 60, 58, "Horde", "Sagorne Creststrider, Valley of Wisdom, Orgrimmar", "Sagorne Creststrider, Valley of Wisdom, Orgrimmar", false, true, "Use the Divination Scryer in the heart of the Great Ossuary's basement in the Scholomance. Doing so will bring forth spirits you must fight. Defeating these spirits will summon forth Death Knight Darkreaver; defeat him. Bring Darkreaver's Head to Sagorne Creststrider in the Valley of Wisdom, Orgrimmar.", { 20134, 20133 }, "", true, 7667, nil, { { 7667, "Material Assistance", "Sagorne Creststrider, Orgrimmar", 58, { 1454, 0.384, 0.36 } }, { 8258, "The Darkreaver Menace", "Sagorne Creststrider, Valley of Wisdom, Orgrimmar", 58, nil, true } }, { 7667, "Material Assistance", "Sagorne Creststrider, Orgrimmar", 58, "Horde", { 1454, 0.384, 0.36 } } },
            { 97169, "The Darkreaver Menace", 60, 58, "Alliance", "Eldrun Stormbreaker, Forlorn Cavern, Ironforge", "Eldrun Stormbreaker, Forlorn Cavern, Ironforge", false, true, "Use the Divination Scryer in the heart of the Great Ossuary's basement in the Scholomance. Doing so will bring forth spirits you must fight. Defeating these spirits will summon forth Death Knight Darkreaver; defeat him. Bring Darkreaver's Head to Eldrun Stormbreaker in the Forlorn Caverns, Ironforge.", { 20134, 20133 }, "", true, 97168, nil, { { 97168, "Material Assistance", "Eldrun Stormbreaker, Ironforge", 58, { 1455, 0.471, 0.138 } }, { 97169, "The Darkreaver Menace", "Eldrun Stormbreaker, Forlorn Cavern, Ironforge", 58, nil, true } }, { 97168, "Material Assistance", "Eldrun Stormbreaker, Ironforge", 58, "Alliance", { 1455, 0.471, 0.138 } } },
        },
    },
    ["shapers_terrace"] = {
        e = { 1449, 0.481, 0.061, "Shaper's Terrace Entrance", "Northern rim of Un'Goro Crater, on the hill right above Marshal's Refuge: climb the stairs to the titan temple" },
        b = {
            { "Titanosaur", 142989, 253201, "61", { 280009, 280011, 280010 } },
            { "Venomridge", 144511, 261813, "61", { 280015, 280017, 280016 } },
            { "Thunderhoof", 144514, 261812, "61", { 280020, 280019, 280018 } },
            { "Direhorn Matriarch", 144515, 262127, "61", { 280022, 280021, 280045 } },
            { "Bolt", 143063, 262081, "62", { 280032, 280031 } },
            { "Vitrix", 147098, 272561, "62", { 280026, 280027, 280032, 280031, 280029, 280028 } },
            { "Izha'Rel and Tor'Rel", 143040, 253218, "61", { 280014, 280013, 280012 } },
            { "Nanaya", 143832, 261809, "62", { 280023, 280025, 273128, 280024, 273116 } },
            { "Cinder", 143035, 261974, "61", { 280029, 280028 } },
            { "Snowtalon", 143122, 262297, "62", { 280026, 280027 } },
            { "King Op", 143129, 261993, nil, { 280027, 280026 }, nil, true },
        },
        q = {
            { 95928, "Crystalline Elements", 60, 55, "Horde", "Mayena Earthseeker, Mulgore", "Mayena Earthseeker, Mulgore", false, true, "Bring Mayena Earthseeker a Moist Crystal, a Charged Crystal, a Noxious Crystal and a Fiery Crystal from Shaper's Terrace.", { 279904, 279906 }, "Orgrimmar +50 • Earthen Ring +100" },
            { 97049, "Essence of Seeping Slimes", 60, 55, "Horde", "Chemist Fuely, The Apothecarium, Undercity (47.5, 73.3)", "Chemist Fuely, The Apothecarium, Undercity (47.5, 73.3)", false, true, "Gather 8 Seeping Slime Essence in the Shaper's Terrace.", { 279932, 279902 }, "90s • Undercity +100 • Orgrimmar +50" },
            { 95926, "The Dark Crystal", 60, 55, "Horde", "Master Apothecary Faranell, The Apothecarium, Undercity (48.8, 69.3)", "Master Apothecary Faranell, The Apothecarium, Undercity (48.8, 69.3)", false, true, "Gather a colorless Drained Crystal Fragment near the Achromatic Crystal in the Shaper's Terrace.", { 279908, 279910, 279912 }, "Undercity +100 • Orgrimmar +50" },
            { 95924, "Panic at the Digsite", 60, 55, "Alliance", "Curator Thorius, Hall of Explorers, Ironforge (71.5, 15.7)", "Curator Thorius, Hall of Explorers, Ironforge (71.5, 15.7)", false, true, "Slay Venomridge, 6 Ravasaur Matriarchs and 8 Ironhide Ravasaurs in Shaper's Terrace.", { 279903, 279905 }, "90s • Ironforge +100 • Stormwind +50" },
            { 95925, "Mapping the Way Forward", 60, 55, "Alliance", "Curator Thorius, Hall of Explorers, Ironforge (71.5, 15.7)", "Curator Thorius, Hall of Explorers, Ironforge (71.5, 15.7)", false, true, "Find Interesting Landmarks in Shaper's Terrace and fill out the explorer's map at each: the Pillar of Assimilation, the Achromatic Crystal, the Western Gates, the Regrowth Vestibule and the Unearthed Stone Watcher.", { 279908, 279910, 279912 }, "Ironforge +100 • Stormwind +50" },
            { 95790, "Digestible Research", 60, 55, "Alliance", "The Partially Digested Journal lying on the ground inside Shaper's Terrace (the Verdant Plains): click it to get the quest", "Curator Thorius, Hall of Explorers, Ironforge (71.5, 15.7)", false, true, "Collect 15 Partially Digested Journal Pages in Shaper's Terrace.", { 279931, 279901 }, "Ironforge +100 • Stormwind +100" },
        },
    },
    ["stratholme_main"] = {
        e = { 1423, 0.3, 0.15, "Stratholme Main Gate", "North-west Eastern Plaguelands: the main gate of Stratholme" },
        ee = { { 1423, 0.44, 0.19, "Stratholme Service Entrance", "North of the Eastern Plaguelands: the service entrance on the east side of the city" } },
        b = {
            { "Skul", 2606, 10393, "58", { 13394, 13395, 13396 }, { [13394] = 33, [13395] = 33, [13396] = 33 }, true },
            { "Hearthsinger Forresten", 10482, 10558, "58", { 13378, 13379, 13383, 13384, 16682 }, { [13378] = 22, [13379] = 22, [13383] = 22, [13384] = 22, [16682] = 14 }, true },
            { "Timmy the Cruel", 571, 10808, "58", { 13400, 13401, 13402, 13403, 16724 }, { [13400] = 25, [13401] = 25, [13402] = 25, [13403] = 25 } },
            { "Willey Hopebreaker", 10674, 10997, "59", { 13380, 13382, 22403, 22404, 22405, 18721, 13377, 22407, 16708, 13381, 22406, 12839 }, { [13380] = 20, [13382] = 20, [22403] = 20, [22404] = 20, [22405] = 20 } },
            { "Instructor Galford", 10544, 10811, "59", { 13385, 13386, 13387, 16692, 18716 }, { [13385] = 20, [13386] = 20, [13387] = 20, [16692] = 18, [18716] = 20 } },
            { "Balnazzar", 10691, 10813, "60", { 12103, 13348, 13358, 13359, 13360, 13369, 16725, 18717, 18718, 18720, 13353, 14512, 13520 }, { [12103] = 10, [13348] = 10, [13358] = 10, [13359] = 10, [13360] = 10, [13369] = 10, [16725] = 10, [18717] = 10, [18718] = 10, [18720] = 10 } },
            { "Baroness Anastari", 10698, 10436, "59", { 13534, 13535, 13537, 13538, 13539, 16704, 18728, 18729, 18730, 13514, 273124 }, { [13534] = 10, [13535] = 10, [13537] = 10, [13538] = 10, [13539] = 10, [16704] = 18, [18728] = 10, [18729] = 10, [18730] = 10 } },
            { "Nerub'enkan", 9793, 10437, "59", { 13529, 13530, 13531, 13532, 13533, 16675, 18738, 18739, 18740, 13508 }, { [13529] = 10, [13530] = 10, [13531] = 10, [13532] = 10, [13533] = 10, [16675] = 18, [18738] = 10, [18739] = 10, [18740] = 10 } },
            { "Malor the Zealous", 11032, 11032, "59", { 13388, 13389, 13390, 13391, 13392, 13393, 276398, 276399, 276397, 12845 }, { [13388] = 17, [13389] = 17, [13390] = 17, [13391] = 17, [13392] = 17, [13393] = 17 } },
            { "Magistrate Barthilas", 10433, 10435, "60", { 13376, 18722, 18725, 18726, 18727, 23198 }, { [13376] = 17, [18722] = 17, [18725] = 17, [18726] = 17, [18727] = 17, [23198] = 17 } },
            { "Ramstein the Gorger", 12818, 10439, "60", { 13372, 13373, 13374, 13375, 13515, 16737, 18723 }, { [13372] = 14, [13373] = 14, [13374] = 14, [13375] = 14, [13515] = 14, [16737] = 17, [18723] = 14 } },
            { "Baron Rivendare", 10440, 10440, "62", { 13335, 13505, 13385, 13386, 13387, 13384, 13340, 22408, 22409, 13346, 22412, 13344, 13349, 13361, 13368, 22410, 22411, 13345, 16678, 16687, 16694, 16709, 16668, 16699, 16719, 16728, 16732, 13251 }, { [13335] = 17, [13384] = 17, [13385] = 17, [13386] = 17, [13387] = 17, [13505] = 17 } },
            { "The Unforgiven", 10771, 10516, "57", { 13405, 13404, 13408, 13409, 16717 } },
            { "Postmaster Malown", 10669, 11143, "60", { 13392, 13388, 13389, 13391, 13393, 13390 } },
            { "Ezra Grimm", 10475, 11058, "61", { 276396, 276395, 276394, 13172, 273129, 273117 } },
            { "Jarien and Sothos", 16018, 16101, nil, { 22301, 22327, 22328, 22329, 22334 }, nil, true },
            { "Stonespine", 7856, 10809, "60", { 13399, 13397, 13954 }, nil, true },
            { "Maleki the Pallid", 10546, 10438, "61", { 18737, 16691, 13524, 18734, 18735, 13525, 13526, 13527, 13528, 12833 } },
        },
        q = {
            { 5122, "The Medallion of Faith", 60, 55, "Both", "Aurius, inside Stratholme", "Aurius, inside Stratholme", true, true, "Recover the Medallion of Faith from Malor the Zealous in the Scarlet Bastion.", {}, "" },
            { 5243, "Houses of the Holy", 60, 55, "Both", "Leonid Barthalomew the Revered, Light's Hope Chapel, Eastern Plaguelands", "Leonid Barthalomew the Revered, Light's Hope Chapel", false, true, "Collect 5 Stratholme Holy Water from supply crates in Stratholme.", { 13216, 13217, 3928, 6149 }, "1g 80s" },
            { 5212, "The Flesh Does Not Lie", 60, 55, "Both", "Betina Bigglezink, Light's Hope Chapel, Eastern Plaguelands", "Betina Bigglezink, Light's Hope Chapel", false, true, "Collect 20 Plagued Flesh Samples from undead in Stratholme.", {}, "1g 80s" },
            { 5251, "The Archivist", 60, 55, "Both", "Duke Nicholas Zverenhoff, Light's Hope Chapel, Eastern Plaguelands", "Duke Nicholas Zverenhoff, Light's Hope Chapel", false, true, "Destroy Archivist Galford in the Scarlet Bastion and burn down the Scarlet Archive.", {}, "1g 80s" },
            { 5263, "Above and Beyond", 60, 55, "Both", "Duke Nicholas Zverenhoff, Light's Hope Chapel, Eastern Plaguelands", "Duke Nicholas Zverenhoff, Light's Hope Chapel", false, true, "Slay Baron Rivendare in Stratholme and return his head to Duke Nicholas Zverenhoff.", {}, "2g", true, 5262, "Requires The Archivist and turning in the Head of Balnazzar", { { 5251, "The Archivist", "Duke Nicholas Zverenhoff, Light's Hope Chapel", 55, { 1423, 0.737, 0.508 } }, { 5262, "The Truth Comes Crashing Down", "Head of Balnazzar, dropped by Balnazzar in Stratholme", 55, nil, nil, nil, nil, true }, { 5263, "Above and Beyond", "Duke Nicholas Zverenhoff, Light's Hope Chapel", 55, { 1423, 0.737, 0.508 }, true } }, { 5251, "The Archivist", "Duke Nicholas Zverenhoff, Light's Hope Chapel", 55, "Both", { 1423, 0.737, 0.508 } } },
            { 5262, "The Truth Comes Crashing Down", 60, 55, "Both", "Head of Balnazzar (drops from Balnazzar)", "Duke Nicholas Zverenhoff, Light's Hope Chapel, Eastern Plaguelands", false, true, "Take the Head of Balnazzar to Duke Nicholas Zverenhoff in the Eastern Plaguelands.", {}, "", true, 5251, nil, { { 5251, "The Archivist", "Duke Nicholas Zverenhoff, Light's Hope Chapel, Eastern Plaguelands", 55, { 1423, 0.737, 0.508 } }, { 5262, "The Truth Comes Crashing Down", "Head of Balnazzar (drops from Balnazzar)", 55, nil, true } }, { 5251, "The Archivist", "Duke Nicholas Zverenhoff, Light's Hope Chapel, Eastern Plaguelands", 55, "Both", { 1423, 0.737, 0.508 } } },
            { 5214, "The Great Fras Siabi", 60, 55, "Both", "Smokey LaRue, Light's Hope Chapel, Eastern Plaguelands", "Smokey LaRue, Light's Hope Chapel, Eastern Plaguelands", false, true, "Find Fras Siabi's smoke shop in Stratholme and recover a box of Siabi's Premium Tobacco. Return to Smokey LaRue when the job is done.", { 13171 }, "" },
            { 5848, "Of Love and Family", 60, 52, "Both", "Artist Renfray, Caer Darrow, Western Plaguelands", "Tirion Fordring, Eastern Plaguelands", false, true, "Travel to Stratholme, in the northern part of the Plaguelands. It is in the Scarlet Bastion that you will find the painting 'Of Love and Family,' hidden behind another painting depicting the twin moons of our world. Return the painting to Tirion Fordring.", {}, "", true, 5846, nil, { { 5542, "Demon Dogs", "Tirion Fordring, Eastern Plaguelands", 52, { 1423, 0.043, 0.361 } }, { 5543, "Blood Tinged Skies", "Tirion Fordring, Eastern Plaguelands", 52, { 1423, 0.043, 0.361 } }, { 5544, "Carrion Grubbage", "Tirion Fordring, Eastern Plaguelands", 52, { 1423, 0.043, 0.361 } }, { 5742, "Redemption", "Tirion Fordring, Eastern Plaguelands", 52, { 1423, 0.043, 0.361 } }, { 5781, "Of Forgotten Memories", "Tirion Fordring, Eastern Plaguelands", 52, { 1423, 0.043, 0.361 } }, { 5845, "Of Lost Honor", "Tirion Fordring, Eastern Plaguelands", 52, { 1423, 0.043, 0.361 } }, { 5846, "Of Love and Family", "Tirion Fordring, Eastern Plaguelands", 52, { 1423, 0.043, 0.361 } }, { 5848, "Of Love and Family", "Artist Renfray, Caer Darrow, Western Plaguelands", 52, nil, true } }, { 5542, "Demon Dogs", "Tirion Fordring, Eastern Plaguelands", 52, "Both", { 1423, 0.043, 0.361 } } },
            { -5122, "The Medallion of Faith", 60, 55, "Both", "Aurius, Stratholme", "Aurius, Stratholme", false, true, "Retrieve the Medallion of Faith from Malor the Zealous in the Scarlet Bastion and bring it back to Aurius.", {}, "" },
            { 5281, "The Restless Souls", 60, 55, "Both", "Caretaker Alen, Light's Hope Chapel, Eastern Plaguelands", "Egan, Terrordale, Eastern Plaguelands", false, true, "Find Egan. You only know that he was last seen around Stratholme.", {}, "" },
            { 5282, "The Restless Souls", 60, 55, "Both", "Egan, Terrordale, Eastern Plaguelands", "Egan, Terrordale, Eastern Plaguelands", false, true, "Use Egan's Blaster on the ghostly and spectral citizens of Stratholme. When the restless souls break free from their ghostly shells, use the blaster again - freedom will be theirs! Free 15 Restless Souls and return to Egan.", { 13315 }, "1g 80s", true, 5281, nil, { { 5281, "The Restless Souls", "Caretaker Alen, Light's Hope Chapel, Eastern Plaguelands", 55, { 1423, 0.718, 0.544 } }, { 5282, "The Restless Souls", "Egan, Terrordale, Eastern Plaguelands", 55, nil, true } }, { 5281, "The Restless Souls", "Caretaker Alen, Light's Hope Chapel, Eastern Plaguelands", 55, "Both", { 1423, 0.718, 0.544 } } },
            { 5213, "The Active Agent", 60, 55, "Both", "Betina Bigglezink, Light's Hope Chapel, Eastern Plaguelands", "Betina Bigglezink, Light's Hope Chapel, Eastern Plaguelands", false, true, "Travel to Stratholme and search the ziggurats. Find and return new Scourge Data to Betina Bigglezink.", { 13209, 19812 }, "", true, 5212, nil, { { 5212, "The Flesh Does Not Lie", "Betina Bigglezink, Light's Hope Chapel, Eastern Plaguelands", 55, { 1423, 0.737, 0.505 } }, { 5213, "The Active Agent", "Betina Bigglezink, Light's Hope Chapel, Eastern Plaguelands", 55, nil, true } }, { 5212, "The Flesh Does Not Lie", "Betina Bigglezink, Light's Hope Chapel, Eastern Plaguelands", 55, "Both", { 1423, 0.737, 0.505 } } },
            { 5961, "The Champion of the Banshee Queen", 56, 54, "Horde", "Lady Sylvanas Windrunner, Royal Quarter, Undercity", "Nathanos Blightcaller, Marris Stead, Eastern Plaguelands", false, true, "Speak with Nathanos Blightcaller in the Eastern Plaguelands. He is said to have taken up residence at the Marris Stead.", {}, "" },
            { 6163, "Ramstein", 60, 56, "Horde", "Nathanos Blightcaller, Marris Stead, Eastern Plaguelands", "Nathanos Blightcaller, Marris Stead, Eastern Plaguelands", false, true, "Travel to Stratholme and slay Ramstein the Gorger. Take his head as a souvenir for Nathanos.", { 18022, 17001 }, "1g 80s", true, 6136, nil, { { 6133, "The Ranger Lord's Behest", "Nathanos Blightcaller, Eastern Plaguelands", 54, { 1423, 0.222, 0.643 } }, { 6042, "Un-Life's Little Annoyances", "Nathanos Blightcaller, Eastern Plaguelands", 54, { 1423, 0.222, 0.643 } }, { 6022, "To Kill With Purpose", "Nathanos Blightcaller, Eastern Plaguelands", 54, { 1423, 0.222, 0.643 } }, { 6135, "Duskwing, Oh How I Hate Thee...", "Nathanos Blightcaller, Eastern Plaguelands", 56, { 1423, 0.222, 0.643 } }, { 6136, "The Corpulent One", "Nathanos Blightcaller, Eastern Plaguelands", 56, { 1423, 0.222, 0.643 } }, { 6163, "Ramstein", "Nathanos Blightcaller, Marris Stead, Eastern Plaguelands", 56, nil, true } }, { 6133, "The Ranger Lord's Behest", "Nathanos Blightcaller, Eastern Plaguelands", 54, "Horde", { 1423, 0.222, 0.643 } } },
            { 5125, "Aurius' Reckoning", 60, 55, "Both", "Aurius, Stratholme", "Aurius, Stratholme", false, true, "Give Aurius the Medallion of Faith; he joins the fight against Baron Rivendare. Claim his reward after the battle.", { 17044, 17045 }, "", true, 5122, nil, { { 5122, "The Medallion of Faith", "Aurius, Stratholme", 55 }, { 5125, "Aurius' Reckoning", "Aurius, Stratholme", 55, nil, true } }, { 5122, "The Medallion of Faith", "Aurius, Stratholme", 55, "Both" } },
            { 8945, "Dead Man's Plea", 60, 58, "Both", "Anthion Harmon, Eastern Plaguelands", "Anthion Harmon, Eastern Plaguelands", false, true, "Go into Stratholme and rescue Ysida Harmon from Baron Rivendare.", { 22137 }, "" },
            { 5463, "Menethil's Gift", 60, 57, "Both", "Leonid Barthalomew the Revered, Light's Hope Chapel, Eastern Plaguelands", "Menethil's Gift, Stratholme", false, true, "Travel to Stratholme and find Menethil's Gift. Place the Keepsake of Remembrance upon the unholy ground.", {}, "", true, 5462, nil, { { 5382, "Doctor Theolen Krastinov, the Butcher", "Eva Sarkhoff, Caer Darrow, Western Plaguelands", 55, { 1422, 0.702, 0.738 } }, { 5515, "Krastinov's Bag of Horrors", "Eva Sarkhoff, Caer Darrow, Western Plaguelands", 55, { 1422, 0.702, 0.738 } }, { 5384, "Kirtonos the Herald", "Eva Sarkhoff, Caer Darrow, Western Plaguelands", 55, { 1422, 0.702, 0.738 } }, { 5461, "The Human, Ras Frostwhisper", "Magistrate Marduke, Western Plaguelands", 57, { 1422, 0.704, 0.74 } }, { 5462, "The Dying, Ras Frostwhisper", "Magistrate Marduke, Western Plaguelands", 57, { 1422, 0.704, 0.74 } }, { 5463, "Menethil's Gift", "Leonid Barthalomew the Revered, Light's Hope Chapel, Eastern Plaguelands", 57, nil, true } }, { 5382, "Doctor Theolen Krastinov, the Butcher", "Eva Sarkhoff, Caer Darrow, Western Plaguelands", 55, "Both", { 1422, 0.702, 0.738 } } },
        },
    },
    ["upper_blackrock_spire"] = {
        e = { 1427, 0.348, 0.84, "Upper Blackrock Spire Entrance", "Blackrock Mountain, between Searing Gorge and the Burning Steppes: climb to the upper ledge to the Blackrock Spire portal, then through Lower Blackrock Spire to the sealed door" },
        b = {
            { "Pyroguard Emberseer", 2172, 9816, "60", { 12926, 12927, 12929, 16672, 12905, 249520 }, { [12926] = 27, [12927] = 27, [12929] = 27, [16672] = 18 } },
            { "Solakar Flamewreath", 9581, 10264, "60", { 12589, 12603, 12606, 12609, 16695, 18657 }, { [12589] = 20, [12603] = 20, [12606] = 20, [12609] = 20, [16695] = 18 } },
            { "Goraluk Anvilcrack", 10222, 10899, "60", { 13498, 13502, 18047, 18048, 12834, 12837, 12728 }, { [13498] = 25, [13502] = 25, [18047] = 25, [18048] = 25 } },
            { "Jed Runewatcher", 9686, 10509, "60", { 12604, 12605, 12930 }, { [12604] = 33, [12605] = 33, [12930] = 33 }, true },
            { "Warchief Rend Blackhand", 9778, 10429, "60", { 12583, 12587, 12588, 12590, 12935, 12936, 12939, 12940, 16733, 18102, 18103, 18104, 22247 }, { [12583] = 7, [12587] = 7, [12588] = 7, [12590] = 7, [12935] = 7, [12936] = 7, [12939] = 7, [12940] = 7, [16733] = 19, [18102] = 7, [18103] = 7, [18104] = 7, [22247] = 7 } },
            { "Gyth", 9806, 10339, "60", { 12953, 16669, 22225, 12952, 12960, 12871, 13522 }, { [12953] = 40, [16669] = 19, [22225] = 40 } },
            { "The Beast", 10193, 10430, "60", { 12709, 12963, 12964, 12965, 12966, 12967, 12968, 12969, 16729, 22311, 273109 }, { [12709] = 9, [12963] = 9, [12964] = 9, [12965] = 9, [12966] = 9, [12967] = 9, [12968] = 9, [12969] = 9, [16729] = 18, [22311] = 9 } },
            { "Lord Valthalak", 14308, 16042, "62", { 22335, 22336, 22337, 22339, 22340, 22342, 22343, 22302 }, { [22302] = 23, [22335] = 26, [22336] = 24, [22337] = 27, [22339] = 26, [22340] = 23, [22342] = 22, [22343] = 23 }, true },
            { "General Drakkisath", 10115, 10363, "62", { 12592, 13098, 13141, 13142, 16666, 16674, 16688, 16690, 16700, 16706, 16721, 16726, 16730, 22253, 22267, 22268, 22269, 12602, 15730, 13519 }, { [12592] = 1, [13098] = 1, [13141] = 1, [13142] = 1, [16666] = 5, [16674] = 12, [16688] = 11, [16690] = 11, [16700] = 12, [16706] = 12, [16721] = 10, [16726] = 7, [16730] = 12, [22253] = 1, [22267] = 1, [22268] = 1, [22269] = 1 } },
        },
        q = {
            { 5102, "General Drakkisath's Demise", 60, 55, "Alliance", "Marshal Maxwell, Morgan's Vigil, Burning Steppes", "Marshal Maxwell, Morgan's Vigil", false, false, "Slay General Drakkisath in Upper Blackrock Spire.", { 13966, 13968, 13965 }, "2g", true, 5089, "Requires General Drakkisath's Command dropped by Overlord Wyrmthalak in LBRS", { { 5089, "General Drakkisath's Command", "General Drakkisath's Command, dropped by Overlord Wyrmthalak", 55, nil, nil, nil, nil, true }, { 5102, "General Drakkisath's Demise", "Marshal Maxwell, Morgan's Vigil, Burning Steppes", 55, { 1428, 0.846, 0.688 }, true } } },
            { 6502, "Drakefire Amulet", 60, 50, "Alliance", "Haleh, Mazthoril, Winterspring", "Haleh, Mazthoril, Winterspring", false, true, "Obtain Blood of the Black Dragon Champion from General Drakkisath.", { 16309 }, "Key to Onyxia's Lair", true, 6501, "Requires Jail Break! in Blackrock Depths and The Great Masquerade in Stormwind", { { 4182, "Dragonkin Menace", "Helendis Riverhorn, Morgan's Vigil", 48, { 1428, 0.854, 0.688 } }, { 4183, "The True Masters", "Helendis Riverhorn, Morgan's Vigil", 48, { 1428, 0.854, 0.688 } }, { 4184, "The True Masters", "Magistrate Solomon, Lakeshire, Redridge", 48, { 1433, 0.298, 0.446 } }, { 4185, "The True Masters", "Highlord Bolvar Fordragon, Stormwind Keep", 48, { 1453, 0.774, 0.188 } }, { 4186, "The True Masters", "Highlord Bolvar Fordragon, Stormwind Keep", 48, { 1453, 0.774, 0.188 } }, { 4223, "The True Masters", "Magistrate Solomon, Lakeshire, Redridge", 48, { 1433, 0.298, 0.446 } }, { 4224, "The True Masters", "Marshal Maxwell, Morgan's Vigil", 48, { 1428, 0.846, 0.688 } }, { 4241, "Marshal Windsor", "Marshal Maxwell, Morgan's Vigil", 48, { 1428, 0.846, 0.688 } }, { 4242, "Abandoned Hope", "Marshal Windsor, inside Blackrock Depths", 48, nil, nil, nil, nil, true }, { 4264, "A Crumpled Up Note", "A Crumpled Up Note, dropped inside Blackrock Depths", 50, nil, nil, nil, nil, true }, { 4282, "A Shred of Hope", "Marshal Windsor, inside Blackrock Depths", 50, nil, nil, nil, nil, true }, { 4322, "Jail Break!", "Marshal Windsor, inside Blackrock Depths", 50, nil, nil, nil, nil, true }, { 6402, "Stormwind Rendezvous", "Marshal Maxwell, Morgan's Vigil", 50, { 1428, 0.846, 0.688 } }, { 6403, "The Great Masquerade", "Reginald Windsor, Stormwind Gates", 50, { 1429, 0.32, 0.492 } }, { 6501, "The Dragon's Eye", "Highlord Bolvar Fordragon, Stormwind Keep", 50, { 1453, 0.774, 0.188 } }, { 6502, "Drakefire Amulet", "Haleh, Mazthoril, Winterspring", 50, { 1452, 0.544, 0.512 }, true } }, { 4182, "Dragonkin Menace", "Helendis Riverhorn, Morgan's Vigil", 48, "Alliance", { 1428, 0.854, 0.688 } } },
            { 4974, "For The Horde!", 60, 55, "Horde", "Thrall, Orgrimmar", "Thrall, Orgrimmar", false, true, "Defeat Warchief Rend Blackhand and bring his head to Thrall.", { 13966, 13968, 13965 }, "2g", true, 4941, "Requires Warlord's Command and Eitrigg's Wisdom from Kargath", { { 4903, "Warlord's Command", "Warlord Goretooth, Kargath, Badlands", 55, { 1418, 0.03, 0.476 } }, { 4941, "Eitrigg's Wisdom", "Warlord Goretooth, Kargath, Badlands", 55, { 1418, 0.03, 0.476 } }, { 4974, "For The Horde!", "Thrall, Orgrimmar", 55, { 1454, 0.32, 0.378 }, true } }, { 4903, "Warlord's Command", "Warlord Goretooth, Kargath, Badlands", 55, "Horde", { 1418, 0.03, 0.476 } } },
            { 4743, "Seal of Ascension", 60, 57, "Both", "Vaelan, Lower Blackrock Spire", "Vaelan, Lower Blackrock Spire", false, true, "Travel to the Wyrmbog in Dustwallow Marsh. Find the ancient drake Emberstrife and beat him until his will is broken, place the Unforged Seal of Ascension before him, then use the Orb of Draconic Energy on him and force the Flames of the Black Dragonflight upon the Unforged Seal of Ascension.", { 12344 }, "", true, 4742, nil, { { 4742, "Seal of Ascension", "Vaelan (Scarshield Infiltrator), Lower Blackrock Spire", 57 }, { 4743, "Seal of Ascension", "Vaelan, Lower Blackrock Spire", 57, nil, true } }, { 4742, "Seal of Ascension", "Vaelan (Scarshield Infiltrator), Lower Blackrock Spire", 57, "Both" } },
            { 7761, "Blackhand's Command", 60, 55, "Both", "Blackhand's Command (letter from the Scarshield Quartermaster, Blackrock Mountain)", "Drakkisath's Brand, Upper Blackrock Spire", false, true, "Find the brand that General Drakkisath guards and gain the Mark of Drakkisath, so you can use the Orb of Command.", {}, "" },
            { 4735, "Egg Collection", 60, 57, "Both", "Tinkee Steamboil, Flame Crest, Burning Steppes", "Tinkee Steamboil, Flame Crest, Burning Steppes", false, true, "Bring 8 Collected Dragon Eggs and the Collectronic Module to Tinkee Steamboil at Flame Crest in the Burning Steppes.", {}, "", true, 4734, nil, { { 4726, "Broodling Essence", "Tinkee Steamboil, Burning Steppes", 50, { 1428, 0.652, 0.238 } }, { 4808, "Felnok Steelspring", "Tinkee Steamboil, Burning Steppes", 50, { 1428, 0.652, 0.238 } }, { 4809, "Chillwind Horns", "Felnok Steelspring, Winterspring", 50, { 1452, 0.614, 0.384 } }, { 4810, "Return to Tinkee", "Felnok Steelspring, Winterspring", 50, { 1452, 0.614, 0.384 } }, { 4907, "Tinkee Steamboil", "Felnok Steelspring, Winterspring", 57, { 1452, 0.614, 0.384 } }, { 4734, "Egg Freezing", "Tinkee Steamboil, Burning Steppes", 57, { 1428, 0.652, 0.238 } }, { 4735, "Egg Collection", "Tinkee Steamboil, Flame Crest, Burning Steppes", 57, nil, true } }, { 4726, "Broodling Essence", "Tinkee Steamboil, Burning Steppes", 50, "Both", { 1428, 0.652, 0.238 } } },
            { 6569, "Oculus Illusions", 60, 55, "Horde", "Myranda the Hag, Sorrow Hill, Western Plaguelands", "Myranda the Hag, Sorrow Hill, Western Plaguelands", false, true, "Travel to Blackrock Spire and collect 20 Black Dragonspawn Eyes. Return to Myranda the Hag when the task is complete.", {}, "", true, 6568, nil, { { 98325, "Blood and Thunder", "Warlord Goretooth, Kargath, Badlands (5.8, 47.4)", 55, { 1418, 0.058, 0.474 } }, { 4903, "Warlord's Command", "Warlord Goretooth, Kargath, Badlands", 55, { 1418, 0.058, 0.474 } }, { 4941, "Eitrigg's Wisdom", "Warlord Goretooth, Badlands", 55, { 1418, 0.058, 0.474 } }, { 4974, "For The Horde!", "Thrall, Orgrimmar", 55, { 1454, 0.32, 0.378 } }, { 6566, "What the Wind Carries", "Thrall, Orgrimmar", 55, { 1454, 0.32, 0.378 } }, { 6567, "The Champion of the Horde", "Thrall, Orgrimmar", 55, { 1454, 0.32, 0.378 } }, { 6568, "The Testament of Rexxar", "Rexxar, Feralas", 55, { 1444, 0.448, 0.074 } }, { 6569, "Oculus Illusions", "Myranda the Hag, Sorrow Hill, Western Plaguelands", 55, nil, true } }, { 98325, "Blood and Thunder", "Warlord Goretooth, Kargath, Badlands (5.8, 47.4)", 55, "Horde", { 1418, 0.058, 0.474 } } },
            { 6602, "Blood of the Black Dragon Champion", 60, 55, "Horde", "Rexxar, Desolace", "Rexxar, Desolace", false, true, "Travel to Blackrock Spire and slay General Drakkisath. Gather his blood and return it to Rexxar.", { 16309 }, "", true, 6601, nil, { { 98325, "Blood and Thunder", "Warlord Goretooth, Kargath, Badlands (5.8, 47.4)", 55, { 1418, 0.058, 0.474 } }, { 4903, "Warlord's Command", "Warlord Goretooth, Kargath, Badlands", 55, { 1418, 0.058, 0.474 } }, { 4941, "Eitrigg's Wisdom", "Warlord Goretooth, Badlands", 55, { 1418, 0.058, 0.474 } }, { 4974, "For The Horde!", "Thrall, Orgrimmar", 55, { 1454, 0.32, 0.378 } }, { 6566, "What the Wind Carries", "Thrall, Orgrimmar", 55, { 1454, 0.32, 0.378 } }, { 6567, "The Champion of the Horde", "Thrall, Orgrimmar", 55, { 1454, 0.32, 0.378 } }, { 6568, "The Testament of Rexxar", "Rexxar, Feralas", 55, { 1444, 0.448, 0.074 } }, { 6569, "Oculus Illusions", "Myranda the Hag, Sorrow Hill, Western Plaguelands", 55, { 1422, 0.508, 0.778 } }, { 6570, "Emberstrife", "Myranda the Hag, Western Plaguelands", 55, { 1422, 0.508, 0.778 } }, { 6582, "The Test of Skulls, Scryer", "Emberstrife, Dustwallow Marsh", 55, { 1445, 0.562, 0.88 } }, { 6583, "The Test of Skulls, Somnus", "Emberstrife, Dustwallow Marsh", 55, { 1445, 0.562, 0.88 } }, { 6584, "The Test of Skulls, Chronalis", "Emberstrife, Dustwallow Marsh", 55, { 1445, 0.562, 0.88 } }, { 6585, "The Test of Skulls, Axtroz", "Emberstrife, Dustwallow Marsh", 55, { 1445, 0.562, 0.88 } }, { 6601, "Ascension...", "Emberstrife, Dustwallow Marsh", 55, { 1445, 0.562, 0.88 } }, { 6602, "Blood of the Black Dragon Champion", "Rexxar, Desolace", 55, nil, true } }, { 98325, "Blood and Thunder", "Warlord Goretooth, Kargath, Badlands (5.8, 47.4)", 55, "Horde", { 1418, 0.058, 0.474 } } },
            { 5127, "The Demon Forge", 60, 55, "Both", "Lorax, Winterspring", "Lorax, Winterspring", false, true, "Travel to Blackrock Spire, slay Goraluk Anvilcrack and use the Blood Stained Pike on his corpse. Also find the Unforged Rune Covered Breastplate. Return the Soul Stained Pike and the breastplate to Lorax in Winterspring.", { 12696, 12849, 9224 }, "" },
            { 4766, "Mayara Brightwing", 60, 57, "Alliance", "Count Remington Ridgewell, Stormwind Keep", "Mayara Brightwing, Morgan's Vigil, Burning Steppes", false, true, "Speak with Mayara Brightwing in the Burning Steppes.", {}, "" },
            { 4764, "Doomrigger's Clasp", 60, 57, "Alliance", "Mayara Brightwing, Morgan's Vigil, Burning Steppes", "Mayara Brightwing, Morgan's Vigil, Burning Steppes", false, true, "Bring Doomrigger's Clasp to Mayara Brightwing in the Burning Steppes.", { 15861, 15860 }, "2g 70s" },
            { 4769, "Vivian Lagrave and the Darkstone Tablet", 60, 57, "Horde", "Apothecary Zinge, The Apothecarium, Undercity", "Shadowmage Vivian Lagrave, Kargath, Badlands", false, true, "Speak with Shadowmage Vivian Lagrave.", {}, "" },
            { 4768, "The Darkstone Tablet", 60, 57, "Horde", "Shadowmage Vivian Lagrave, Kargath, Badlands", "Shadowmage Vivian Lagrave, Kargath, Badlands", false, true, "Bring the Darkstone Tablet to Shadow Mage Vivian Lagrave in Kargath.", { 15861, 15860 }, "2g 70s" },
            { 5047, "Finkle Einhorn, At Your Service!", 60, 57, "Both", "From The Beast's corpse, Upper Blackrock Spire", "Malyfous Darkhammer, Everlook, Winterspring", false, true, "Talk to Malyfous Darkhammer in Everlook.", {}, "" },
            { 5160, "The Matron Protectorate", 60, 57, "Both", "Awbee, Upper Blackrock Spire", "Haleh, Mazthoril, Winterspring", false, true, "Travel to Winterspring and find Haleh. Give her Awbee's scale.", {}, "" },
        },
    },
    ["the_barrow_deeps"] = {
        e = { 2482, 0.588, 0.418 },
        b = {},
        q = {},
    },
    ["hyjal_summit"] = {
        e = { 2482, 0.89, 0.32 },
        b = {},
        q = {},
    },
    ["onyxias_lair"] = {
        e = { 1445, 0.519, 0.761 },
        b = {
            { "Onyxia", 8570, 10184, "62", { 16444, 16445, 16446, 18423 }, { [16444] = 25, [16445] = 25, [16446] = 25, [18423] = 25 } },
        },
        q = {
            { 6502, "Drakefire Amulet", 60, 50, "Alliance", "Haleh, Mazthoril, Winterspring", "Haleh, Mazthoril, Winterspring", false, true, "Obtain Blood of the Black Dragon Champion from General Drakkisath in UBRS.", { 16309 }, "Key to Onyxia's Lair", true, 6501, "Requires Jail Break! in Blackrock Depths and The Great Masquerade in Stormwind", { { 4182, "Dragonkin Menace", "Helendis Riverhorn, Morgan's Vigil", 48, { 1428, 0.854, 0.688 } }, { 4183, "The True Masters", "Helendis Riverhorn, Morgan's Vigil", 48, { 1428, 0.854, 0.688 } }, { 4184, "The True Masters", "Magistrate Solomon, Lakeshire, Redridge", 48, { 1433, 0.298, 0.446 } }, { 4185, "The True Masters", "Highlord Bolvar Fordragon, Stormwind Keep", 48, { 1453, 0.774, 0.188 } }, { 4186, "The True Masters", "Highlord Bolvar Fordragon, Stormwind Keep", 48, { 1453, 0.774, 0.188 } }, { 4223, "The True Masters", "Magistrate Solomon, Lakeshire, Redridge", 48, { 1433, 0.298, 0.446 } }, { 4224, "The True Masters", "Marshal Maxwell, Morgan's Vigil", 48, { 1428, 0.846, 0.688 } }, { 4241, "Marshal Windsor", "Marshal Maxwell, Morgan's Vigil", 48, { 1428, 0.846, 0.688 } }, { 4242, "Abandoned Hope", "Marshal Windsor, inside Blackrock Depths", 48, nil, nil, nil, nil, true }, { 4264, "A Crumpled Up Note", "A Crumpled Up Note, dropped inside Blackrock Depths", 50, nil, nil, nil, nil, true }, { 4282, "A Shred of Hope", "Marshal Windsor, inside Blackrock Depths", 50, nil, nil, nil, nil, true }, { 4322, "Jail Break!", "Marshal Windsor, inside Blackrock Depths", 50, nil, nil, nil, nil, true }, { 6402, "Stormwind Rendezvous", "Marshal Maxwell, Morgan's Vigil", 50, { 1428, 0.846, 0.688 } }, { 6403, "The Great Masquerade", "Reginald Windsor, Stormwind Gates", 50, { 1429, 0.32, 0.492 } }, { 6501, "The Dragon's Eye", "Highlord Bolvar Fordragon, Stormwind Keep", 50, { 1453, 0.774, 0.188 } }, { 6502, "Drakefire Amulet", "Haleh, Mazthoril, Winterspring", 50, { 1452, 0.544, 0.512 }, true } }, { 4182, "Dragonkin Menace", "Helendis Riverhorn, Morgan's Vigil", 48, "Alliance", { 1428, 0.854, 0.688 } } },
            { 6602, "Blood of the Black Dragon Champion", 60, 55, "Horde", "Rexxar, Desolace / Feralas", "Rexxar, Desolace / Feralas", false, true, "Slay General Drakkisath in UBRS and bring the Blood of the Black Dragon Champion to Rexxar.", { 16309 }, "Key to Onyxia's Lair", true, 6601, "Requires For The Horde!, Rexxar's Testament, and Emberstrife's Test of Skulls", { { 4903, "Warlord's Command", "Warlord Goretooth, Kargath, Badlands", 55, { 1418, 0.03, 0.476 } }, { 4941, "Eitrigg's Wisdom", "Warlord Goretooth, Kargath, Badlands", 55, { 1418, 0.03, 0.476 } }, { 4974, "For The Horde!", "Thrall, Orgrimmar", 55, { 1454, 0.32, 0.378 } }, { 6566, "What the Wind Carries", "Thrall, Orgrimmar", 55, { 1454, 0.32, 0.378 } }, { 6567, "The Champion of the Horde", "Thrall, Orgrimmar", 55, { 1454, 0.32, 0.378 } }, { 6568, "The Testament of Rexxar", "Rexxar, Desolace / Feralas", 55, { 1444, 0.448, 0.074 } }, { 6569, "Oculus Illusions", "Myranda the Hag, Sorrow Hill, Western Plaguelands", 55, { 1422, 0.508, 0.778 } }, { 6570, "Emberstrife", "Myranda the Hag, Sorrow Hill, Western Plaguelands", 55, { 1422, 0.508, 0.778 } }, { 6582, "The Test of Skulls, Scryer", "Emberstrife, Wyrmbog, Dustwallow Marsh", 55, { 1445, 0.562, 0.88 } }, { 6583, "The Test of Skulls, Somnus", "Emberstrife, Wyrmbog, Dustwallow Marsh", 55, { 1445, 0.562, 0.88 } }, { 6584, "The Test of Skulls, Chronalis", "Emberstrife, Wyrmbog, Dustwallow Marsh", 55, { 1445, 0.562, 0.88 } }, { 6585, "The Test of Skulls, Axtroz", "Emberstrife, Wyrmbog, Dustwallow Marsh", 55, { 1445, 0.562, 0.88 } }, { 6601, "Ascension...", "Emberstrife, Wyrmbog, Dustwallow Marsh", 55, { 1445, 0.562, 0.88 } }, { 6602, "Blood of the Black Dragon Champion", "Rexxar, Desolace / Feralas", 55, { 1444, 0.448, 0.074 }, true } }, { 4903, "Warlord's Command", "Warlord Goretooth, Kargath, Badlands", 55, "Horde", { 1418, 0.03, 0.476 } } },
        },
    },
}

local function decode_coords(c)
    if not c then return nil end
    return { mapID = c[1], x = c[2], y = c[3] }
end

local function decode_entrance(e)
    if not e then return nil end
    return { mapID = e[1], x = e[2], y = e[3], label = e[4], detail = e[5] }
end

local function decode_chain_step(s)
    return {
        id                = s[1],
        name              = s[2],
        pickup            = s[3],
        minLevel          = s[4],
        coords            = decode_coords(s[5]),
        isDungeonQuest    = s[6],
        acceptOnly        = s[7],
        entranceCoords    = decode_coords(s[8]),
        pickedUpInDungeon = s[9],
    }
end

local function decode_chain_start(cs)
    if not cs then return nil end
    return {
        id       = cs[1],
        name     = cs[2],
        pickup   = cs[3],
        minLevel = cs[4],
        faction  = cs[5],
        coords   = decode_coords(cs[6]),
    }
end

local function decode_boss(b)
    return {
        name      = b[1],
        displayId = b[2],
        npcID     = b[3],
        level     = b[4],
        items     = b[5],
        dropRates = b[6],
        rare      = b[7],
    }
end

local function decode_quest(q)
    local chain = nil
    if q[16] then
        chain = {}
        for i = 1, #q[16] do
            chain[i] = decode_chain_step(q[16][i])
        end
    end
    return {
        id                = q[1],
        name              = q[2],
        level             = q[3],
        minLevel          = q[4],
        faction           = q[5],
        pickup            = q[6],
        turnin            = q[7],
        pickedUpInDungeon = q[8],
        shareable         = q[9],
        objective         = q[10],
        rewardItems       = q[11],
        rewardSummary     = q[12],
        hasPrereq         = q[13],
        prereqId          = q[14],
        prereqText        = q[15],
        chain             = chain,
        chainStart        = decode_chain_start(q[17]),
        races             = q[18],
    }
end

local DUNGEON_MT = {
    __index = function(self, key)
        if key ~= 'entrance' and key ~= 'extraEntrances' and key ~= 'bosses' and key ~= 'quests' then
            return nil
        end
        local raw = RAW_DETAILS[self.id]
        if not raw then return nil end
        rawset(self, 'entrance', decode_entrance(raw.e))
        if raw.ee then
            local ext = {}
            for i = 1, #raw.ee do ext[i] = decode_entrance(raw.ee[i]) end
            rawset(self, 'extraEntrances', ext)
        end
        local bosses = {}
        for i = 1, #(raw.b or {}) do bosses[i] = decode_boss(raw.b[i]) end
        rawset(self, 'bosses', bosses)
        local quests = {}
        for i = 1, #(raw.q or {}) do quests[i] = decode_quest(raw.q[i]) end
        rawset(self, 'quests', quests)
        RAW_DETAILS[self.id] = nil
        if key == 'entrance' then return self.entrance
        elseif key == 'extraEntrances' then return self.extraEntrances
        elseif key == 'bosses' then return bosses
        else return quests end
    end
}

local function make_stubs(list)
    for i = 1, #list do setmetatable(list[i], DUNGEON_MT) end
    return list
end

sfui.dj_camelot.dungeons = make_stubs({
    { id = "hall_of_thanes", name = "Hall of Thanes", level = "13 - 18", minLevel = 13, maxLevel = 18, zone = "Dun Morogh", icon = 133738, iconStr = "Interface\\Icons\\INV_Hammer_04", category = "camelot" },
    { id = "ragefire_chasm", name = "Ragefire Chasm", level = "13 - 18", minLevel = 13, maxLevel = 18, zone = "Orgrimmar", icon = 135824, iconStr = "Interface\\Icons\\Spell_Fire_LavaSpawn", category = "classic" },
    { id = "ruins_of_lordaeron", name = "Ruins of Lordaeron", level = "15 - 20", minLevel = 15, maxLevel = 20, zone = "Tirisfal Glades", icon = 136012, iconStr = "Interface\\Icons\\INV_Misc_Bone_HumanSkull_01", category = "camelot" },
    { id = "the_deadmines", name = "The Deadmines", level = "17 - 24", minLevel = 17, maxLevel = 24, zone = "Westfall", icon = 135640, iconStr = "Interface\\Icons\\INV_Weapon_ShortBlade_05", category = "classic" },
    { id = "wailing_caverns", name = "Wailing Caverns", level = "15 - 25", minLevel = 15, maxLevel = 25, zone = "The Barrens", icon = 136015, iconStr = "Interface\\Icons\\Spell_Nature_Purge", category = "classic" },
    { id = "excavation_site_wetlands", name = "Excavation Site: Wetlands", level = "24 - 29", minLevel = 24, maxLevel = 29, zone = "Wetlands", icon = 134444, iconStr = "Interface\\Icons\\INV_Pick_02", category = "camelot" },
    { id = "shadowfang_keep", name = "Shadowfang Keep", level = "22 - 30", minLevel = 22, maxLevel = 30, zone = "Silverpine Forest", icon = 136224, iconStr = "Interface\\Icons\\Spell_Shadow_UnholyFrenzy", category = "classic" },
    { id = "blackfathom_deeps", name = "Blackfathom Deeps", level = "24 - 32", minLevel = 24, maxLevel = 32, zone = "Ashenvale", icon = 134297, iconStr = "Interface\\Icons\\INV_Misc_MonsterClaw_04", category = "classic" },
    { id = "the_stockade", name = "The Stockade", level = "24 - 32", minLevel = 24, maxLevel = 32, zone = "Stormwind City", icon = 134227, iconStr = "Interface\\Icons\\INV_Misc_Key_03", category = "classic" },
    { id = "city_of_dalaran", name = "City of Dalaran", level = "28 - 33", minLevel = 28, maxLevel = 33, zone = "Alterac Mountains", icon = 135738, iconStr = "Interface\\Icons\\Spell_Arcane_Arcane01", category = "camelot" },
    { id = "gnomeregan", name = "Gnomeregan", level = "29 - 38", minLevel = 29, maxLevel = 38, zone = "Dun Morogh", icon = 134071, iconStr = "Interface\\Icons\\INV_Gizmo_02", category = "classic" },
    { id = "razorfen_kraul", name = "Razorfen Kraul", level = "29 - 38", minLevel = 29, maxLevel = 38, zone = "The Barrens", icon = 134296, iconStr = "Interface\\Icons\\INV_Misc_MonsterClaw_03", category = "classic" },
    { id = "scarlet_monastery_graveyard", name = "Scarlet Monastery: Graveyard", level = "30 - 40", minLevel = 30, maxLevel = 40, zone = "Tirisfal Glades", icon = 134159, iconStr = "Interface\\Icons\\INV_Misc_Bone_HumanSkull_01", category = "classic" },
    { id = "scarlet_monastery_library", name = "Scarlet Monastery: Library", level = "33 - 40", minLevel = 33, maxLevel = 40, zone = "Tirisfal Glades", icon = 134423, iconStr = "Interface\\Icons\\INV_Misc_Book_09", category = "classic" },
    { id = "the_drowned_city", name = "The Drowned City", level = "35 - 40", minLevel = 35, maxLevel = 40, zone = "Stranglethorn Vale", icon = 135852, iconStr = "Interface\\Icons\\Spell_Frost_SummonWaterElemental", category = "camelot" },
    { id = "scarlet_monastery_armory", name = "Scarlet Monastery: Armory", level = "36 - 43", minLevel = 36, maxLevel = 43, zone = "Tirisfal Glades", icon = 133583, iconStr = "Interface\\Icons\\INV_Helmet_24", category = "classic" },
    { id = "scarlet_monastery_cathedral", name = "Scarlet Monastery: Cathedral", level = "38 - 45", minLevel = 38, maxLevel = 45, zone = "Tirisfal Glades", icon = 135943, iconStr = "Interface\\Icons\\Spell_Holy_PrayerOfHealing", category = "classic" },
    { id = "kroldok_stronghold", name = "Krol'dok Stronghold", level = "40 - 45", minLevel = 40, maxLevel = 45, zone = "Riverglades", icon = 134169, iconStr = "Interface\\Icons\\INV_Misc_MonsterHorn_03", category = "camelot" },
    { id = "razorfen_downs", name = "Razorfen Downs", level = "37 - 46", minLevel = 37, maxLevel = 46, zone = "The Barrens", icon = 135840, iconStr = "Interface\\Icons\\Spell_Frost_FreezingBreath", category = "classic" },
    { id = "uldaman", name = "Uldaman", level = "40 - 51", minLevel = 40, maxLevel = 51, zone = "Badlands", icon = 134376, iconStr = "Interface\\Icons\\INV_Misc_Platnumdisks", category = "classic" },
    { id = "alcaz_prison", name = "Alcaz Prison", level = "48 - 53", minLevel = 48, maxLevel = 53, zone = "Dustwallow Marsh", icon = 134237, iconStr = "Interface\\Icons\\INV_Misc_Key_03", category = "camelot" },
    { id = "zulfarrak", name = "Zul'Farrak", level = "44 - 54", minLevel = 44, maxLevel = 54, zone = "Tanaris", icon = 135502, iconStr = "Interface\\Icons\\INV_Weapon_Halberd_02", category = "classic" },
    { id = "maraudon", name = "Maraudon", level = "46 - 55", minLevel = 46, maxLevel = 55, zone = "Desolace", icon = 136018, iconStr = "Interface\\Icons\\Spell_Nature_AbolishPoison", category = "classic" },
    { id = "sunken_temple", name = "Sunken Temple", level = "50 - 60", minLevel = 50, maxLevel = 60, zone = "Swamp of Sorrows", icon = 134153, iconStr = "Interface\\Icons\\INV_Misc_Head_Dragon_01", category = "classic" },
    { id = "blackrock_depths", name = "Blackrock Depths", level = "52 - 60", minLevel = 52, maxLevel = 60, zone = "Blackrock Mountain", icon = 133739, iconStr = "Interface\\Icons\\INV_Hammer_05", category = "classic" },
    { id = "blackmaw_hold", name = "Blackmaw Hold", level = "55 - 60", minLevel = 55, maxLevel = 60, zone = "Azshara", icon = 132147, iconStr = "Interface\\Icons\\Ability_Druid_Maul", category = "camelot" },
    { id = "dire_maul_east", name = "Dire Maul: East", level = "55 - 60", minLevel = 55, maxLevel = 60, zone = "Feralas", icon = 136065, iconStr = "Interface\\Icons\\Spell_Nature_NaturesBlessing", category = "classic" },
    { id = "lower_blackrock_spire", name = "Lower Blackrock Spire", level = "55 - 60", minLevel = 55, maxLevel = 60, zone = "Blackrock Mountain", icon = 133903, iconStr = "Interface\\Icons\\INV_Misc_Gem_Bloodstone_01", category = "classic" },
    { id = "dire_maul_west", name = "Dire Maul: West", level = "56 - 60", minLevel = 56, maxLevel = 60, zone = "Feralas", icon = 136170, iconStr = "Interface\\Icons\\Spell_Shadow_ManaBurn", category = "classic" },
    { id = "dire_maul_north", name = "Dire Maul: North", level = "57 - 60", minLevel = 57, maxLevel = 60, zone = "Feralas", icon = 133374, iconStr = "Interface\\Icons\\INV_Crown_02", category = "classic" },
    { id = "scholomance", name = "Scholomance", level = "58 - 60", minLevel = 58, maxLevel = 60, zone = "Western Plaguelands", icon = 134151, iconStr = "Interface\\Icons\\INV_Misc_Bone_09", category = "classic" },
    { id = "shapers_terrace", name = "Shaper's Terrace", level = "58 - 60", minLevel = 58, maxLevel = 60, zone = "Un'Goro Crater", icon = 134077, iconStr = "Interface\\Icons\\INV_Misc_Gem_Crystal_02", category = "camelot" },
    { id = "stratholme_main", name = "Stratholme", level = "58 - 60", minLevel = 58, maxLevel = 60, zone = "Eastern Plaguelands", icon = 136143, iconStr = "Interface\\Icons\\Spell_Shadow_DeathPact", category = "classic" },
    { id = "upper_blackrock_spire", name = "Upper Blackrock Spire", level = "58 - 60", minLevel = 58, maxLevel = 60, zone = "Blackrock Mountain", icon = 134153, iconStr = "Interface\\Icons\\INV_Misc_Head_Dragon_01", category = "classic" },
})

sfui.dj_camelot.raids = make_stubs({
    { id = "the_barrow_deeps", name = "The Barrow Deeps", level = "60 (10-man)", minLevel = 60, maxLevel = 60, zone = "Mount Hyjal / Winterspring", icon = 135752, iconStr = "Interface\\Icons\\Spell_Nature_Sentinal", category = "camelot" },
    { id = "hyjal_summit", name = "Hyjal Summit", level = "60 (20-man)", minLevel = 60, maxLevel = 60, zone = "Mount Hyjal", icon = 136065, iconStr = "Interface\\Icons\\Spell_Nature_NaturesBlessing", category = "camelot" },
    { id = "onyxias_lair", name = "Onyxia's Lair", level = "60 (40-man)", minLevel = 60, maxLevel = 60, zone = "Dustwallow Marsh", icon = 134153, iconStr = "Interface\\Icons\\INV_Misc_Head_Dragon_01", category = "classic" },
})

-- Packed Quest Coordinates { mapID, x, y, label, detail, targetName } decoded lazily
local RAW_QUEST_COORDS = {
    [17] = { 1432, 0.37, 0.492, "Ghak Healtouch — Loch Modan", nil, "Ghak Healtouch" },
    [65] = { 1436, 0.563, 0.475 },
    [132] = { 1433, 0.214, 0.454, "Wiley the Black — Redridge Mountains", "Wiley the Black: Lakeshire inn, Redridge Mountains", "Wiley the Black" },
    [135] = { 1436, 0.563, 0.475, "Gryan Stoutmantle — Westfall", "Gryan Stoutmantle: Sentinel Hill, Westfall", "Gryan Stoutmantle" },
    [141] = { 1453, 0.783, 0.707, "Master Mathias Shaw — Stormwind", "Master Mathias Shaw: SI:7, Old Town, Stormwind", "Master Mathias Shaw" },
    [142] = { 1436, 0.563, 0.475, "Gryan Stoutmantle — Westfall", "Gryan Stoutmantle: Sentinel Hill, Westfall", "Gryan Stoutmantle" },
    [153] = { 1436, 0.56, 0.47 },
    [155] = { 1436, 0.557, 0.475, "Defias Traitor — Westfall", "Defias Traitor: Sentinel Hill, Westfall", "Defias Traitor" },
    [166] = { 1436, 0.564, 0.475, "Gryan Stoutmantle" },
    [167] = { 1453, 0.703, 0.408, "Wilder Thistlenettle" },
    [168] = { 1453, 0.703, 0.408, "Wilder Thistlenettle" },
    [203] = { 1434, 0.38, 0.034, "Sergeant Yohwa — Rebel Camp", "Sergeant Yohwa at the Rebel Camp, northern Stranglethorn Vale", "Sergeant Yohwa" },
    [204] = { 1434, 0.38, 0.034, "Sergeant Yohwa — Rebel Camp", "Sergeant Yohwa at the Rebel Camp, northern Stranglethorn Vale", "Sergeant Yohwa" },
    [205] = { 1434, 0.378, 0.036, "Brother Nimetz — Rebel Camp", "Brother Nimetz at the Rebel Camp, northern Stranglethorn Vale", "Brother Nimetz" },
    [207] = { 1434, 0.378, 0.036, "Brother Nimetz — Rebel Camp", "Brother Nimetz at the Rebel Camp, northern Stranglethorn Vale", "Brother Nimetz" },
    [214] = { 1436, 0.5667, 0.4735, "Scout Riell" },
    [261] = { 1443, 0.664, 0.078 },
    [275] = { 1437, 0.562, 0.406 },
    [276] = { 1437, 0.562, 0.406 },
    [277] = { 1437, 0.562, 0.406 },
    [303] = { 1437, 0.49, 0.18 },
    [356] = { 1420, 0.656, 0.602 },
    [377] = { 1431, 0.72, 0.478, "Councilman Millstipe — Darkshire" },
    [378] = { 1437, 0.496, 0.182, "Motley Garmason — Dun Modr" },
    [386] = { 1433, 0.212, 0.466, "Guard Berton — Lakeshire" },
    [387] = { 1453, 0.518, 0.693, "Warden Thelwater — The Stockade", nil, "Warden Thelwater" },
    [388] = { 1453, 0.764, 0.637, "Nikova Raskol — Old Town", nil, "Nikova Raskol" },
    [389] = { 1453, 0.577, 0.479 },
    [391] = { 1453, 0.518, 0.693, "Warden Thelwater — The Stockade", nil, "Warden Thelwater" },
    [447] = { 1421, 0.428, 0.408 },
    [450] = { 1458, 0.488, 0.692 },
    [451] = { 1421, 0.428, 0.408 },
    [463] = { 1437, 0.108, 0.596 },
    [484] = { 1437, 0.08, 0.55 },
    [544] = { 1424, 0.616, 0.208 },
    [545] = { 1424, 0.616, 0.208 },
    [629] = { 1434, 0.323, 0.277 },
    [704] = { 1432, 0.658, 0.654, "Prospector Ironband — Loch Modan", nil, "Prospector Ironband" },
    [707] = { 1455, 0.746, 0.117, "Prospector Stormpike — Ironforge", nil, "Prospector Stormpike" },
    [709] = { 1418, 0.514, 0.764, "Theldurin the Lost — Badlands", nil, "Theldurin the Lost" },
    [721] = { 1418, 0.534, 0.432, "Prospector Ryedol — Badlands", nil, "Prospector Ryedol" },
    [722] = { 1418, 0.443, 0.12, "Hammertoe Grez — Uldaman excavation (outside the instance)", "Hammertoe is in the outer excavation caves, before the instance portal" },
    [739] = { 1418, 0.509, 0.624, "Battered Dwarven Skeleton — Badlands", "Battered Dwarven Skeleton: Agmond's End, Badlands", "Battered Dwarven Skeleton" },
    [865] = { 1413, 0.628, 0.367 },
    [870] = { 1413, 0.523, 0.319 },
    [877] = { 1413, 0.523, 0.319, "Tonga Runetotem — The Barrens", "Tonga Runetotem: The Crossroads, The Barrens", "Tonga Runetotem" },
    [880] = { 1413, 0.523, 0.319, "Tonga Runetotem — The Barrens", "Tonga Runetotem: The Crossroads, The Barrens", "Tonga Runetotem" },
    [886] = { 1456, 0.786, 0.286 },
    [888] = { 1413, 0.444, 0.592 },
    [914] = { 1456, 0.753, 0.313, "Nara Wildmane" },
    [959] = { 1413, 0.639, 0.383, "Crane Operator Bigglefuzz" },
    [962] = { 1456, 0.23, 0.21, "Apothecary Zamah — Pools of Vision, Thunder Bluff", "Serpentbloom starts from Apothecary Zamah in the Pools of Vision beneath Spirit Rise" },
    [971] = { 1455, 0.5083, 0.0561, "Gerrig Bonegrip" },
    [1013] = { 1458, 0.537, 0.545, "Keeper Bel'dugur" },
    [1014] = { 1421, 0.442, 0.398, "Dalar Dawnweaver" },
    [1048] = { 1458, 0.562, 0.924, "Varimathras — Undercity", nil, "Varimathras" },
    [1049] = { 1456, 0.344, 0.472, "Sage Truthseeker — Thunder Bluff", nil, "Sage Truthseeker" },
    [1050] = { 1455, 0.74, 0.134, "Librarian Mae Paledust — Ironforge", nil, "Librarian Mae Paledust" },
    [1052] = { 1443, 0.664, 0.078 },
    [1053] = { 1424, 0.514, 0.584, "Raleigh the Devout — Hillsbrad Foothills", nil, "Raleigh the Devout" },
    [1098] = { 1421, 0.434, 0.409, "High Executor Hadrec" },
    [1100] = { 1441, 0.3, 0.24 },
    [1101] = { 1444, 0.896, 0.466, "Falfindel Waywarder — Thalanaar", nil, "Falfindel Waywarder" },
    [1102] = { 1456, 0.36, 0.59, "Auld Stonespire — Thunder Bluff", nil, "Auld Stonespire" },
    [1109] = { 1458, 0.48, 0.69, "Master Apothecary Faranell — Apothecarium", nil, "Master Apothecary Faranell" },
    [1113] = { 1458, 0.48, 0.69, "Master Apothecary Faranell — Apothecarium", nil, "Master Apothecary Faranell" },
    [1139] = { 1455, 0.764, 0.108, "Advisor Belgrum — Ironforge", nil, "Advisor Belgrum" },
    [1160] = { 1458, 0.56, 0.75 },
    [1198] = { 1457, 0.55, 0.24, "Dawnwatcher Shaedlass" },
    [1199] = { 1457, 0.55, 0.24, "Argent Guard Manados" },
    [1221] = { 1413, 0.624, 0.376, "Mebok Mizzyrix — Ratchet", nil, "Mebok Mizzyrix" },
    [1275] = { 1439, 0.383, 0.431, "Gershala Nightwhisper" },
    [1360] = { 1455, 0.742, 0.098, "Krom Stoutarm — Ironforge", nil, "Krom Stoutarm" },
    [1394] = { 1458, 0.574, 0.654, "Parqual Fintallas — Undercity", nil, "Parqual Fintallas" },
    [1424] = { 1435, 0.477, 0.548 },
    [1429] = { 1425, 0.338, 0.752 },
    [1442] = { 1439, 0.377, 0.405 },
    [1444] = { 1435, 0.477, 0.548 },
    [1445] = { 1435, 0.48, 0.55, "Fel'zerul — Swamp of Sorrows", nil, "Fel'zerul" },
    [1446] = { 1425, 0.336, 0.752, "Atal'ai Exile — The Hinterlands", nil, "Atal'ai Exile" },
    [1475] = { 1453, 0.695, 0.404, "Brohann Caskbelly — Stormwind", nil, "Brohann Caskbelly" },
    [1486] = { 1413, 0.466, 0.363, "Nalpak" },
    [1487] = { 1413, 0.466, 0.357, "Ebru" },
    [1489] = { 1413, 0.523, 0.319, "Tonga Runetotem — The Barrens", "Tonga Runetotem: The Crossroads, The Barrens", "Tonga Runetotem" },
    [1490] = { 1456, 0.786, 0.286, "Arch Druid Hamuul Runetotem — Thunder Bluff", "Arch Druid Hamuul Runetotem: Elder Rise, Thunder Bluff", "Arch Druid Hamuul Runetotem" },
    [1491] = { 1413, 0.628, 0.367, "Mebok Mizzyrix" },
    [1652] = { 1436, 0.417, 0.892, "Daphne Stilwell — southern Westfall", "Daphne Stilwell: Stilwell farm, southern Westfall", "Daphne Stilwell" },
    [1653] = { 1453, 0.505, 0.475, "Duthorian Rall — Stormwind", "Duthorian Rall: Cathedral of Light, Stormwind", "Duthorian Rall" },
    [1654] = { 1426, 0.52, 0.36 },
    [1655] = { 1432, 0.355, 0.494 },
    [1740] = { 1413, 0.493, 0.572, "Doan Karhan" },
    [1806] = { 1426, 0.52, 0.36 },
    [1838] = { 1413, 0.57, 0.3 },
    [1951] = { 1441, 0.78, 0.77 },
    [1956] = { 1445, 0.46, 0.57, "Tabetha — Dustwallow Marsh", nil, "Tabetha" },
    [2040] = { 1453, 0.63, 0.34, "Shoni the Shilent — Dwarven District, Stormwind", nil, "Shoni the Shilent" },
    [2200] = { 1455, 0.36, 0.034, "Talvash del Kissel — Ironforge", nil, "Talvash del Kissel" },
    [2202] = { 1418, 0.024, 0.46, "Jarkal Mossmeld — Badlands", nil, "Jarkal Mossmeld" },
    [2283] = { 1454, 0.594, 0.368, "Dran Droffers — Orgrimmar", nil, "Dran Droffers" },
    [2284] = { 1454, 0.594, 0.368, "Dran Droffers — Orgrimmar", nil, "Dran Droffers" },
    [2339] = { 1418, 0.024, 0.46, "Jarkal Mossmeld — Badlands", nil, "Jarkal Mossmeld" },
    [2342] = { 1458, 0.624, 0.484, "Patrick Garrett — Undercity", nil, "Patrick Garrett" },
    [2398] = { 1455, 0.746, 0.117, "Prospector Stormpike — Ironforge", nil, "Prospector Stormpike" },
    [2418] = { 1418, 0.424, 0.524, "Rigglefuzz — Badlands", nil, "Rigglefuzz" },
    [2768] = { 1446, 0.524, 0.284, "Chief Engineer Bilgewhizzle — Tanaris", nil, "Chief Engineer Bilgewhizzle" },
    [2769] = { 1455, 0.679, 0.461, "Klockmort Spannerspan — Ironforge", "Klockmort Spannerspan: Tinker Town, Ironforge", "Klockmort Spannerspan" },
    [2770] = { 1441, 0.78, 0.77, "Wizzle Brassbolts — Thousand Needles", nil, "Wizzle Brassbolts" },
    [2841] = { 1454, 0.76, 0.25, "Nogg — Valley of Honor, Orgrimmar", nil, "Nogg" },
    [2842] = { 1454, 0.756, 0.252 },
    [2843] = { 1434, 0.28, 0.77, "Scooty — Booty Bay", nil, "Scooty" },
    [2846] = { 1445, 0.46, 0.57, "Tabetha — Dustwallow Marsh", nil, "Tabetha" },
    [2864] = { 1434, 0.269, 0.772, "Krazek — upper floor", "Krazek: Booty Bay inn, upper floor", "Krazek" },
    [2865] = { 1446, 0.514, 0.268, "Tran'rek — Tanaris", nil, "Tran'rek" },
    [2922] = { 1455, 0.69, 0.5, "Tinkmaster Overspark — Tinker Town, Ironforge", nil, "Tinkmaster Overspark" },
    [2924] = { 1455, 0.67, 0.46, "Klockmort Spannerspan — Tinker Town, Ironforge", nil, "Klockmort Spannerspan" },
    [2926] = { 1426, 0.45, 0.49, "Ozzie Togglevolt — Kharanos", nil, "Ozzie Togglevolt" },
    [2928] = { 1453, 0.63, 0.34, "Shoni the Shilent — Dwarven District, Stormwind", nil, "Shoni the Shilent" },
    [2929] = { 1455, 0.68, 0.49, "High Tinker Mekkatorque — Tinker Town, Ironforge", nil, "High Tinker Mekkatorque" },
    [2930] = { 1455, 0.69, 0.48, "Master Mechanic Castpipe — Tinker Town, Ironforge", nil, "Master Mechanic Castpipe" },
    [2936] = { 1411, 0.558, 0.744, "Master Gadrin — Durotar", nil, "Master Gadrin" },
    [2948] = { 1455, 0.357, 0.04, "Talvash del Kissel — Mystic Ward, Ironforge", nil, "Talvash del Kissel" },
    [2950] = { 1454, 0.76, 0.25, "Nogg — Valley of Honor, Orgrimmar", nil, "Nogg" },
    [2962] = { 1426, 0.45, 0.49, "Ozzie Togglevolt — Kharanos", nil, "Ozzie Togglevolt" },
    [2991] = { 1419, 0.67, 0.194, "Thadius Grimshade — Blasted Lands", nil, "Thadius Grimshade" },
    [3042] = { 1446, 0.514, 0.286, "Trenton Lighthammer — Tanaris", nil, "Trenton Lighthammer" },
    [3341] = { 1458, 0.74, 0.324, "Andrew Brownell — Undercity", nil, "Andrew Brownell" },
    [3446] = { 1446, 0.526, 0.458, "Marvon Rivetseeker — Tanaris", nil, "Marvon Rivetseeker" },
    [3447] = { 1446, 0.526, 0.458, "Marvon Rivetseeker — Tanaris", nil, "Marvon Rivetseeker" },
    [3520] = { 1446, 0.67, 0.224 },
    [3527] = { 1446, 0.67, 0.224, "Yeh'kinya — Tanaris", nil, "Yeh'kinya" },
    [3528] = { 1446, 0.67, 0.224, "Yeh'kinya — Tanaris", nil, "Yeh'kinya" },
    [3636] = { 1453, 0.496, 0.448, "Archbishop Benedictus — Stormwind", nil, "Archbishop Benedictus" },
    [3765] = { 1453, 0.363, 0.674, "Argos Nightwhisper — The Park", nil, "Argos Nightwhisper" },
    [3906] = { 1418, 0.034, 0.482 },
    [3907] = { 1418, 0.034, 0.482, "Thunderheart — Badlands", nil, "Thunderheart" },
    [3981] = { 1418, 0.058, 0.474, "Galamav the Marksman — Badlands", nil, "Galamav the Marksman" },
    [4003] = { 1454, 0.32, 0.378, "Thrall — Orgrimmar", nil, "Thrall" },
    [4024] = { 1428, 0.948, 0.316, "Cyrus Therepentous — Burning Steppes", nil, "Cyrus Therepentous" },
    [4063] = { 1418, 0.258, 0.45, "Lotwil Veriatus — Badlands", nil, "Lotwil Veriatus" },
    [4081] = { 1418, 0.038, 0.475, "WANTED poster — Kargath, Badlands", nil, "WANTED" },
    [4082] = { 1418, 0.04, 0.468, "KILL ON SIGHT poster — Kargath, Badlands", nil, "KILL ON SIGHT" },
    [4123] = { 1428, 0.652, 0.238, "Maxwort Uberglint — Burning Steppes", nil, "Maxwort Uberglint" },
    [4126] = { 1426, 0.468, 0.524, "Ragnar Thunderbrew — Dun Morogh", nil, "Ragnar Thunderbrew" },
    [4128] = { 1419, 0.636, 0.206, "Enohar Thunderbrew — Blasted Lands", "Enohar Thunderbrew: Nethergarde Keep, Blasted Lands", "Enohar Thunderbrew" },
    [4132] = { 1418, 0.058, 0.474, "Warlord Goretooth — Badlands", nil, "Warlord Goretooth" },
    [4133] = { 1458, 0.501, 0.68, "Apothecary Zinge — Undercity", "Apothecary Zinge: The Apothecarium, Undercity", "Apothecary Zinge" },
    [4134] = { 1418, 0.03, 0.476, "Shadowmage Vivian Lagrave — Badlands", nil, "Shadowmage Vivian Lagrave" },
    [4136] = { 1428, 0.66, 0.22, "Yuka Screwspigot — Burning Steppes", nil, "Yuka Screwspigot" },
    [4141] = { 1449, 0.455, 0.082 },
    [4143] = { 1444, 0.45, 0.254, "Gregan Brewspewer — Feralas", nil, "Gregan Brewspewer" },
    [4145] = { 1449, 0.455, 0.082 },
    [4146] = { 1413, 0.624, 0.386, "Liv Rizzlefix — The Barrens", nil, "Liv Rizzlefix" },
    [4147] = { 1413, 0.628, 0.381 },
    [4182] = { 1428, 0.854, 0.688 },
    [4183] = { 1428, 0.854, 0.688 },
    [4184] = { 1433, 0.298, 0.446 },
    [4185] = { 1453, 0.774, 0.188 },
    [4186] = { 1453, 0.774, 0.188 },
    [4223] = { 1433, 0.298, 0.446 },
    [4224] = { 1428, 0.846, 0.688 },
    [4241] = { 1428, 0.846, 0.688, "Marshal Maxwell — Burning Steppes", nil, "Marshal Maxwell" },
    [4263] = { 1428, 0.854, 0.7, "Jalinda Sprig — Burning Steppes", nil, "Jalinda Sprig" },
    [4286] = { 1428, 0.844, 0.684, "Oralius — Burning Steppes", nil, "Oralius" },
    [4324] = { 1446, 0.67, 0.24, "Yorba Screwspigot — Tanaris", "Yorba Screwspigot: Steamwheedle Port, Tanaris", "Yorba Screwspigot" },
    [4362] = { 1455, 0.394, 0.558, "King Magni Bronzebeard — Ironforge", nil, "King Magni Bronzebeard" },
    [4701] = { 1428, 0.854, 0.688, "Helendis Riverhorn — Burning Steppes", nil, "Helendis Riverhorn" },
    [4724] = { 1418, 0.058, 0.474, "Galamav the Marksman — Badlands", nil, "Galamav the Marksman" },
    [4726] = { 1428, 0.652, 0.238 },
    [4729] = { 1428, 0.658, 0.22, "Kibler — Burning Steppes", nil, "Kibler" },
    [4734] = { 1428, 0.652, 0.238, "Tinkee Steamboil — Burning Steppes", nil, "Tinkee Steamboil" },
    [4735] = { 1428, 0.652, 0.238, "Tinkee Steamboil — Burning Steppes", nil, "Tinkee Steamboil" },
    [4764] = { 1428, 0.848, 0.69, "Mayara Brightwing — Burning Steppes", nil, "Mayara Brightwing" },
    [4766] = { 1453, 0.769, 0.478, "Count Remington Ridgewell — Stormwind Keep", "Count Remington Ridgewell: Stormwind Keep", "Count Remington Ridgewell" },
    [4768] = { 1418, 0.03, 0.476, "Shadowmage Vivian Lagrave — Badlands", nil, "Shadowmage Vivian Lagrave" },
    [4769] = { 1458, 0.501, 0.68, "Apothecary Zinge — Undercity", "Apothecary Zinge: The Apothecarium, Undercity", "Apothecary Zinge" },
    [4771] = { 1423, 0.737, 0.505, "Betina Bigglezink — Eastern Plaguelands", nil, "Betina Bigglezink" },
    [4787] = { 1446, 0.67, 0.22 },
    [4788] = { 1446, 0.668, 0.24, "Prospector Ironboot — Tanaris", nil, "Prospector Ironboot" },
    [4808] = { 1428, 0.652, 0.238 },
    [4809] = { 1452, 0.614, 0.384 },
    [4810] = { 1452, 0.614, 0.384 },
    [4862] = { 1428, 0.658, 0.22, "Kibler — Burning Steppes", nil, "Kibler" },
    [4866] = { 1428, 0.65, 0.236, "Ragged John — Burning Steppes", nil, "Ragged John" },
    [4903] = { 1418, 0.058, 0.474, "Warlord Goretooth — Badlands", nil, "Warlord Goretooth" },
    [4907] = { 1452, 0.614, 0.384 },
    [4941] = { 1418, 0.03, 0.476 },
    [4974] = { 1454, 0.32, 0.378, "Thrall — Orgrimmar", nil, "Thrall" },
    [4981] = { 1418, 0.058, 0.474, "Lexlort — Badlands", nil, "Lexlort" },
    [5081] = { 1428, 0.846, 0.688, "Marshal Maxwell — Burning Steppes", nil, "Marshal Maxwell" },
    [5102] = { 1428, 0.846, 0.688, "Marshal Maxwell — Burning Steppes", nil, "Marshal Maxwell" },
    [5127] = { 1452, 0.638, 0.738, "Lorax — Winterspring", nil, "Lorax" },
    [5212] = { 1423, 0.737, 0.505, "Betina Bigglezink — Eastern Plaguelands", nil, "Betina Bigglezink" },
    [5213] = { 1423, 0.737, 0.505, "Betina Bigglezink — Eastern Plaguelands", nil, "Betina Bigglezink" },
    [5214] = { 1423, 0.728, 0.492, "Smokey LaRue — Eastern Plaguelands", nil, "Smokey LaRue" },
    [5243] = { 1423, 0.739, 0.49, "Leonid Barthalomew the Revered — Eastern Plaguelands", nil, "Leonid Barthalomew the Revered" },
    [5247] = { 1423, 0.475, 0.168, "Aurora Skycaller — Eastern Plaguelands", nil, "Aurora Skycaller" },
    [5250] = { 1438, 0.554, 0.922, "Daryn Lightwind — Teldrassil", "Daryn Lightwind: Rut'theran Village, Teldrassil", "Daryn Lightwind" },
    [5251] = { 1423, 0.737, 0.508, "Duke Nicholas Zverenhoff — Eastern Plaguelands", nil, "Duke Nicholas Zverenhoff" },
    [5263] = { 1423, 0.737, 0.508, "Duke Nicholas Zverenhoff — Eastern Plaguelands", nil, "Duke Nicholas Zverenhoff" },
    [5281] = { 1423, 0.718, 0.544, "Caretaker Alen — Eastern Plaguelands", nil, "Caretaker Alen" },
    [5282] = { 1423, 0.109, 0.272, "Egan — Eastern Plaguelands", nil, "Egan" },
    [5341] = { 1420, 0.83, 0.714, "Alexi Barov — Tirisfal Glades", nil, "Alexi Barov" },
    [5343] = { 1422, 0.434, 0.834, "Weldon Barov — Western Plaguelands", nil, "Weldon Barov" },
    [5382] = { 1422, 0.702, 0.738, "Eva Sarkhoff — Western Plaguelands", nil, "Eva Sarkhoff" },
    [5384] = { 1422, 0.702, 0.738, "Eva Sarkhoff — Western Plaguelands", nil, "Eva Sarkhoff" },
    [5463] = { 1423, 0.739, 0.49, "Leonid Barthalomew the Revered — Eastern Plaguelands", nil, "Leonid Barthalomew the Revered" },
    [5466] = { 1422, 0.704, 0.74, "Magistrate Marduke — Western Plaguelands", nil, "Magistrate Marduke" },
    [5515] = { 1422, 0.702, 0.738, "Eva Sarkhoff — Western Plaguelands", nil, "Eva Sarkhoff" },
    [5522] = { 1428, 0.652, 0.238 },
    [5526] = { 1450, 0.516, 0.444, "Rabine Saturna — Moonglade", nil, "Rabine Saturna" },
    [5529] = { 1423, 0.737, 0.505, "Betina Bigglezink — Eastern Plaguelands", nil, "Betina Bigglezink" },
    [5531] = { 1423, 0.739, 0.49 },
    [5722] = { 1456, 0.701, 0.295, "Rahauro" },
    [5723] = { 1456, 0.701, 0.295, "Rahauro" },
    [5725] = { 1458, 0.562, 0.926, "Varimathras" },
    [5726] = { 1454, 0.32, 0.378 },
    [5727] = { 1454, 0.317, 0.378, "Thrall — Orgrimmar", "Thrall: Grommash Hold, Orgrimmar", "Thrall" },
    [5728] = { 1454, 0.32, 0.378, "Thrall" },
    [5761] = { 1454, 0.496, 0.506, "Neeru Fireblade" },
    [5848] = { 1422, 0.656, 0.754, "Artist Renfray — Western Plaguelands", nil, "Artist Renfray" },
    [5961] = { 1458, 0.58, 0.916, "Lady Sylvanas Windrunner — Undercity", nil, "Lady Sylvanas Windrunner" },
    [6141] = { 1453, 0.526, 0.432, "Brother Crowley — Stormwind", "Brother Crowley: Cathedral of Light, Stormwind", "Brother Crowley" },
    [6163] = { 1423, 0.222, 0.643, "Nathanos Blightcaller — Eastern Plaguelands", nil, "Nathanos Blightcaller" },
    [6402] = { 1428, 0.846, 0.688 },
    [6403] = { 1429, 0.32, 0.492 },
    [6501] = { 1453, 0.774, 0.188 },
    [6502] = { 1452, 0.544, 0.512, "Haleh — Winterspring", nil, "Haleh" },
    [6521] = { 1458, 0.562, 0.926, "Varimathras — Royal Quarter, Undercity" },
    [6562] = { 1442, 0.472, 0.642, "Tsunaman — Sun Rock Retreat" },
    [6563] = { 1440, 0.12, 0.34, "Je'neu Sancrea" },
    [6564] = { 1440, 0.12, 0.34 },
    [6565] = { 1440, 0.12, 0.34, "Je'neu Sancrea" },
    [6566] = { 1454, 0.32, 0.378 },
    [6567] = { 1454, 0.32, 0.378 },
    [6568] = { 1444, 0.448, 0.074 },
    [6569] = { 1422, 0.508, 0.778, "Myranda the Hag — Western Plaguelands", nil, "Myranda the Hag" },
    [6570] = { 1422, 0.508, 0.778 },
    [6582] = { 1445, 0.562, 0.88 },
    [6583] = { 1445, 0.562, 0.88 },
    [6584] = { 1445, 0.562, 0.88 },
    [6585] = { 1445, 0.562, 0.88 },
    [6601] = { 1445, 0.562, 0.88 },
    [6602] = { 1444, 0.448, 0.074, "Rexxar — Feralas", nil, "Rexxar" },
    [6626] = { 1413, 0.49, 0.948, "Myriam Moonsinger — The Barrens", nil, "Myriam Moonsinger" },
    [6821] = { 1447, 0.793, 0.737 },
    [6921] = { 1440, 0.12, 0.34, "Je'neu Sancrea" },
    [6981] = { 1413, 0.482, 0.328, "Falla Sagewind — above Wailing Caverns", "In a tent on top of the mountain above Wailing Caverns", "Falla Sagewind" },
    [7028] = { 1443, 0.62, 0.394, "Willow — Desolace", nil, "Willow" },
    [7029] = { 1443, 0.232, 0.702, "Vark Battlescar — Desolace", nil, "Vark Battlescar" },
    [7041] = { 1443, 0.684, 0.088, "Talendria — Desolace", nil, "Talendria" },
    [7044] = { 1443, 0.321, 0.64, "Cavindra — Desolace", "Cavindra: Maraudon orange-side caverns, Desolace", "Cavindra" },
    [7046] = { 1443, 0.29, 0.62 },
    [7064] = { 1443, 0.268, 0.776, "Selendra — Desolace", nil, "Selendra" },
    [7065] = { 1443, 0.638, 0.106, "Keeper Marandis — Desolace", nil, "Keeper Marandis" },
    [7067] = { 1443, 0.434, 0.848, "Centaur Pariah — Desolace", nil, "Centaur Pariah" },
    [7068] = { 1454, 0.388, 0.854, "Uthel'nay — Orgrimmar", nil, "Uthel'nay" },
    [7070] = { 1445, 0.664, 0.493, "Archmage Tervosh — Dustwallow Marsh", nil, "Archmage Tervosh" },
    [7201] = { 1418, 0.03, 0.476, "Shadowmage Vivian Lagrave — Badlands", nil, "Shadowmage Vivian Lagrave" },
    [7441] = { 1444, 0.768, 0.374, "Azj'Tordin — Feralas", nil, "Azj'Tordin" },
    [7481] = { 1444, 0.744, 0.44, "Sage Korolusk — Feralas", nil, "Sage Korolusk" },
    [7482] = { 1444, 0.31, 0.442, "Scholar Runethorn — Feralas", nil, "Scholar Runethorn" },
    [7488] = { 1444, 0.304, 0.46, "Latronicus Moonspear — Feralas", nil, "Latronicus Moonspear" },
    [7489] = { 1444, 0.76, 0.438, "Talo Thornhoof — Feralas", nil, "Talo Thornhoof" },
    [7492] = { 1458, 0.639, 0.441, "Harbinger Balthazad — Undercity (walks around)", "Harbinger Balthazad: Trade Quarter, Undercity (walks around)", "Harbinger Balthazad" },
    [7494] = { 1453, 0.564, 0.741, "Crier Goodman — Stormwind (walks around)", "Crier Goodman: Trade District, Stormwind (walks around)", "Crier Goodman" },
    [7629] = { 1428, 0.124, 0.314, "Gorzeeki Wildeyes — Burning Steppes", nil, "Gorzeeki Wildeyes" },
    [7631] = { 1428, 0.126, 0.314, "Mor'zul Bloodbringer — Burning Steppes", nil, "Mor'zul Bloodbringer" },
    [7643] = { 1453, 0.484, 0.502, "Lord Grayson Shadowbreaker — Stormwind", nil, "Lord Grayson Shadowbreaker" },
    [7647] = { 1453, 0.484, 0.502, "Lord Grayson Shadowbreaker — Stormwind", nil, "Lord Grayson Shadowbreaker" },
    [7668] = { 1454, 0.384, 0.36, "Sagorne Creststrider — Orgrimmar", nil, "Sagorne Creststrider" },
    [7701] = { 1428, 0.38, 0.28 },
    [7722] = { 1428, 0.38, 0.28 },
    [7761] = { 1428, 0.285, 0.355 },
    [7845] = { 1425, 0.78, 0.81 },
    [7849] = { 1425, 0.78, 0.81 },
    [7850] = { 1425, 0.78, 0.81 },
    [7861] = { 1425, 0.78, 0.81 },
    [7862] = { 1425, 0.78, 0.81 },
    [8232] = { 1447, 0.424, 0.426, "Ogtinc — Azshara", nil, "Ogtinc" },
    [8236] = { 1447, 0.292, 0.402, "Archmage Xylem — Azshara", nil, "Archmage Xylem" },
    [8253] = { 1447, 0.292, 0.402, "Archmage Xylem — Azshara", nil, "Archmage Xylem" },
    [8257] = { 1447, 0.424, 0.426, "Ogtinc — Azshara", nil, "Ogtinc" },
    [8413] = { 1416, 0.804, 0.668, "Bath'rah the Windwatcher — Alterac Mountains", nil, "Bath'rah the Windwatcher" },
    [8415] = { 1453, 0.484, 0.502, "Lord Grayson Shadowbreaker — Stormwind", nil, "Lord Grayson Shadowbreaker" },
    [8418] = { 1422, 0.428, 0.84, "Commander Ashlam Valorfist — Western Plaguelands", nil, "Commander Ashlam Valorfist" },
    [8422] = { 1448, 0.414, 0.448, "Impsy — Felwood", nil, "Impsy" },
    [8425] = { 1435, 0.342, 0.66, "Fallen Hero of the Horde — Swamp of Sorrows", nil, "Fallen Hero of the Horde" },
    [8945] = { 1423, 0.261, 0.113, "Anthion Harmon — outside the Stratholme main gate (needs the Ghost Revealer)", "Anthion Harmon: outside the Stratholme main gate (needs the Ghost Revealer)", "Anthion Harmon" },
    [9053] = { 1449, 0.716, 0.76, "Torwa Pathfinder — Un'Goro Crater", nil, "Torwa Pathfinder" },
    [9120] = { 1423, 0.814, 0.578 },
    [92065] = { 1447, 0.424, 0.202, "Gatekeeper Rageroar — Ursolan, Azshara", nil, "Gatekeeper Rageroar" },
    [92066] = { 1447, 0.414, 0.2, "Lorekeeper Nok — Ursolan, Azshara", nil, "Lorekeeper Nok" },
    [92069] = { 1447, 0.424, 0.426 },
    [92343] = { 1456, 0.756, 0.31 },
    [92344] = { 1457, 0.354, 0.084 },
    [92345] = { 1447, 0.1181, 0.7836 },
    [92346] = { 1447, 0.225, 0.514 },
    [92401] = { 1421, 0.445, 0.43, "Tabitha Heartweaver — The Sepulcher" },
    [92421] = { 1458, 0.579, 0.895, "Morbin Lightbane — Royal Quarter" },
    [92422] = { 1420, 0.652, 0.602, "Deathguard Kristof — southeast of Brill" },
    [92432] = { 1424, 0.483, 0.601 },
    [92434] = { 1424, 0.616, 0.208 },
    [92456] = { 1453, 0.315, 0.626, "Shylamiir — Stormwind", nil, "Shylamiir" },
    [92457] = { 1421, 0.684, 0.452, "Image of Archmage Modera — Silverpine Forest", nil, "Image of Archmage Modera" },
    [92458] = { 1421, 0.684, 0.452, "Image of Archmage Modera — Silverpine Forest", nil, "Image of Archmage Modera" },
    [92489] = { 1453, 0.488, 0.874, "High Sorcerer Andromath — Stormwind", nil, "High Sorcerer Andromath" },
    [92742] = { 1436, 0.524, 0.53 },
    [92744] = { 1436, 0.524, 0.53 },
    [92745] = { 1436, 0.524, 0.53 },
    [92747] = { 1436, 0.524, 0.53 },
    [92748] = { 1436, 0.524, 0.53 },
    [92749] = { 1453, 0.619, 0.306, "Sprite Jumpsprocket — Stormwind", "Sprite Jumpsprocket: Dwarven District, Stormwind", "Sprite Jumpsprocket" },
    [92750] = { 1453, 0.619, 0.306, "Sprite Jumpsprocket — Stormwind", "Sprite Jumpsprocket: Dwarven District, Stormwind", "Sprite Jumpsprocket" },
    [92751] = { 1453, 0.803, 0.701, "Jasper Fel — Stormwind", "Jasper Fel: SI:7, Old Town, Stormwind", "Jasper Fel" },
    [92752] = { 1453, 0.619, 0.306, "Sprite Jumpsprocket — Stormwind", "Sprite Jumpsprocket: Dwarven District, Stormwind", "Sprite Jumpsprocket" },
    [92819] = { 1436, 0.386, 0.836 },
    [93404] = { 2652, 0.699, 0.721, "Woodwyrd — Forlorn Gardens, Shen'dralas", nil, "Woodwyrd" },
    [93604] = { 2652, 0.726, 0.314, "Kog'thug the Brave — Bristleback Retreat, Shen'dralas", nil, "Kog'thug the Brave" },
    [93680] = { 1424, 0.616, 0.208 },
    [94483] = { 2548, 0.5937, 0.456 },
    [94672] = { 2548, 0.594, 0.44 },
    [94744] = { 2548, 0.594, 0.456 },
    [94745] = { 2548, 0.334, 0.38 },
    [94748] = { 2548, 0.334, 0.38 },
    [94768] = { 2548, 0.334, 0.38 },
    [94879] = { 2548, 0.666, 0.81 },
    [94881] = { 2548, 0.666, 0.81 },
    [94886] = { 2548, 0.666, 0.81 },
    [94888] = { 2548, 0.306, 0.49 },
    [94889] = { 2548, 0.306, 0.49 },
    [94890] = { 2548, 0.306, 0.49 },
    [94891] = { 2548, 0.306, 0.49 },
    [94907] = { 2548, 0.666, 0.81 },
    [94968] = { 2548, 0.594, 0.455 },
    [94972] = { 2548, 0.594, 0.44 },
    [94974] = { 2548, 0.598, 0.46 },
    [94975] = { 2548, 0.334, 0.38 },
    [94981] = { 2548, 0.644, 0.82 },
    [94982] = { 2548, 0.666, 0.81 },
    [94983] = { 2548, 0.306, 0.49 },
    [94984] = { 2548, 0.666, 0.81 },
    [94998] = { 2548, 0.666, 0.81, "Ashe Amberhall — Farholde Keep, Riverglades", nil, "Ashe Amberhall" },
    [95161] = { 1453, 0.56, 0.52 },
    [95216] = { 1458, 0.465, 0.716, "Theodore Griffs — Apothecarium" },
    [95278] = { 2548, 0.334, 0.38 },
    [95428] = { 2548, 0.644, 0.148 },
    [95432] = { 2548, 0.274, 0.37 },
    [95646] = { 1437, 0.562, 0.404, "Rethiel the Greenwarden — Wetlands", nil, "Rethiel the Greenwarden" },
    [95647] = { 1437, 0.119, 0.588 },
    [95663] = { 1417, 0.7454, 0.3563, "Zaruk — Hammerfall", "Start Dragonmaw Rumors here", "Zaruk" },
    [95682] = { 1437, 0.514, 0.592, "Deathstalker Agent — Wetlands", nil, "Deathstalker Agent" },
    [95697] = { 1454, 0.574, 0.534, "Borstan — Orgrimmar", nil, "Borstan" },
    [95748] = { 1434, 0.323, 0.277 },
    [95770] = { 1434, 0.323, 0.277 },
    [95772] = { 1433, 0.256, 0.464, "Dorin Songblade — Redridge Mountains", nil, "Dorin Songblade" },
    [95773] = { 1434, 0.322, 0.288 },
    [95775] = { 1434, 0.323, 0.277 },
    [95776] = { 1434, 0.322, 0.288 },
    [95786] = { 1434, 0.378, 0.036, "Brother Nimetz — Rebel Camp", "Brother Nimetz at the Rebel Camp, northern Stranglethorn Vale", "Brother Nimetz" },
    [95787] = { 1424, 0.506, 0.571 },
    [95788] = { 1424, 0.506, 0.571 },
    [95789] = { 1434, 0.269, 0.772 },
    [95791] = { 1434, 0.269, 0.772 },
    [95798] = { 1424, 0.506, 0.571, "Loremaster Dibbs — Southshore", "Loremaster Dibbs in Southshore, Hillsbrad Foothills", "Loremaster Dibbs" },
    [95799] = { 1424, 0.506, 0.571, "Loremaster Dibbs — Southshore", "Loremaster Dibbs in Southshore, Hillsbrad Foothills", "Loremaster Dibbs" },
    [95924] = { 1455, 0.715, 0.157, "Curator Thorius — Hall of Explorers, Ironforge", nil, "Curator Thorius" },
    [95925] = { 1455, 0.715, 0.157, "Curator Thorius — Hall of Explorers, Ironforge", nil, "Curator Thorius" },
    [95926] = { 1458, 0.488, 0.693, "Master Apothecary Faranell — Undercity", nil, "Master Apothecary Faranell" },
    [95928] = { 1412, 0.348, 0.222 },
    [96078] = { 1434, 0.323, 0.277, "Kin'weelay — Grom'gol Base Camp", "Kin'weelay at Grom'gol Base Camp, Stranglethorn Vale", "Kin'weelay" },
    [96332] = { 1445, 0.702, 0.188, "Sergeant Ulka — Alcaz Island, Dustwallow Marsh", nil, "Sergeant Ulka" },
    [96334] = { 1445, 0.702, 0.188, "Sergeant Ulka — Alcaz Island, Dustwallow Marsh", nil, "Sergeant Ulka" },
    [96381] = { 1445, 0.662, 0.452, "Sully McCleary — inn, Theramore", nil, "Sully McCleary" },
    [96390] = { 1426, 0.648, 0.585 },
    [96391] = { 1426, 0.77, 0.6 },
    [96393] = { 1426, 0.647, 0.584, "Earthseer Farsen — Gol'Bolar Quarry, Dun Morogh", nil, "Earthseer Farsen" },
    [96394] = { 1455, 0.333, 0.481, "Afadra Dunwall — top of Old Ironforge", "Top of Old Ironforge, outside the dungeon", "Afadra Dunwall" },
    [96403] = { 1455, 0.435, 0.52, "Thom Filch — Hall of Thanes portal, Ironforge", nil, "Thom Filch" },
    [96770] = { 1416, 0.154, 0.738, "Archmage Lan'dalock — Dalaran", nil, "Archmage Lan'dalock" },
    [96771] = { 1416, 0.178, 0.66 },
    [96772] = { 1416, 0.154, 0.738 },
    [96773] = { 1416, 0.154, 0.738, "Archmage Lan'dalock — Violet Hold entrance, Dalaran", nil, "Archmage Lan'dalock" },
    [96774] = { 1412, 0.325, 0.206 },
    [96775] = { 1412, 0.325, 0.206, "Mazu'kon — Mulgore", "Mazu'kon of the Earthen Ring, north-west Mulgore", "Mazu'kon" },
    [96776] = { 1412, 0.338, 0.237, "Olana Brighthoof - Skywatcher Plateau, Mulgore", "Olana Brighthoof: Camp Gev'rek, Skywatcher Plateau, Mulgore (33.8, 23.7)", "Olana Brighthoof" },
    [96800] = { 1416, 0.094, 0.626, "Magus Olvek — Alterac Mountains", nil, "Magus Olvek" },
    [96984] = { 1421, 0.684, 0.452, "Image of Archmage Modera — Silverpine Forest", nil, "Image of Archmage Modera" },
    [96986] = { 1424, 0.624, 0.204, "Melisara — Hillsbrad Foothills", nil, "Melisara" },
    [96988] = { 1458, 0.458, 0.732, "Doctor Martin Felben — Undercity", nil, "Doctor Martin Felben" },
    [97001] = { 1437, 0.64, 0.5 },
    [97002] = { 1454, 0.565, 0.452 },
    [97049] = { 1458, 0.475, 0.733, "Chemist Fuely — Undercity", nil, "Chemist Fuely" },
    [97130] = { 1416, 0.154, 0.74 },
    [97173] = { 1416, 0.1537, 0.7409 },
    [97198] = { 1412, 0.3342, 0.2259 },
    [97327] = { 1447, 0.42, 0.389, "Ekkal — Ruins of Eldarath, Azshara", nil, "Ekkal" },
    [98101] = { 1424, 0.19, 0.47 },
    [98815] = { 1437, 0.084, 0.558, "James Halloran — Wetlands", nil, "James Halloran" },
    [98823] = { 1456, 0.702, 0.336, "Bashana Runetotem — Thunder Bluff", nil, "Bashana Runetotem" },
    [98824] = { 1437, 0.388, 0.522, "Prospector Whelgar — Wetlands", nil, "Prospector Whelgar" },
    [99001] = { 1451, 0.518, 0.384 },
    [99156] = { 1420, 0.656, 0.602 },
}

local decodedQuestCoords = {}
sfui.dj_camelot.questCoords = setmetatable(decodedQuestCoords, {
    __index = function(t, k)
        local raw = RAW_QUEST_COORDS[k]
        if not raw then return nil end
        local dec = { mapID = raw[1], x = raw[2], y = raw[3], label = raw[4], detail = raw[5], targetName = raw[6] }
        t[k] = dec
        RAW_QUEST_COORDS[k] = nil
        return dec
    end,
})

function sfui.dj_camelot.GetQuestCoords(questID)
    if not questID then return nil end
    local tbl = sfui.dj_camelot.questCoords
    return tbl and tbl[questID]
end

sfui.dj_camelot.encounterBosses = {
    [161] = { "The Deadmines", "Rhahk'Zor" },
    [162] = { "The Deadmines", "Sneed" },
    [163] = { "The Deadmines", "Gilnid" },
    [164] = { "The Deadmines", "Mr. Smite" },
    [165] = { "The Deadmines", "Cookie" },
    [166] = { "The Deadmines", "Captain Greenskin" },
    [167] = { "The Deadmines", "Edwin VanCleef" },
    [219] = { "Blackfathom Deeps", "Ghamoo-ra" },
    [220] = { "Blackfathom Deeps", "Lady Sarevess" },
    [221] = { "Blackfathom Deeps", "Gelihast" },
    [222] = { "Blackfathom Deeps", "Lorgus Jett" },
    [224] = { "Blackfathom Deeps", "Old Serra'kis" },
    [225] = { "Blackfathom Deeps", "Twilight Lord Kelris" },
    [226] = { "Blackfathom Deeps", "Aku'mai" },
    [227] = { "Blackrock Depths", "High Interrogator Gerstahn" },
    [228] = { "Blackrock Depths", "Lord Roccor" },
    [229] = { "Blackrock Depths", "Houndmaster Grebmar" },
    [230] = { "Blackrock Depths", "Ring of Law" },
    [231] = { "Blackrock Depths", "Pyromancer Loregrain" },
    [232] = { "Blackrock Depths", "Lord Incendius" },
    [233] = { "Blackrock Depths", "Warder Stilgiss" },
    [234] = { "Blackrock Depths", "Fineous Darkvire" },
    [235] = { "Blackrock Depths", "Bael'Gar" },
    [236] = { "Blackrock Depths", "General Angerforge" },
    [237] = { "Blackrock Depths", "Golem Lord Argelmach" },
    [238] = { "Blackrock Depths", "Hurley Blackbreath" },
    [239] = { "Blackrock Depths", "Phalanx" },
    [240] = { "Blackrock Depths", "Ribbly Screwspigot" },
    [241] = { "Blackrock Depths", "Plugger Spazzring" },
    [242] = { "Blackrock Depths", "Ambassador Flamelash" },
    [243] = { "Blackrock Depths", "The Seven" },
    [244] = { "Blackrock Depths", "Magmus" },
    [245] = { "Blackrock Depths", "Emperor Dagran Thaurissan" },
    [267] = { "Lower Blackrock Spire", "Highlord Omokk" },
    [268] = { "Lower Blackrock Spire", "Shadow Hunter Vosh'gajin" },
    [269] = { "Lower Blackrock Spire", "War Master Voone" },
    [270] = { "Lower Blackrock Spire", "Mother Smolderweb" },
    [271] = { "Lower Blackrock Spire", "Urok Doomhowl" },
    [272] = { "Lower Blackrock Spire", "Quartermaster Zigris" },
    [273] = { "Lower Blackrock Spire", "Gizrul the Slavener" },
    [274] = { "Lower Blackrock Spire", "Halycon" },
    [275] = { "Lower Blackrock Spire", "Overlord Wyrmthalak" },
    [276] = { "Upper Blackrock Spire", "Pyroguard Emberseer" },
    [277] = { "Upper Blackrock Spire", "Solakar Flamewreath" },
    [278] = { "Upper Blackrock Spire", "Warchief Rend Blackhand" },
    [279] = { "Upper Blackrock Spire", "The Beast" },
    [280] = { "Upper Blackrock Spire", "General Drakkisath" },
    [343] = { "Dire Maul: East", "Zevrim Thornhoof" },
    [344] = { "Dire Maul: East", "Hydrospawn" },
    [345] = { "Dire Maul: East", "Lethtendris" },
    [346] = { "Dire Maul: East", "Alzzin the Wildshaper" },
    [347] = { "Dire Maul: West", "Illyanna Ravenoak" },
    [348] = { "Dire Maul: West", "Magister Kalendris" },
    [349] = { "Dire Maul: West", "Immol'thar" },
    [350] = { "Dire Maul: West", "Tendris Warpwood" },
    [361] = { "Dire Maul: West", "Prince Tortheldrin" },
    [362] = { "Dire Maul: North", "Guard Mol'dar" },
    [363] = { "Dire Maul: North", "Stomper Kreeg" },
    [364] = { "Dire Maul: North", "Guard Fengus" },
    [365] = { "Dire Maul: North", "Guard Slip'kik" },
    [366] = { "Dire Maul: North", "Captain Kromcrush" },
    [367] = { "Dire Maul: North", "Cho'Rush the Observer" },
    [368] = { "Dire Maul: North", "King Gordok" },
    [378] = { "Gnomeregan", "Viscous Fallout" },
    [379] = { "Gnomeregan", "Grubbis" },
    [380] = { "Gnomeregan", "Electrocutioner 6000" },
    [381] = { "Gnomeregan", "Crowd Pummeler 9-60" },
    [382] = { "Gnomeregan", "Mekgineer Thermaplugg" },
    [422] = { "Maraudon", "Noxxion" },
    [423] = { "Maraudon", "Razorlash" },
    [424] = { "Maraudon", "Lord Vyletongue" },
    [425] = { "Maraudon", "Celebras the Cursed" },
    [426] = { "Maraudon", "Landslide" },
    [427] = { "Maraudon", "Tinkerer Gizlock" },
    [428] = { "Maraudon", "Rotgrip" },
    [429] = { "Maraudon", "Princess Theradras" },
    [430] = { "Ragefire Chasm", "Oggleflint" },
    [431] = { "Ragefire Chasm", "Taragaman the Hungerer" },
    [432] = { "Ragefire Chasm", "Jergosh the Invoker" },
    [433] = { "Ragefire Chasm", "Bazzalan" },
    [434] = { "Razorfen Downs", "Tuten'kash" },
    [435] = { "Razorfen Downs", "Mordresh Fire Eye" },
    [436] = { "Razorfen Downs", "Glutton" },
    [437] = { "Razorfen Downs", "Amnennar the Coldbringer" },
    [439] = { "Razorfen Kraul", "Aggem Thorncurse" },
    [440] = { "Razorfen Kraul", "Death Speaker Jargba" },
    [441] = { "Razorfen Kraul", "Overlord Ramtusk" },
    [443] = { "Razorfen Kraul", "Charlga Razorflank" },
    [444] = { "Scarlet Monastery: Graveyard", "Interrogator Vishas" },
    [445] = { "Scarlet Monastery: Graveyard", "Bloodmage Thalnos" },
    [446] = { "Scarlet Monastery: Library", "Houndmaster Loksey" },
    [447] = { "Scarlet Monastery: Library", "Arcanist Doan" },
    [448] = { "Scarlet Monastery: Armory", "Herod" },
    [449] = { "Scarlet Monastery: Cathedral", "High Inquisitor Fairbanks" },
    [450] = { "Scarlet Monastery: Cathedral", "High Inquisitor Whitemane" },
    [464] = { "Shadowfang Keep", "Rethilgore" },
    [465] = { "Shadowfang Keep", "Razorclaw the Butcher" },
    [466] = { "Shadowfang Keep", "Baron Silverlaine" },
    [467] = { "Shadowfang Keep", "Commander Springvale" },
    [468] = { "Shadowfang Keep", "Odo the Blindwatcher" },
    [469] = { "Shadowfang Keep", "Fenrus the Devourer" },
    [470] = { "Shadowfang Keep", "Wolf Master Nandos" },
    [471] = { "Shadowfang Keep", "Archmage Arugal" },
    [472] = { "Stratholme: Living", "The Unforgiven" },
    [473] = { "Stratholme: Living", "Hearthsinger Forresten" },
    [474] = { "Stratholme: Living", "Timmy the Cruel" },
    [475] = { "Stratholme: Living", "Cannon Master Willey" },
    [476] = { "Stratholme: Living", "Malor the Zealous" },
    [477] = { "Stratholme: Living", "Archivist Galford" },
    [478] = { "Stratholme: Living", "Balnazzar" },
    [479] = { "Stratholme: Undead", "Baroness Anastari" },
    [480] = { "Stratholme: Undead", "Nerub'enkan" },
    [481] = { "Stratholme: Undead", "Maleki the Pallid" },
    [482] = { "Stratholme: Undead", "Magistrate Barthilas" },
    [483] = { "Stratholme: Undead", "Ramstein the Gorger" },
    [484] = { "Stratholme: Undead", "Baron Rivendare" },
    [486] = { "Sunken Temple", "Dreamscythe & Weaver" },
    [487] = { "Sunken Temple", "Dreamscythe & Weaver" },
    [488] = { "Sunken Temple", "Jammal'an the Prophet" },
    [490] = { "Sunken Temple", "Morphaz & Hazzas" },
    [491] = { "Sunken Temple", "Morphaz & Hazzas" },
    [492] = { "Sunken Temple", "Avatar of Hakkar" },
    [493] = { "Sunken Temple", "Shade of Eranikus" },
    [547] = { "Uldaman", "Revelosh" },
    [548] = { "Uldaman", "The Lost Dwarves" },
    [549] = { "Uldaman", "Ironaya" },
    [551] = { "Uldaman", "Ancient Stone Keeper" },
    [552] = { "Uldaman", "Galgann Firehammer" },
    [553] = { "Uldaman", "Grimlok" },
    [554] = { "Uldaman", "Archaedas" },
    [585] = { "Wailing Caverns", "Lady Anacondra" },
    [586] = { "Wailing Caverns", "Lord Cobrahn" },
    [587] = { "Wailing Caverns", "Kresh" },
    [588] = { "Wailing Caverns", "Lord Pythas" },
    [589] = { "Wailing Caverns", "Skum" },
    [590] = { "Wailing Caverns", "Lord Serpentis" },
    [591] = { "Wailing Caverns", "Verdan the Everliving" },
    [592] = { "Wailing Caverns", "Mutanus the Devourer" },
    [593] = { "Zul'Farrak", "Hydromancer Velratha" },
    [594] = { "Zul'Farrak", "Gahz'rilla" },
    [595] = { "Zul'Farrak", "Antu'sul" },
    [596] = { "Zul'Farrak", "Theka the Martyr" },
    [597] = { "Zul'Farrak", "Witch Doctor Zum'rah" },
    [598] = { "Zul'Farrak", "Nekrum Gutchewer" },
    [599] = { "Zul'Farrak", "Shadowpriest Sezz'ziz" },
    [600] = { "Zul'Farrak", "Chief Ukorz Sandscalp" },
    [883] = { "Razorfen Kraul", "Agathelos the Raging" },
    [2732] = { "Ragefire Chasm", "Oggleflint" },
    [2733] = { "Ragefire Chasm", "Taragaman the Hungerer" },
    [2734] = { "Ragefire Chasm", "Jergosh the Invoker" },
    [2735] = { "Ragefire Chasm", "Bazzalan" },
    [2741] = { "The Deadmines", "Rhahk'Zor" },
    [2742] = { "The Deadmines", "Sneed" },
    [2743] = { "The Deadmines", "Gilnid" },
    [2744] = { "The Deadmines", "Captain Greenskin" },
    [2745] = { "The Deadmines", "Mr. Smite" },
    [2746] = { "The Deadmines", "Cookie" },
    [2747] = { "The Deadmines", "Edwin VanCleef" },
    [2748] = { "Shadowfang Keep", "Rethilgore" },
    [2749] = { "Shadowfang Keep", "Razorclaw the Butcher" },
    [2750] = { "Shadowfang Keep", "Baron Silverlaine" },
    [2751] = { "Shadowfang Keep", "Commander Springvale" },
    [2752] = { "Shadowfang Keep", "Odo the Blindwatcher" },
    [2753] = { "Shadowfang Keep", "Fenrus the Devourer" },
    [2754] = { "Shadowfang Keep", "Wolf Master Nandos" },
    [2755] = { "Shadowfang Keep", "Archmage Arugal" },
    [2756] = { "The Stockade", "Targorr the Dread" },
    [2757] = { "The Stockade", "Kam Deepfury" },
    [2758] = { "The Stockade", "Hamhock" },
    [2759] = { "The Stockade", "Dextren Ward" },
    [2760] = { "The Stockade", "Bazil Thredd" },
    [2761] = { "Blackfathom Deeps", "Ghamoo-ra" },
    [2762] = { "Blackfathom Deeps", "Lady Sarevess" },
    [2763] = { "Blackfathom Deeps", "Gelihast" },
    [2765] = { "Blackfathom Deeps", "Old Serra'kis" },
    [2766] = { "Blackfathom Deeps", "Twilight Lord Kelris" },
    [2767] = { "Blackfathom Deeps", "Aku'mai" },
    [2773] = { "Razorfen Kraul", "Roogug" },
    [2774] = { "Razorfen Kraul", "Aggem Thorncurse" },
    [2775] = { "Razorfen Kraul", "Death Speaker Jargba" },
    [2776] = { "Razorfen Kraul", "Overlord Ramtusk" },
    [2777] = { "Razorfen Kraul", "Agathelos the Raging" },
    [2778] = { "Razorfen Kraul", "Charlga Razorflank" },
    [2780] = { "Razorfen Downs", "Tuten'kash" },
    [2781] = { "Razorfen Downs", "Plaguemaw the Rotting" },
    [2782] = { "Razorfen Downs", "Mordresh Fire Eye" },
    [2783] = { "Razorfen Downs", "Ragglesnout" },
    [2784] = { "Razorfen Downs", "Glutton" },
    [2785] = { "Razorfen Downs", "Amnennar the Coldbringer" },
    [2798] = { "Stratholme: Living", "Postmaster Malown" },
    [2801] = { "Scholomance", "Darkmaster Gandling" },
    [2802] = { "Scholomance", "Doctor Theolen Krastinov" },
    [2803] = { "Scholomance", "Instructor Malicia" },
    [2804] = { "Scholomance", "Jandice Barov" },
    [2805] = { "Scholomance", "Kirtonos the Herald" },
    [2806] = { "Scholomance", "Lady Illucia Barov" },
    [2807] = { "Scholomance", "Lord Alexei Barov" },
    [2808] = { "Scholomance", "Lorekeeper Polkelt" },
    [2809] = { "Scholomance", "Marduk Blackpool" },
    [2810] = { "Scholomance", "Ras Frostwhisper" },
    [2811] = { "Scholomance", "Rattlegore" },
    [2812] = { "Scholomance", "The Ravenian" },
    [2813] = { "Scholomance", "Vectus" },
    [2910] = { "Blackfathom Deeps", "Aku'mai" },
    [2911] = { "Blackfathom Deeps", "Twilight Lord Kelris" },
    [2912] = { "Blackfathom Deeps", "Old Serra'kis" },
    [2914] = { "Blackfathom Deeps", "Gelihast" },
    [2915] = { "Blackfathom Deeps", "Lady Sarevess" },
    [2916] = { "Blackfathom Deeps", "Ghamoo-ra" },
    [3055] = { "Scholomance", "Kormok" },
    [3062] = { "Upper Blackrock Spire", "Pyroguard Emberseer" },
    [3063] = { "Upper Blackrock Spire", "Warchief Rend Blackhand" },
    [3068] = { "Upper Blackrock Spire", "The Beast" },
    [3069] = { "Upper Blackrock Spire", "General Drakkisath" },
    [3070] = { "Upper Blackrock Spire", "Lord Valthalak" },
    [3298] = { "City of Dalaran", "Arcane Anomaly" },
    [3299] = { "City of Dalaran", "Fel Ancient" },
    [3300] = { "City of Dalaran", "Mana Devourer" },
    [3302] = { "City of Dalaran", "Unstable Sentinel" },
    [3303] = { "City of Dalaran", "Shade of the Archmage" },
    [3310] = { "City of Dalaran", "Lyn the Ignored" },
    [3311] = { "City of Dalaran", "Atrexis the Grave Knight" },
    [3315] = { "Blackmaw Hold", "Withermaw" },
    [3316] = { "Blackmaw Hold", "Impaan the Imprisoner" },
    [3322] = { "Blackmaw Hold", "Bonesnout the Unbroken" },
    [3323] = { "Blackmaw Hold", "Blackmaw Behemoth" },
    [3327] = { "Blackmaw Hold", "Elder Shaman Bloodmane" },
    [3334] = { "Blackmaw Hold", "Varrox Bleakhoof" },
    [3336] = { "Blackmaw Hold", "Unbound Spirit" },
    [3353] = { "Ruins of Lordaeron", "Witherfang" },
    [3354] = { "Ruins of Lordaeron", "Rath'mael" },
    [3357] = { "Ruins of Lordaeron", "The Abandoned" },
    [3403] = { "Alcaz Prison", "Overseer Wrex" },
    [3408] = { "Ruins of Lordaeron", "Lordaeron Captain" },
    [3409] = { "Alcaz Prison", "Blazeroar" },
    [3410] = { "Alcaz Prison", "Tidemistress Ca'zass" },
    [3411] = { "Ruins of Lordaeron", "Viktor the Vile" },
    [3412] = { "Ruins of Lordaeron", "Bjork" },
    [3415] = { "Alcaz Prison", "The Questioner" },
    [3418] = { "Alcaz Prison", "Katerina the Cleaner" },
    [3449] = { "Krol'dok Stronghold", "Nar'gurk" },
    [3450] = { "Krol'dok Stronghold", "Slavecrusher Grox" },
    [3451] = { "Krol'dok Stronghold", "Overlord Mugg" },
    [3452] = { "Krol'dok Stronghold", "Twilight Commander Zarmok" },
    [3453] = { "Krol'dok Stronghold", "War Handler Ashka" },
    [3474] = { "The Drowned City", "Zul'Alai" },
    [3475] = { "The Drowned City", "Var'Taka" },
    [3476] = { "The Drowned City", "Captain Dreadrise" },
    [3478] = { "The Drowned City", "Deathless Marrow" },
    [3479] = { "The Drowned City", "Min'loth the Serpent" },
    [3480] = { "Excavation Site: Wetlands", "Saltspine" },
    [3481] = { "Excavation Site: Wetlands", "Shadetooth" },
    [3482] = { "Excavation Site: Wetlands", "Relic Guardian" },
    [3493] = { "Hall of Thanes", "Faldrim Anvilmar" },
    [3494] = { "Hall of Thanes", "Plunder" },
    [3496] = { "Hall of Thanes", "Durgen Dirgehammer" },
    [3498] = { "Shaper's Terrace", "Titanosaur" },
    [3500] = { "Shaper's Terrace", "Thunderhoof" },
    [3501] = { "Shaper's Terrace", "Venomridge" },
    [3502] = { "Shaper's Terrace", "Nanaya" },
    [3503] = { "Shaper's Terrace", "Cinder" },
    [3505] = { "Shaper's Terrace", "Bolt" },
    [3507] = { "Shaper's Terrace", "Direhorn Matriarch" },
    [3511] = { "The Drowned City", "Primeval Elemental" },
    [3597] = { "Shaper's Terrace", "Snowtalon" },
    [3600] = { "Shaper's Terrace", "Vitrix" },
}

-- ══════════════════════════════════════════════════════════════════════════════
--  Reverse Lookup & Query Helpers
-- ══════════════════════════════════════════════════════════════════════════════

local dungeonNameCache  = nil
local itemDungeonIndex  = nil
local itemSourceCache   = {}
local questIDIndex      = nil
local questDungeonCache = {}
local dungeonByIDCache  = nil

local function NormalizeName(str)
    if not str then return "" end
    return str:lower():gsub("[^%a%d]", "")
end

local function EnsureDungeonByID()
    if dungeonByIDCache then return end
    dungeonByIDCache = {}
    for i = 1, 2 do
        local list = (i == 1) and sfui.dj_camelot.dungeons or sfui.dj_camelot.raids or {}
        for _, dungeon in ipairs(list) do
            if dungeon.id then dungeonByIDCache[dungeon.id] = dungeon end
        end
    end
end

local function BuildDungeonNameCache()
    if dungeonNameCache then return end
    dungeonNameCache = {}
    local dungeons = sfui.dj_camelot.dungeons or {}
    local raids = sfui.dj_camelot.raids or {}
    for i = 1, 2 do
        local list = (i == 1) and dungeons or raids
        for _, dungeon in ipairs(list) do
            if dungeon.id then
                dungeonNameCache[dungeon.id:lower()] = dungeon
                local normID = NormalizeName(dungeon.id)
                if normID ~= "" then
                    dungeonNameCache[normID] = dungeon
                end
            end
            if dungeon.name then
                dungeonNameCache[NormalizeName(dungeon.name)] = dungeon
            end
        end
    end
end

local function BuildItemSourceIndex()
    if itemDungeonIndex then return end
    itemDungeonIndex = {}
    for i = 1, 2 do
        local list = (i == 1) and (sfui.dj_camelot.dungeons or {}) or (sfui.dj_camelot.raids or {})
        for _, dungeon in ipairs(list) do
            local did = dungeon.id
            local raw = RAW_DETAILS[did]
            if raw and raw.b then
                for bIdx = 1, #raw.b do
                    local items = raw.b[bIdx][5]
                    if items then
                        for k = 1, #items do
                            local itemID = items[k]
                            local rawID = type(itemID) == 'table' and (itemID.id or itemID[1]) or itemID
                            local numID = tonumber(rawID)
                            if numID and not itemDungeonIndex[numID] then
                                itemDungeonIndex[numID] = { did, bIdx }
                            end
                        end
                    end
                end
            else
                local bosses = rawget(dungeon, 'bosses') or {}
                for bIdx = 1, #bosses do
                    local items = bosses[bIdx].items or {}
                    for k = 1, #items do
                        local itemID = items[k]
                        local rawID = type(itemID) == 'table' and (itemID.id or itemID[1]) or itemID
                        local numID = tonumber(rawID)
                        if numID and not itemDungeonIndex[numID] then
                            itemDungeonIndex[numID] = { did, bIdx }
                        end
                    end
                end
            end
        end
    end
end

local SOURCE_MT = {
    __index = function(self, k)
        if k == 'boss' then
            local d = self.dungeon
            local b = d and d.bosses and d.bosses[self._bIdx] or nil
            rawset(self, 'boss', b)
            return b
        end
    end
}

function sfui.dj_camelot.GetItemSource(itemID)
    if not itemID then return nil end
    local id = tonumber(itemID)
    if not id then return nil end
    local cached = itemSourceCache[id]
    if cached ~= nil then return cached or nil end
    BuildItemSourceIndex()
    local ref = itemDungeonIndex[id]
    if not ref then
        itemSourceCache[id] = false
        return nil
    end
    EnsureDungeonByID()
    local did, bIdx = ref[1], ref[2]
    local d = dungeonByIDCache[did]
    if not d then
        itemSourceCache[id] = false
        return nil
    end
    local raw = RAW_DETAILS[did]
    local bName, bDisp
    if raw and raw.b and raw.b[bIdx] then
        bName = raw.b[bIdx][1]
        bDisp = raw.b[bIdx][2]
    else
        local b = d.bosses and d.bosses[bIdx]
        bName = b and b.name
        bDisp = b and b.displayId
    end
    local entry = setmetatable({
        dungeonID     = d.id,
        dungeonName   = d.name,
        bossName      = bName,
        bossDisplayId = bDisp,
        dungeon       = d,
        _bIdx         = bIdx,
    }, SOURCE_MT)
    itemSourceCache[id] = entry
    return entry
end

function sfui.dj_camelot.GetDungeonByName(name)
    if not name or name == "" then return nil end
    BuildDungeonNameCache()
    local low = name:lower()
    if dungeonNameCache[low] then
        return dungeonNameCache[low]
    end
    local norm = NormalizeName(name)
    if dungeonNameCache[norm] then
        return dungeonNameCache[norm]
    end
    for key, d in pairs(dungeonNameCache) do
        if key:find(norm, 1, true) or norm:find(key, 1, true) then
            return d
        end
    end
    return nil
end

local function BuildQuestIDIndex()
    if questIDIndex then return end
    questIDIndex = {}
    for i = 1, 2 do
        local list = (i == 1) and (sfui.dj_camelot.dungeons or {}) or (sfui.dj_camelot.raids or {})
        for _, dungeon in ipairs(list) do
            local did = dungeon.id
            local raw = RAW_DETAILS[did]
            if raw and raw.q then
                for qIdx = 1, #raw.q do
                    local rq = raw.q[qIdx]
                    local qID = tonumber(rq[1])
                    if qID and not questIDIndex[qID] then questIDIndex[qID] = { did, qIdx } end
                    local ch = rq[16]
                    if ch then
                        for sIdx = 1, #ch do
                            local sID = tonumber(ch[sIdx][1])
                            if sID and not questIDIndex[sID] then questIDIndex[sID] = { did, qIdx, sIdx } end
                        end
                    end
                    local cs = rq[17]
                    if cs and cs[1] then
                        local csID = tonumber(cs[1])
                        if csID and not questIDIndex[csID] then questIDIndex[csID] = { did, qIdx, -1 } end
                    end
                end
            else
                local qs = rawget(dungeon, 'quests') or {}
                for qIdx = 1, #qs do
                    local q = qs[qIdx]
                    local qID = tonumber(q.id)
                    if qID and not questIDIndex[qID] then questIDIndex[qID] = { did, qIdx } end
                    if q.chain then
                        for sIdx = 1, #q.chain do
                            local sID = tonumber(q.chain[sIdx].id)
                            if sID and not questIDIndex[sID] then questIDIndex[sID] = { did, qIdx, sIdx } end
                        end
                    end
                    if q.chainStart and q.chainStart.id then
                        local csID = tonumber(q.chainStart.id)
                        if csID and not questIDIndex[csID] then questIDIndex[csID] = { did, qIdx, -1 } end
                    end
                end
            end
        end
    end
end

function sfui.dj_camelot.GetQuestDungeon(questID)
    if not questID then return nil end
    local id = tonumber(questID)
    if not id then return nil end
    local cached = questDungeonCache[id]
    if cached ~= nil then return cached or nil end
    BuildQuestIDIndex()
    local ref = questIDIndex[id]
    if not ref then
        questDungeonCache[id] = false
        return nil
    end
    EnsureDungeonByID()
    local d = dungeonByIDCache[ref[1]]
    local q = d and d.quests and d.quests[ref[2]]
    if not (d and q) then
        questDungeonCache[id] = false
        return nil
    end
    local s = nil
    if ref[3] then
        s = (ref[3] == -1) and q.chainStart or (q.chain and q.chain[ref[3]])
    end
    local entry = { dungeon = d, quest = q, step = s }
    questDungeonCache[id] = entry
    return entry
end

function sfui.dj_camelot.IsDungeonQuest(questID)
    if not questID then return false end
    local id = tonumber(questID)
    if not id then return false end
    BuildQuestIDIndex()
    return questIDIndex[id] ~= nil
end
