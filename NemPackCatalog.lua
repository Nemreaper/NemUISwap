-- NemPackCatalog.lua
-- Master Nem UI addon catalog (69 retail entries) and profile tiers (core, optional, personal, archived).
-- Loaded before NemUISetupUI.lua in both Retail and Forever TOCs.

local _, ns = ...

local Catalog = {}
ns.PackCatalog = Catalog

-------------------------------------------------------------------------------
-- Master Addon Catalog (70 addons)
-------------------------------------------------------------------------------
Catalog.ALL_ADDONS = {
    -- Core UI & Nem: Alerts (Tab 2 & Tab 3 shared - 24 addons)
    { folder = "EnhanceQoL", title = "Enhance QoL Core", tab = "core", section = "core", hasProfile = true, url = "https://www.curseforge.com/projects/1076354" },
    { folder = "Chattynator", title = "Chattynator", tab = "core", section = "core", hasProfile = true, url = "https://www.curseforge.com/projects/1273281" },
    { folder = "MiniAuras", title = "MiniAuras", tab = "core", section = "core", hasProfile = true, url = "https://www.curseforge.com/projects/1439482" },
    { folder = "NemDpsAlerts", title = "Nem: DPS Alerts", tab = "core", section = "core", hasProfile = true, url = "https://www.curseforge.com/projects/1687081" },
    { folder = "NemHealerAlerts", title = "Nem: Healer Alerts", tab = "core", section = "core", hasProfile = true, url = "https://www.curseforge.com/projects/1501031" },
    { folder = "NemPetAlerts", title = "Nem: Pet Alerts", tab = "core", section = "core", hasProfile = true, url = "https://www.curseforge.com/projects/1480244" },
    { folder = "NemTankAlerts", title = "Nem: Tank Alerts", tab = "core", section = "core", hasProfile = true, url = "https://www.curseforge.com/projects/1687083" },
    { folder = "FrameColor", title = "FrameColor", tab = "core", section = "core", hasProfile = true, url = "https://www.curseforge.com/projects/693720" },
    { folder = "HealthBarColor", title = "HealthBarColor", tab = "core", section = "core", hasProfile = true, url = "https://www.curseforge.com/projects/682398" },
    { folder = "Masque", title = "Masque", tab = "core", section = "core", hasProfile = true, url = "https://www.curseforge.com/projects/13592" },
    { folder = "Masque_RetinaReborn", title = "Masque: RetinaReborn", tab = "core", section = "core", hasProfile = false, url = "https://www.curseforge.com/projects/415741" },
    { folder = "Masque_Serenity", title = "Masque: Serenity", tab = "core", section = "core", hasProfile = false, url = "https://www.curseforge.com/projects/13601" },
    { folder = "MasqueBlizzBars", title = "Masque Blizzard Bars", tab = "core", section = "core", hasProfile = false, url = "https://www.curseforge.com/projects/694481" },
    { folder = "BlizzBuffsFacade", title = "Masque Skinner: Blizz Buffs", tab = "core", section = "core", hasProfile = false, url = "https://www.curseforge.com/projects/27778" },
    { folder = "SharedMedia", title = "SharedMedia", tab = "core", section = "core", hasProfile = false, url = "https://www.curseforge.com/projects/14638" },
    { folder = "MiniOvershields", title = "MiniOvershields", tab = "core", section = "core", hasProfile = false, url = "https://www.curseforge.com/projects/1429179" },
    { folder = "OPie", title = "OPie", tab = "core", section = "core", hasProfile = true, url = "https://www.curseforge.com/projects/19406" },
    { folder = "Baganator", title = "Baganator", tab = "core", section = "core", hasProfile = true, url = "https://www.curseforge.com/projects/914482" },
    { folder = "Syndicator", title = "Syndicator", tab = "core", section = "core", hasProfile = false, url = "https://www.curseforge.com/projects/988370" },
    { folder = "Myslot", title = "Myslot", tab = "core", section = "core", hasProfile = true, url = "https://www.curseforge.com/projects/48863" },
    { folder = "MacroToolkit", title = "Macro Toolkit", tab = "core", section = "core", hasProfile = true, url = "https://www.curseforge.com/projects/47117" },
    { folder = "TalentLoadoutsEx", title = "Talent Loadout Ex", tab = "core", section = "core", hasProfile = true, url = "https://www.curseforge.com/projects/730873" },
    { folder = "TalentTreeTweaks", title = "Talent Tree Tweaks", tab = "core", section = "core", hasProfile = true, url = "https://www.curseforge.com/projects/678792" },
    { folder = "AdvancedInterfaceOptions", title = "Advanced Interface Options", tab = "core", section = "core", hasProfile = false, url = "https://www.curseforge.com/projects/99982" },

    -- PvE Dungeons & Raids (Tab 2 specific - 9 addons)
    { folder = "BigWigs", title = "BigWigs", tab = "pve", section = "pve_dungeons", hasProfile = true, url = "https://www.curseforge.com/projects/2382" },
    { folder = "LittleWigs", title = "LittleWigs", tab = "pve", section = "pve_dungeons", hasProfile = false, url = "https://www.curseforge.com/projects/4383" },
    { folder = "Platynator", title = "Platynator", tab = "pve", section = "pve_dungeons", hasProfile = true, url = "https://www.curseforge.com/projects/1361299" },
    { folder = "WarpDeplete", title = "WarpDeplete", tab = "pve", section = "pve_dungeons", hasProfile = true, url = "https://www.curseforge.com/projects/460155" },
    { folder = "CooldownManagerCentered", title = "Cooldown Manager Centered", tab = "pve", section = "pve_dungeons", hasProfile = true, url = "https://www.curseforge.com/projects/1393605" },
    { folder = "!WilduTools", title = "!WilduTools", tab = "pve", section = "pve_dungeons", hasProfile = true, url = "https://www.curseforge.com/projects/1386859" },
    { folder = "KeystoneLoot", title = "KeystoneLoot", tab = "pve", section = "pve_dungeons", hasProfile = true, url = "https://www.curseforge.com/projects/879797" },
    { folder = "RaiderIO", title = "Raider.IO", tab = "pve", section = "pve_dungeons", hasProfile = true, url = "https://www.curseforge.com/projects/279257" },
    { folder = "PremadeGroupsFilter", title = "Premade Groups Filter", tab = "pve", section = "pve_dungeons", hasProfile = true, url = "https://www.curseforge.com/projects/102896" },

    -- PvP Arenas & Battlegrounds (Tab 3 specific - 8 addons)
    { folder = "sArena_Reloaded", title = "sArena Reloaded", tab = "pvp", section = "pvp_arenas", hasProfile = true, url = "https://www.curseforge.com/projects/1351104" },
    { folder = "BattleGroundEnemiesFixed", title = "BattleGroundEnemiesFixed", tab = "pvp", section = "pvp_arenas", hasProfile = true, url = "https://www.curseforge.com/projects/1444858" },
    { folder = "BetterBlizzPlates", title = "BetterBlizzPlates", tab = "pvp", section = "pvp_arenas", hasProfile = true, url = "https://www.curseforge.com/projects/913377" },
    { folder = "BetterBlizzFrames", title = "BetterBlizzFrames", tab = "pvp", section = "pvp_arenas", hasProfile = true, url = "https://www.curseforge.com/projects/940950" },
    { folder = "FrameSort", title = "FrameSort", tab = "pvp", section = "pvp_arenas", hasProfile = true, url = "https://www.curseforge.com/projects/709847" },
    { folder = "Capping", title = "Capping", tab = "pvp", section = "pvp_arenas", hasProfile = true, url = "https://www.curseforge.com/projects/20143" },
    { folder = "BattlegroundWinConditions", title = "Battleground Win Conditions", tab = "pvp", section = "pvp_arenas", hasProfile = true, url = "https://www.curseforge.com/projects/932307" },
    { folder = "MiniTabTarget", title = "MiniTabTarget", tab = "pvp", section = "pvp_arenas", hasProfile = true, url = "https://www.curseforge.com/projects/1418962" },

    -- Bonus: World & Quests (Tab 4 - 8 addons)
    { folder = "Plumber", title = "Plumber", tab = "bonus", section = "bonus_world", hasProfile = true, url = "https://www.curseforge.com/projects/888580" },
    { folder = "DialogueUI", title = "Dialogue UI", tab = "bonus", section = "bonus_world", hasProfile = true, url = "https://www.curseforge.com/projects/989270" },
    { folder = "WaypointUI", title = "Waypoint UI", tab = "bonus", section = "bonus_world", hasProfile = true, url = "https://www.curseforge.com/projects/1275146" },
    { folder = "WorldQuestTracker", title = "World Quest Tracker", tab = "bonus", section = "bonus_world", hasProfile = true, url = "https://www.curseforge.com/projects/100610" },
    { folder = "Falcon", title = "Skyriding Falcon", tab = "bonus", section = "bonus_world", hasProfile = true, url = "https://www.curseforge.com/projects/1403108" },
    { folder = "CityGuide", title = "City Guide", tab = "bonus", section = "bonus_world", hasProfile = true, url = "https://www.curseforge.com/projects/1361657" },
    { folder = "TeleportMenu", title = "Teleport Menu", tab = "bonus", section = "bonus_world", hasProfile = false, url = "https://www.curseforge.com/projects/1087836" },
    { folder = "APR", title = "Azeroth Pilot Reloaded", tab = "bonus", section = "bonus_world", hasProfile = true, url = "https://www.curseforge.com/projects/618667" },

    -- Bonus: Interface & Tooltips (Tab 4 - 10 addons)
    { folder = "BetterCharacterPanel", title = "BetterCharacterPanel", tab = "bonus", section = "bonus_interface", hasProfile = false, url = "https://www.curseforge.com/projects/419433" },
    { folder = "TrueStatValues", title = "True Stat Values", tab = "bonus", section = "bonus_interface", hasProfile = true, url = "https://www.curseforge.com/projects/437378" },
    { folder = "HarreksAdvancedTooltips", title = "Harreks Advanced Tooltips", tab = "bonus", section = "bonus_interface", hasProfile = true, url = "https://www.curseforge.com/projects/973046" },
    { folder = "idTip", title = "idTip", tab = "bonus", section = "bonus_interface", hasProfile = true, url = "https://www.curseforge.com/projects/24541" },
    { folder = "MinimapButtonButton", title = "MinimapButtonButton", tab = "bonus", section = "bonus_interface", hasProfile = true, url = "https://www.curseforge.com/projects/446096" },
    { folder = "MovableLFGEye", title = "Movable LFG Eye", tab = "bonus", section = "bonus_interface", hasProfile = true, url = "https://www.curseforge.com/projects/1397310" },
    { folder = "MiniHider", title = "MiniHider", tab = "bonus", section = "bonus_interface", hasProfile = true, url = "https://www.curseforge.com/projects/1420904" },
    { folder = "MiniRangeFader", title = "MiniRangeFader", tab = "bonus", section = "bonus_interface", hasProfile = true, url = "https://www.curseforge.com/projects/1447128" },
    { folder = "MiniCombatNotifier", title = "MiniCombatNotifier", tab = "bonus", section = "bonus_interface", hasProfile = true, url = "https://www.curseforge.com/projects/1421099" },
    { folder = "Simulationcraft", title = "Simulationcraft", tab = "bonus", section = "bonus_interface", hasProfile = false, url = "https://www.curseforge.com/projects/82745" },

    -- Bonus: Economy & Professions (Tab 4 - 2 addons)
    { folder = "Auctionator", title = "Auctionator", tab = "bonus", section = "bonus_economy", hasProfile = true, url = "https://www.curseforge.com/projects/6124" },
    { folder = "VendorFilter", title = "Vendor Filter", tab = "bonus", section = "bonus_economy", hasProfile = true, url = "https://www.curseforge.com/projects/1366459" },

    -- Bonus: PvE & PvP Companions (Tab 4 - 8 addons)
    { folder = "PVPHUB", title = "PVPHUB", tab = "bonus", section = "bonus_companions", hasProfile = false, url = "https://www.curseforge.com/projects/1278845" },
    { folder = "RCT", title = "Hated Crate Tracker", tab = "bonus", section = "bonus_companions", hasProfile = false, url = "https://www.curseforge.com/projects/1346323" },
    { folder = "MiniHonorCapped", title = "MiniHonorCapped", tab = "bonus", section = "bonus_companions", hasProfile = false, url = "https://www.curseforge.com/projects/1418708" },
    { folder = "MiniWinLoss", title = "MiniWinLoss", tab = "bonus", section = "bonus_companions", hasProfile = false, url = "https://www.curseforge.com/projects/1419503" },
    { folder = "MiniSurrender", title = "MiniSurrender", tab = "bonus", section = "bonus_companions", hasProfile = false, url = "https://www.curseforge.com/projects/1419004" },
    { folder = "GladiatorShuffleBlitzWinsTracker", title = "GladiatorShuffleBlitzWinsTracker", tab = "bonus", section = "bonus_companions", hasProfile = false, url = "https://www.curseforge.com/projects/453750" },
    { folder = "BugSack", title = "BugSack", tab = "bonus", section = "bonus_interface", hasProfile = false, url = "https://www.curseforge.com/projects/6273" },
    { folder = "!BugGrabber", title = "!BugGrabber", tab = "bonus", section = "bonus_interface", hasProfile = false, url = "https://www.curseforge.com/projects/13344" },
}

-------------------------------------------------------------------------------
-- Profile tiers (2026-11-22, .claude/specs/2026-11-22-fresh-install/profile-verdicts.md)
-- core: the profile is the Nem UI, ticked by default. optional: small visible changes, offered
-- unticked. personal: the author's own rings, bars and macros, offered unticked. archived: the
-- profile is the addon's defaults, so it is not offered. Archived profiles stay in Data/ so a
-- tier can be changed back here without regenerating anything.
-------------------------------------------------------------------------------
Catalog.PROFILE_TIERS = {
    EnhanceQoL = "core", MiniAuras = "core", Chattynator = "core", Platynator = "core",
    BetterBlizzPlates = "core", BetterBlizzFrames = "core", sArena_Reloaded = "core",
    CooldownManagerCentered = "core", BattleGroundEnemiesFixed = "core", Masque = "core",
    MiniHider = "core", BigWigs = "core", FrameColor = "core", Capping = "core",
    WarpDeplete = "core", FrameSort = "core", BattlegroundWinConditions = "core", RaiderIO = "core",
    KeystoneLoot = "core", APR = "core",

    Falcon = "optional", Plumber = "optional",
    DialogueUI = "optional", Baganator = "optional", ["!WilduTools"] = "optional",
    CityGuide = "optional", MinimapButtonButton = "optional", MovableLFGEye = "optional",
    HealthBarColor = "optional", Auctionator = "optional", MiniCombatNotifier = "optional",
    idTip = "optional", TalentLoadoutsEx = "optional",

    OPie = "personal", Myslot = "personal", MacroToolkit = "personal",
    TalentTreeTweaks = "personal",

    NemDpsAlerts = "archived", NemHealerAlerts = "archived",
    NemPetAlerts = "archived", NemTankAlerts = "archived", WorldQuestTracker = "archived",
    PremadeGroupsFilter = "archived", WaypointUI = "archived",
    HarreksAdvancedTooltips = "archived", MiniRangeFader = "archived", MiniTabTarget = "archived",
    VendorFilter = "archived", TrueStatValues = "archived",
}

