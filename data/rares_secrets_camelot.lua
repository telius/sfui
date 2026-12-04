local addonName, addon = ...
---@diagnostic disable: undefined-global, undefined-field
sfui = sfui or {}
sfui.rares_secrets = sfui.rares_secrets or {}

-- ══════════════════════════════════════════════════════════════════════════════
--  sfui/data/rares_secrets_camelot.lua
--  Secret Questlines & Multi-Step Discoveries for Camelot / Classic Forever.
-- ══════════════════════════════════════════════════════════════════════════════

local ARATHI        = 1417
local ASHENVALE     = 1440
local AZSHARA       = 1447
local BARRENS       = 1413
local DARKSHORE     = 1439
local DUSKWOOD      = 1431
local DUSTWALLOW    = 1445
local FERALAS       = 1444
local HILLSBRAD     = 1424
local HYJAL         = 2482
local LOCH_MODAN    = 1432
local ORGRIMMAR     = 1454
local SHENDRALAS    = 2652
local STONETALON    = 1442
local STORMWIND     = 1453
local STRANGLETHORN = 1434
local SWAMP         = 1435
local WESTFALL      = 1436
local WETLANDS      = 1437
local WINTERSPRING  = 1452
local ZEPHRAS       = 2521

sfui.rares_secrets.chains = {
    {
        id = "dawnwaker",
        name = "dawn waker (eluvi'ana)",
        icon = "Interface\\Icons\\INV_Sword_39",
        linear = true,
        reward = "eluvi'ana sword first, followed by eluvi'tor; final continuation remains open.",
        requirement = "both continents; later stages require level 45-56 and a five-player group.",
        unsolved = "continues beyond prince tortheldrin, but the final step is not solved yet; keep all chain items.",
        steps = {
            {
                name = "fallen night watch guard",
                item = 280612,
                questDone = { 98372, 99267 },
                text = "locate the slain guard along duskwood roads (or inside the addle's stead farmhouse), accept and turn in an unfortunate end for the night watchman's torch.",
                pins = {
                    { DUSKWOOD, 0.209, 0.344 },
                    { DUSKWOOD, 0.237, 0.334 },
                    { DUSKWOOD, 0.170, 0.548 },
                    { DUSKWOOD, 0.218, 0.726 },
                    { DUSKWOOD, 0.300, 0.674 },
                    { DUSKWOOD, 0.478, 0.594 },
                    { DUSKWOOD, 0.459, 0.783 },
                    { DUSKWOOD, 0.661, 0.340 },
                    { DUSKWOOD, 0.688, 0.697 },
                },
            },
            {
                name = "ancient heirloom",
                item = 264908,
                text = "skyborne earn this ring from coming of age in thendal village; all other races can loot it on an upper floor inside a village building.",
                pins = {
                    { ZEPHRAS, 0.417, 0.234 },
                },
            },
            {
                name = "ancient hilt",
                item = 272313,
                text = "activate the night watchman's torch near the rear of ruins of ban'aethal to uncover the ancient hilt (watch out for world boss altairus).",
                pins = {
                    { ZEPHRAS, 0.581, 0.241 },
                },
            },
            {
                name = "ealaane nimbuswalker",
                item = 282315,
                questDone = 93161,
                text = "deliver the hilt to ealaane nimbuswalker to receive the usable ancient hilt.",
                pins = {
                    { ZEPHRAS, 0.659, 0.744 },
                },
            },
            {
                name = "ancient skyborne blade",
                item = 264501,
                quest = 97029,
                text = "pick up the glowing blue blade at one of its zephras isle spawn locations to begin the eluvi'ana quest.",
                pins = {
                    { ZEPHRAS, 0.489, 0.727 },
                    { ZEPHRAS, 0.475, 0.715 },
                    { ZEPHRAS, 0.504, 0.443 },
                    { ZEPHRAS, 0.663, 0.432 },
                    { ZEPHRAS, 0.599, 0.822 },
                },
            },
            {
                name = "ealaane nimbuswalker",
                item = 276188,
                questDone = 97029,
                text = "turn the blade in to ealaane nimbuswalker to claim eluvi'ana.",
                pins = {
                    { ZEPHRAS, 0.659, 0.744 },
                },
            },
            {
                name = "fathom stone",
                where = "blackfathom deeps (for horde)",
                text = "alliance: gather 20 mathystral amulet fragments from stormscale naga around mathystra, assemble the amulet, and summon baron marinous (lvl 21 elite) here. horde: summon baron aquanis at the fathom stone inside blackfathom deeps.",
                pins = {
                    { DARKSHORE, 0.590, 0.226, faction = "Alliance" },
                },
            },
            {
                name = "befouled water globe",
                item = 282337,
                text = "alliance: hand baron marinous's clouded water globe to onu, then ask for it back. horde: hand the strange water globe to je'neu sancrea, then ask for it back.",
                pins = {
                    { DARKSHORE, 0.436, 0.764, name = "onu", faction = "Alliance" },
                    { ASHENVALE, 0.116, 0.342, name = "je'neu sancrea", faction = "Horde" },
                },
            },
            {
                name = "highborne spirit",
                text = "equip the ancient heirloom and carry the water globe to zoram strand to speak with the highborne spirit about athrikus narassin.",
                pins = {
                    { ASHENVALE, 0.157, 0.193 },
                },
            },
            {
                name = "tower of althalaxx",
                item = 282404,
                text = "ascend the tower and defeat athrikus narassin for the azsharan key, then unlock narassin's strongbox for narassin's tome.",
                pins = {
                    { DARKSHORE, 0.564, 0.265 },
                },
            },
            {
                name = "highborne spirit",
                text = "return narassin's tome to the highborne spirit at zoram strand to be directed toward the shen'dralar.",
                pins = {
                    { ASHENVALE, 0.157, 0.193 },
                },
            },
            {
                name = "mordent evenshade",
                text = "present the tome, hilt, eluvi'ana, and globe to mordent evenshade for the three-reagent list needed to forge eluvi'tor; speak with him before farming tears.",
                pins = {
                    { SHENDRALAS, 0.352, 0.466 },
                },
            },
            {
                name = "star of elune",
                item = 282548,
                text = "at the ruins of isildien vault, four players wearing the ancient heirloom activate the four hidden switches within ~15 seconds while a fifth interacts with the vault.",
                pins = {
                    { FERALAS, 0.585, 0.716, name = "isildien vault" },
                    { FERALAS, 0.585, 0.710, name = "hidden switch" },
                    { FERALAS, 0.573, 0.717, name = "hidden switch" },
                    { FERALAS, 0.597, 0.720, name = "hidden switch" },
                    { FERALAS, 0.611, 0.736, name = "hidden switch" },
                },
            },
            {
                name = "abyssal chest",
                item = 282547,
                text = "loot the submerged chest for the abyssal mote (requires completing the kirith the damned and azsharite chains around level 45).",
                pins = {
                    { AZSHARA, 0.660, 0.541 },
                },
            },
            {
                name = "tears of anguish",
                item = 282431,
                text = "collect 20 tears of anguish from anguished and suffering highborne (lvl 55-56) around frozen lake kel'theril (ring not required).",
                pins = {
                    { WINTERSPRING, 0.536, 0.432 },
                },
            },
            {
                name = "shrine of coalescence",
                item = 282699,
                text = "use the befouled water globe from your bag alongside the star, mote, and 20 tears to channel the cleansed water globe.",
                pins = {
                    { HYJAL, 0.727, 0.372 },
                },
            },
            {
                name = "mordent evenshade",
                text = "bring everything back to mordent evenshade, who points you to prince tortheldrin.",
                pins = {
                    { SHENDRALAS, 0.352, 0.466 },
                },
            },
            {
                name = "prince tortheldrin",
                where = "dire maul west (dungeon)",
                text = "located at the end of dire maul west; requires honored standing with his court before he discusses eluvi'ana and eluvi'tor.",
            },
        },
    },
    {
        id = "sleepingbag",
        name = "cozy sleeping bag",
        icon = "Interface\\Icons\\Spell_Nature_Sleep",
        rewardItem = 211527,
        linear = true,
        reward = "cozy sleeping bag (+3% bonus xp buff for 2h) plus two 12-slot bags along the trail.",
        requirement = "level 14+, both factions; every step uses clickable world objects.",
        steps = {
            {
                name = "burned-out remains",
                text = "inspect the smoldering wagon/tower wreckage and pick up the starting note quest.",
                pins = {
                    { WESTFALL, 0.370, 0.500, faction = "Alliance", quest = 79008 },
                    { BARRENS, 0.460, 0.740, faction = "Horde", quest = 79007 },
                },
            },
            {
                name = "nailed plank",
                quest = 79192,
                text = "turn in the note quest at the opposite faction's wreckage and accept stepping stones.",
                pins = {
                    { BARRENS, 0.460, 0.740, faction = "Alliance" },
                    { WESTFALL, 0.370, 0.500, faction = "Horde" },
                },
            },
            {
                name = "pocket litter",
                quest = 79980,
                text = "follow the hidden mountain trail northeast of sun rock retreat up to the abandoned camp and click the pocket litter box to accept scramble.",
                pins = {
                    { STONETALON, 0.509, 0.523, name = "mountain trailhead" },
                    { STONETALON, 0.406, 0.524, name = "abandoned camp" },
                },
            },
            {
                name = "mound of dirt",
                quest = 79974,
                text = "climb the slope north of camp, hop across onto the ledge, and click the dirt mound for wet job.",
                pins = {
                    { STONETALON, 0.396, 0.498 },
                },
            },
            {
                name = "carved figurine",
                quest = 79975,
                text = "drop onto the stone eagle statues on the northern wetlands face of stonewrought dam and click the figurine for eagle's fist.",
                pins = {
                    { LOCH_MODAN, 0.494, 0.129 },
                },
            },
            {
                name = "messenger bag",
                quest = 79976,
                text = "walk up the tilted cart into thoradin's wall from hillsbrad, go under the netting, and click the hanging bag outside on the right for this must be the place.",
                pins = {
                    { HILLSBRAD, 0.873, 0.496 },
                },
            },
            {
                name = "hastily rolled-up satchel",
                questDone = 79976,
                text = "loot the satchel resting directly beneath the hanging messenger bag to receive the cozy sleeping bag.",
                pins = {
                    { HILLSBRAD, 0.873, 0.496, name = "thoradin's wall (hillsbrad side)" },
                    { ARATHI, 0.224, 0.728, name = "thoradin's wall (arathi side)" },
                },
            },
        },
    },
    {
        id = "alcaz",
        name = "alcaz operative toy",
        icon = "Interface\\Icons\\INV_Misc_Bandana_03",
        rewardItem = 279471,
        linear = true,
        repeats = true,
        reward = "alcaz operative insignia toy (10-minute defias operative disguise).",
        requirement = "level 48+; takes six fractured insignia (one earned per run; tradeable).",
        steps = {
            {
                name = "mason connery",
                where = "alcaz prison (dungeon)",
                quest = 96335,
                text = "clear up to mason connery at the end while leaving the questioner alive, then speak with mason for the man in the iron chains.",
            },
            {
                name = "the questioner",
                where = "alcaz prison (dungeon)",
                quest = 96337,
                text = "defeat the questioner to loot the ornate shackle key and return to mason for more valuable than gold (reset if the questioner died early).",
            },
            {
                name = "connery's trunk",
                item = 274041,
                text = "check the loose corner floorboard in the middle upstairs room of the moonbrook inn to loot the document box (keep it).",
                pins = {
                    { WESTFALL, 0.434, 0.678 },
                },
            },
            {
                name = "state secrets",
                item = 279450,
                count = 6,
                text = "turn in the document box for a fractured insignia and repeat until you hold six (step marks complete once six are in hand).",
                pins = {
                    { STORMWIND, 0.788, 0.708, name = "renzik \"the shiv\"", faction = "Alliance" },
                    { ORGRIMMAR, 0.324, 0.360, name = "nazgrel", faction = "Horde" },
                    { STRANGLETHORN, 0.284, 0.758, name = "rix xizzix (booty bay)" },
                },
            },
            {
                name = "fractured insignia",
                where = "your bags",
                text = "with six fractured insignia gathered, use one in your bag to combine them into the toy.",
            },
        },
    },
    {
        id = "scarletbanner",
        name = "scarlet banner",
        icon = "Interface\\Icons\\INV_Misc_Token_ScarletCrusade",
        rewardItem = 278030,
        linear = false,
        reward = "scarlet banner reusable camp object (lasts 15 min, 1h cooldown).",
        requirement = "visit three world graves in any order, then finish inside scarlet monastery.",
        steps = {
            {
                name = "arathi echo",
                item = 215427,
                text = "loot the grave tucked behind the large northern barn at go'shek farm.",
                pins = {
                    { ARATHI, 0.622, 0.540 },
                },
            },
            {
                name = "theramore echo",
                item = 215428,
                text = "loot the grave inside theramore's cemetery just past the bridge outside town.",
                pins = {
                    { DUSTWALLOW, 0.636, 0.424 },
                },
            },
            {
                name = "swamp echo",
                item = 215425,
                text = "loot the grave next to a tree at splinterspear junction near the deadwind pass road.",
                pins = {
                    { SWAMP, 0.168, 0.537 },
                },
            },
            {
                name = "graveyard echo",
                item = 215426,
                where = "scarlet monastery: graveyard",
                text = "halfway through the outdoor graveyard on the left, loot the grave inside a fenced plot near the southern mausoleum.",
            },
            {
                name = "the four statues",
                where = "scarlet monastery: library",
                text = "beyond the first boss toward arcanist doan, pass an alcove on the left and enter the next right hall; activate the statues in order: warrior = swamp, mage = arathi, paladin = theramore, priest = graveyard (wrong order requires instance reset; echoes remain).",
            },
            {
                name = "scarlet banner",
                item = 278030,
                where = "scarlet monastery: library",
                text = "loot the scarlet banner that spawns in the center of the statue chamber.",
            },
        },
    },
    {
        id = "bloodymap",
        name = "bloody map",
        icon = "Interface\\Icons\\INV_Misc_Map02",
        faction = "Horde",
        rewardItem = 271745,
        linear = true,
        reward = "bloody map quest reward item and a selection of bracers.",
        requirement = "horde, level 24+.",
        steps = {
            {
                name = "zaruk",
                quest = 95663,
                text = "speak with zaruk at the foot of the stairs in hammerfall to pick up dragonmaw rumors.",
                pins = {
                    { ARATHI, 0.740, 0.360 },
                },
            },
            {
                name = "mountain ascent path",
                text = "cross thandol span south past dun modr and take the new uphill trail beside the meeting stone near thelgen rock.",
                pins = {
                    { WETLANDS, 0.523, 0.660 },
                },
            },
            {
                name = "deathstalker agent",
                quest = 95682,
                text = "on the ridge overlooking the dragonmaw camp, turn in dragonmaw rumors and pick up open the maw.",
                pins = {
                    { WETLANDS, 0.514, 0.592 },
                },
            },
            {
                name = "dragonmaw dispatch",
                item = 284844,
                where = "excavation site: wetlands (dungeon)",
                text = "slay 2 dragonmaw saboteurs and 4 dragonmaw warders inside the instance, then loot the dragonmaw dispatch.",
            },
            {
                name = "deathstalker agent",
                questDone = 95682,
                text = "report back to the deathstalker agent to turn in open the maw and claim the bloody map.",
                pins = {
                    { WETLANDS, 0.514, 0.592 },
                },
            },
        },
    },
}
