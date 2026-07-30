#include common_scripts\utility;
#include maps\mp\gametypes\_hud_util;
#include maps\mp\_utility;
#include maps\mp\gametypes\dd;
#include maps\mp\menu\menu_util;
#include maps\mp\menu\functions;

/*
	Blank-canvas menu structure.
	-----------------------------
	The Main Menu has 10 placeholder submenus. Each submenu has a single
	placeholder option so the menu renders cleanly (it would look glitched
	with 0 options).

	To add real content:
	  - Rename "Submenu 1" etc. to whatever you want (change BOTH occurrences).
	  - Replace the placeholder AddOption with your own AddOption /
	    AddToggleOption / AddSliderOption / AddSubMenu calls.
	  - Add your function bodies in functions.gsc.

	Available helpers (all defined in menu_util.gsc):
	  AddSubMenu(Menu, Index, Text, ::NewMenu, SubName, Description)
	  AddOption(Menu, Index, Text, ::FuncRef, Description, Arg1, Arg2, Arg3)
	  AddToggleOption(Menu, Index, Text, ::FuncRef, ToggleVar, Description)
	  AddSliderOption(Menu, Index, Text, ::FuncRef, SliderText, Description)
*/

BuildMenus()
{
	// Restore toggle states from pers BEFORE the menu reads them.
	// BuildMenus runs every spawn — without this restore, non-pers fields
	// wiped between rounds would force toggles back to default each round.
	if (isDefined(self.pers["quickLoadEnabled"]))
		self.quickLoadEnabled = self.pers["quickLoadEnabled"];
	else if (!isDefined(self.quickLoadEnabled))
		self.quickLoadEnabled = false;

	// === Main Menu ===
	self AddSubMenu("Main Menu", 0, "Quick Menu",     ::NewMenu, "Quick Menu",     "Bots, aimbot, save/load position");
	self AddSubMenu("Main Menu", 1, "Movement",  ::NewMenu, "Movement",  "Auto-path between saved waypoints");
	self AddSubMenu("Main Menu", 2, "Binds",          ::NewMenu, "Binds",          "Class change, canswap, instaswap, etc.");
	self AddSubMenu("Main Menu", 3, "Killstreaks",    ::NewMenu, "Killstreaks",    "Give yourself any killstreak");
	self AddSubMenu("Main Menu", 4, "CFG Commands",   ::NewMenu, "CFG Commands",   "Console commands you can bind in trickshot cfgs");
	self AddSubMenu("Main Menu", 5, "Game Settings",  ::NewMenu, "Game Settings",  "Gravity, game speed");
	self AddSubMenu("Main Menu", 6, "Map Spots",      ::OpenMapSpotsMenu, "Map Spots", "Teleport to known spots on the current map");
	self AddSubMenu("Main Menu", 7, "Models",         ::NewMenu, "Models",         "Viewhands + weapon models");
	self AddSubMenu("Main Menu", 8, "Bot Settings",    ::NewMenu, "Bot Settings",    "Add/remove enemy and friendly bots, knockback bind");
	self AddSubMenu("Main Menu", 9, "Submenu 10",     ::NewMenu, "Submenu 10",     "Submenu 10");

	// === Quick Menu ===
	self.BackMenu["Quick Menu"] = "Main Menu";
	self AddOption("Quick Menu", 0, "Spawn Bot",                ::SpawnBot,            "Spawn a frozen enemy bot");
	self AddOption("Quick Menu", 1, "Teleport Bot to Me",       ::TeleportBotsToMe,    "Teleport all bots to your position");
	self AddOption("Quick Menu", 2, "Remove Bot",               ::RemoveBots,          "Remove all bots from the game");
	self AddOption("Quick Menu", 3, "Select Aimbot Weapon",     ::SelectAimbotWeapon,  "Set your current weapon as the aimbot weapon");
	self AddOption("Quick Menu", 4, "Aimbot Strength",          ::AimbotStrength,      "Cycle aimbot strength: off/weak/strong/everywhere");
	self AddOption("Quick Menu", 5, "Save Position",            ::SavePosition,        "Save your current position and angles");
	self AddOption("Quick Menu", 6, "Load Position",            ::LoadPosition,        "Teleport back to your saved position");
	self AddToggleOption("Quick Menu", 7, "Quick Load on Respawn", ::QuickLoadToggle, self.quickLoadEnabled, "Auto-teleport to saved position every spawn");

	// === Movement (chooser) ===
	self.BackMenu["Movement"] = "Main Menu";
	self AddSubMenu("Movement", 0, "Normal Bolt",     ::NewMenu, "Normal Bolt",     "Standard bolt movement (drift between saved waypoints)");
	self AddSubMenu("Movement", 1, "Lunge Bolt",      ::NewMenu, "Lunge Bolt",      "Lunge-style bolt movement");
	self AddSubMenu("Movement", 2, "Velocity Launch", ::NewMenu, "Velocity Launch", "Natural physics launch (save + replay momentum)");
	self AddSubMenu("Movement", 3, "Boltstall",       ::NewMenu, "Boltstall",       "Save ladder points, launch back to them mid-air");
	self AddSubMenu("Movement", 4, "Velocity Throw",  ::NewMenu, "Velocity Throw",  "Save a point, arc-throw to it on a natural sprint-jump (+launch)");
	self AddSubMenu("Movement", 5, "Custom Bounce",   ::NewMenu, "Custom Bounce",   "Save start + end points for a ballistic launch");

	// === Normal Bolt ===
	self.BackMenu["Normal Bolt"] = "Movement";
	self AddOption("Normal Bolt", 0, "Save Position 1",      ::SaveBoltPos1,      "Save current position to slot 1");
	self AddOption("Normal Bolt", 1, "Save Position 2",      ::SaveBoltPos2,      "Save current position to slot 2");
	self AddOption("Normal Bolt", 2, "Save Position 3",      ::SaveBoltPos3,      "Save current position to slot 3");
	self AddOption("Normal Bolt", 3, "Save Position 4",      ::SaveBoltPos4,      "Save current position to slot 4");
	self AddOption("Normal Bolt", 4, "Save Position 5",      ::SaveBoltPos5,      "Save current position to slot 5");
	self AddOption("Normal Bolt", 5, "Save Exit Velocity",   ::SaveExitVelocity,  "Capture current velocity for the path drop");
	self AddOption("Normal Bolt", 6, "Run Bolt Path",        ::RunBoltPath,       "Drift through saved waypoints, drop at end (jump = drop early)");
	self AddOption("Normal Bolt", 7, "Speed",                ::BoltSpeedToggle,   "Cycle slow/normal/fast/very fast");
	self AddOption("Normal Bolt", 8, "DPad Bind",            ::BoltBindToggle,    "Cycle off/up/down/left/right (D-pad trigger)");
	self AddOption("Normal Bolt", 9, "Clear Path",           ::ClearBoltPath,     "Erase all saved positions");

	// === Lunge Bolt ===
	self.BackMenu["Lunge Bolt"] = "Movement";
	self AddOption("Lunge Bolt", 0, "Save Lunge Point",   ::SaveLungeBoltPoint,  "Save current position as the lunge target");
	self AddOption("Lunge Bolt", 1, "Toggle Lunge Bolt",  ::LungeBoltToggle,     "Knife press → lunge toward saved point (Commando-style)");
	self AddOption("Lunge Bolt", 2, "Clear Lunge Point",  ::ClearLungeBoltPoint, "Erase the saved lunge point");

	// === Velocity Launch ===
	self.BackMenu["Velocity Launch"] = "Movement";
	self AddOption("Velocity Launch", 0, "Save Velocity 1",   ::SaveVelocity1,   "Capture current momentum to slot 1");
	self AddOption("Velocity Launch", 1, "Launch 1",          ::LaunchVelocity1, "Launch with slot 1 momentum (+velo)");
	self AddOption("Velocity Launch", 2, "DPad Bind 1",       ::VeloBind1Toggle, "Cycle dpad for slot 1 launch");
	self AddOption("Velocity Launch", 3, "Save Velocity 2",   ::SaveVelocity2,   "Capture current momentum to slot 2");
	self AddOption("Velocity Launch", 4, "Launch 2",          ::LaunchVelocity2, "Launch with slot 2 momentum");
	self AddOption("Velocity Launch", 5, "DPad Bind 2",       ::VeloBind2Toggle, "Cycle dpad for slot 2 launch");
	self AddOption("Velocity Launch", 6, "Save Velocity 3",   ::SaveVelocity3,   "Capture current momentum to slot 3");
	self AddOption("Velocity Launch", 7, "Launch 3",          ::LaunchVelocity3, "Launch with slot 3 momentum");
	self AddOption("Velocity Launch", 8, "DPad Bind 3",       ::VeloBind3Toggle, "Cycle dpad for slot 3 launch");
	self AddOption("Velocity Launch", 9, "Save Velocity 4",   ::SaveVelocity4,   "Capture current momentum to slot 4");
	self AddOption("Velocity Launch",10, "Launch 4",          ::LaunchVelocity4, "Launch with slot 4 momentum");
	self AddOption("Velocity Launch",11, "DPad Bind 4",       ::VeloBind4Toggle, "Cycle dpad for slot 4 launch");
	self AddOption("Velocity Launch",12, "Save Velocity 5",   ::SaveVelocity5,   "Capture current momentum to slot 5");
	self AddOption("Velocity Launch",13, "Launch 5",          ::LaunchVelocity5, "Launch with slot 5 momentum");
	self AddOption("Velocity Launch",14, "DPad Bind 5",       ::VeloBind5Toggle, "Cycle dpad for slot 5 launch");
	self AddOption("Velocity Launch",15, "Speed Multiplier",  ::VeloSpeedToggle, "Scale launch power (1.0/1.25/1.5/2.0/0.5/0.75)");
	self AddOption("Velocity Launch",16, "Clear All",         ::ClearVelocity,   "Erase all velocity slots");

	// === Boltstall (ladder return) ===
	self.BackMenu["Boltstall"] = "Movement";
	self AddOption("Boltstall", 0, "Save Point 1",  ::SaveBoltStall1,   "Save current position as ladder point 1 (stand on ladder first)");
	self AddOption("Boltstall", 1, "Launch to 1",   ::LaunchBoltStall1, "Natural arc back to ladder point 1 (+stall1)");
	self AddOption("Boltstall", 2, "DPad Bind 1",   ::StallBind1Toggle, "Cycle dpad for ladder point 1 launch");
	self AddOption("Boltstall", 3, "Save Point 2",  ::SaveBoltStall2,   "Save current position as ladder point 2");
	self AddOption("Boltstall", 4, "Launch to 2",   ::LaunchBoltStall2, "Natural arc back to ladder point 2 (+stall2)");
	self AddOption("Boltstall", 5, "DPad Bind 2",   ::StallBind2Toggle, "Cycle dpad for ladder point 2 launch");
	self AddOption("Boltstall", 6, "Save Point 3",  ::SaveBoltStall3,   "Save current position as ladder point 3");
	self AddOption("Boltstall", 7, "Launch to 3",   ::LaunchBoltStall3, "Natural arc back to ladder point 3 (+stall3)");
	self AddOption("Boltstall", 8, "DPad Bind 3",   ::StallBind3Toggle, "Cycle dpad for ladder point 3 launch");
	self AddOption("Boltstall", 9, "Clear All",     ::ClearBoltStall,   "Erase all saved ladder points");

	// === Velocity Throw (save a point, arc-throw back to it) ===
	self.BackMenu["Velocity Throw"] = "Movement";
	self AddOption("Velocity Throw", 0, "Save Launch Point", ::VelocitySpinAmountToggle, "Bank current position as the throw target");
	self AddOption("Velocity Throw", 1, "Launch Bind",       ::VelocitySpinBindToggle,   "Cycle dpad to arc-throw to saved point (+launch)");

	// === Binds ===
	// === Binds (page 1) ===
	self.BackMenu["Binds"] = "Main Menu";
	self AddOption("Binds", 0, "Class Change Bind",  ::ClassChangeBindToggle, "Cycle classes 1-10 on dpad press (cycles bind direction)");
	self AddOption("Binds", 1, "Canswap Bind",       ::CanswapBindToggle,     "Re-trigger weapon raise (first-draw fire) on dpad press");
	self AddOption("Binds", 2, "Instaswap Bind",     ::InstaswapBindToggle,   "Instant primary/secondary swap (no draw animation)");
	self AddOption("Binds", 3, "Semtex Stuck Bind",  ::SemtexStuckBindToggle, "Plays the stuck-semtex hud + sound (no actual semtex)");
	self AddOption("Binds", 4, "Scavenger Bind",     ::ScavengerBindToggle,   "Refills ammo with hud + pickup sound");
	self AddOption("Binds", 5, "Bot EMP Bind",       ::BotEmpBindToggle,      "Bots trigger EMP on the host");
	self AddOption("Binds", 6, "OMA Canzoom",        ::OMABarBindToggle,      "Press 1: empty clip / Press 2: bar + restock (DPad Up)");
	self AddOption("Binds", 7, "OMA Bar",            ::OMABarSoloBindToggle,  "Visual-only OMA progress bar (no weapon swap)");
	self AddOption("Binds", 8, "Spawn Bot Harrier",  ::SpawnBotHarrier,       "Each bot spawns a defensive harrier (1hp, no attack)");
	self AddOption("Binds", 9, "No Ammo Bind",       ::NoAmmoBindToggle,      "Empty current weapon clip + reserve");
	self AddOption("Binds",10, "One Bullet Bind",    ::OneBulletBindToggle,   "Set current weapon to 1 bullet, no reserve");
	self AddOption("Binds",11, "Repeater Bind",      ::RepeaterBindToggle,    "Re-equip current weapon (preserves ammo, akimbo-aware)");
	self AddOption("Binds",12, "Softland",           ::SoftlandToggle,        "Disable fall damage (applies at round end)");
	self AddOption("Binds",13, "Pickup Radius Bind", ::PickupRadiusBindToggle,"Toggle player_useRadius between 200 / 10000");
	self AddSubMenu("Binds",14, "Next Page →",       ::NewMenu, "Binds 2",     "More binds");

	// === Binds 2 (page 2) ===
	self.BackMenu["Binds 2"] = "Main Menu";
	self AddOption("Binds 2", 0, "Always Knife Lunge", ::KnifeLungeToggle,         "Every melee press = 255u forward lunge");
	self AddOption("Binds 2", 1, "Maj Mantle",         ::MajMantleBindToggle,      "Fake mantle climb — first press primes, second fires");
	self AddOption("Binds 2", 2, "Maj Mantle Auto",    ::MajMantleAutoBindToggle,  "Fake mantle climb — single press fires");
	self AddOption("Binds 2", 3, "Elevator",           ::ElevatorBindToggle,       "Press to elevate up, press again to release");
	self AddOption("Binds 2", 4, "JSpin",              ::JspinBindToggle,          "Toggle stylized J-spin weapon orientation");
	self AddOption("Binds 2", 5, "Mid Prone",          ::MidProne,                 "Instantly drop to prone (no dpad bind needed)");
	self AddOption("Binds 2", 6, "Save NAC Weapon 1",  ::SaveNacWep1,              "Save held weapon as NAC slot 1");
	self AddOption("Binds 2", 7, "Save NAC Weapon 2",  ::SaveNacWep2,              "Save held weapon as NAC slot 2");
	self AddOption("Binds 2", 8, "NAC Mod",            ::NacModBindToggle,         "DPad bind to swap between saved NAC weapons 1 and 2");
	self AddOption("Binds 2", 9, "Save Proj Target",   ::SaveProjectileTarget,     "Save current position as the projectile drop point");
	self AddOption("Binds 2",10, "Toggle Proj Redirect", ::ProjectileRedirectToggle, "All thrown grenades/c4 land at saved target");
	self AddOption("Binds 2",11, "Clear Proj Target",  ::ClearProjectileTarget,    "Erase the saved projectile target");
	self AddSubMenu("Binds 2",12, "Next Page →",       ::NewMenu, "Binds 3",        "More binds");

	// === Binds 3 page ===
	self.BackMenu["Binds 3"] = "Main Menu";
	self AddOption("Binds 3", 0, "Illusion Canswap",  ::LuigiLockBindToggle,    "Double take/give cycle — visible draw animation, fire still works");
	self AddSubMenu("Binds 3",14, "← Previous Page",  ::NewMenu, "Binds 2",      "Back to page 2");

	// === Killstreaks ===
	self.BackMenu["Killstreaks"] = "Main Menu";
	self AddOption("Killstreaks",  0, "UAV",                  ::GiveUAV,                "Give UAV");
	self AddOption("Killstreaks",  1, "Counter UAV",          ::GiveCounterUAV,         "Give Counter UAV");
	self AddOption("Killstreaks",  2, "Care Package",         ::GiveCarePackage,        "Give Care Package");
	self AddOption("Killstreaks",  3, "Sentry Gun",           ::GiveSentryGun,          "Give Sentry Gun");
	self AddOption("Killstreaks",  4, "Predator Missile",     ::GivePredator,           "Give Predator Missile");
	self AddOption("Killstreaks",  5, "Precision Airstrike",  ::GivePrecisionAirstrike, "Give Precision Airstrike");
	self AddOption("Killstreaks",  6, "Harrier Strike",       ::GiveHarrier,            "Give Harrier Strike");
	self AddOption("Killstreaks",  7, "Attack Helicopter",    ::GiveAttackHelicopter,   "Give Attack Helicopter");
	self AddOption("Killstreaks",  8, "Emergency Airdrop",    ::GiveEmergencyAirdrop,   "Give Emergency Airdrop");
	self AddOption("Killstreaks",  9, "Stealth Bomber",       ::GiveStealthBomber,      "Give Stealth Bomber");
	self AddOption("Killstreaks", 10, "Pave Low",             ::GivePaveLow,            "Give Pave Low");
	self AddOption("Killstreaks", 11, "Chopper Gunner",       ::GiveChopperGunner,      "Give Chopper Gunner");
	self AddOption("Killstreaks", 12, "AC-130",               ::GiveAC130,              "Give AC-130");
	self AddOption("Killstreaks", 13, "EMP",                  ::GiveEMP,                "Give EMP");
	self AddOption("Killstreaks", 14, "Tactical Nuke",        ::GiveNuke,               "Give Tactical Nuke");
	self AddOption("Killstreaks", 15, "Spawn Care Heli",      ::SpawnCareHeli,          "Spawn an airdrop helicopter hovering above you");
	self AddOption("Killstreaks", 16, "Drop Care Package",    ::DropCarePackage,        "Drop the care package from the spawned heli");

	// === CFG Commands (info-only — reference list of console commands) ===
	self.BackMenu["CFG Commands"] = "Main Menu";
	self AddOption("CFG Commands",  0, "+class",       ::placeholder, "Class change (cycles 1-10)");
	self AddOption("CFG Commands",  1, "+can",         ::placeholder, "Canswap (re-trigger weapon draw)");
	self AddOption("CFG Commands",  2, "+insta",       ::placeholder, "Instaswap primary/secondary");
	self AddOption("CFG Commands",  3, "+semtex",      ::placeholder, "Semtex stuck splash + 5 dmg from bot");
	self AddOption("CFG Commands",  4, "+scav",        ::placeholder, "Scavenger pickup (refill ammo)");
	self AddOption("CFG Commands",  5, "+botemp",      ::placeholder, "Bots trigger EMP on host");
	self AddOption("CFG Commands",  6, "+omacanzoom",  ::placeholder, "OMA canzoom step (toggle ON first)");
	self AddOption("CFG Commands",  7, "+omabar",      ::placeholder, "OMA bar visual only");
	self AddOption("CFG Commands",  8, "+noammo",      ::placeholder, "Empty clip + reserve");
	self AddOption("CFG Commands",  9, "+1bullet",     ::placeholder, "Set current weapon clip to 1");
	self AddOption("CFG Commands", 10, "+repeater",    ::placeholder, "Re-equip current weapon");
	self AddOption("CFG Commands", 11, "+mantle",      ::placeholder, "Maj mantle (prime then fire)");
	self AddOption("CFG Commands", 12, "+mantleauto",  ::placeholder, "Maj mantle (instant)");
	self AddOption("CFG Commands", 13, "+bolt",        ::placeholder, "Run bolt path (Normal Bolt)");
	self AddSubMenu("CFG Commands",14, "Next Page →",  ::NewMenu, "CFG Commands 2", "More cfg commands");

	// === CFG Commands 2 (page 2) ===
	self.BackMenu["CFG Commands 2"] = "Main Menu";
	self AddOption("CFG Commands 2",  0, "+kbolt",       ::placeholder, "Lunge bolt jump (Lunge Bolt)");
	self AddOption("CFG Commands 2",  1, "+ele",         ::placeholder, "Toggle elevator (rises, again to release)");
	self AddOption("CFG Commands 2",  2, "+velo",        ::placeholder, "Launch with saved velocity slot 1");
	self AddOption("CFG Commands 2",  3, "+savevelo",    ::placeholder, "Capture current momentum to velocity slot 1");
	self AddOption("CFG Commands 2",  4, "+jspin",       ::placeholder, "Toggle J-spin weapon orientation");
	self AddOption("CFG Commands 2",  5, "+midprone",    ::placeholder, "Force prone stance");
	self AddOption("CFG Commands 2",  6, "+nacmod",      ::placeholder, "Swap between saved NAC weapons 1 and 2");
	self AddOption("CFG Commands 2",  7, "+stall1",      ::placeholder, "Natural launch back to boltstall ladder point 1");
	self AddOption("CFG Commands 2",  8, "+stall2",      ::placeholder, "Natural launch back to boltstall ladder point 2");
	self AddOption("CFG Commands 2",  9, "+stall3",      ::placeholder, "Natural launch back to boltstall ladder point 3");
	self AddOption("CFG Commands 2", 10, "+smooth",      ::placeholder, "Anti-desync cleanup — fixes padpacket glitch jitter");
	self AddOption("CFG Commands 2", 11, "+lag5k",       ::placeholder, "Smooth cycle ending at sv_padPackets 5000");
	self AddOption("CFG Commands 2", 12, "+lag11k",      ::placeholder, "Smooth cycle ending at sv_padPackets 11000");
	self AddOption("CFG Commands 2", 13, "+lag15k",      ::placeholder, "Smooth cycle ending at sv_padPackets 15000");
	self AddSubMenu("CFG Commands 2",14, "Next Page →",  ::NewMenu, "CFG Commands 3", "More cfg commands");

	// === CFG Commands 3 (page 3) ===
	self.BackMenu["CFG Commands 3"] = "Main Menu";
	self AddOption("CFG Commands 3",  0, "+launch",      ::placeholder, "Arc-throw to saved Velocity Throw point");
	self AddSubMenu("CFG Commands 3",14, "← Previous Page", ::NewMenu, "CFG Commands 2", "Back to page 2");

	// === Map Spots — populated dynamically by OpenMapSpotsMenu() ===
	self.BackMenu["Map Spots"] = "Main Menu";
	self AddOption("Map Spots", 0, "Loading...", ::placeholder, "Map Spots menu rebuilds on open");

	// === Custom Bounce submenu ===
	self.BackMenu["Custom Bounce"] = "Movement";
	self AddOption("Custom Bounce", 0, "Set Bounce Start",   ::SetCustomBounceStart, "Save your current position as the trigger point");
	self AddOption("Custom Bounce", 1, "Set Bounce End",     ::SetCustomBounceEnd,   "Save your current position as the landing point");
	self AddOption("Custom Bounce", 2, "Clear Custom Bounce",::ClearCustomBounce,    "Remove both points");

	// === Game Settings ===
	self.BackMenu["Game Settings"] = "Main Menu";
	self AddOption("Game Settings", 0, "Gravity",         ::GravityCycle,    "Cycle 800/700/600/500/400/300/200/100");
	self AddOption("Game Settings", 1, "Game Speed Half", ::GameSpeedHalf,   "timescale 0.5 (auto-restores to 1.0 during killcams)");
	self AddOption("Game Settings", 2, "Game Speed Normal",::GameSpeedNormal,"timescale 1.0");

	// === Viewhands (page 1: Allies / Coalition) ===
	// === Models parent menu (holds Viewhands and Weapon Models) ===
	self.BackMenu["Models"] = "Main Menu";
	self AddSubMenu("Models", 0, "Viewhands",     ::NewMenu, "Viewhands",      "First-person hands / gloves");
	self AddSubMenu("Models", 1, "Models",        ::NewMenu, "Weapon Models",  "Custom weapon models (ice picker)");

	// === Weapon Models inner submenu ===
	self.BackMenu["Weapon Models"] = "Models";
	self AddOption("Weapon Models", 0, "Ice Picker",          ::SetIcePicker,         "Single-wield ice picker");
	self AddOption("Weapon Models", 1, "Ice Picker Akimbo",   ::SetIcePickerAkimbo,   "Dual-wield ice pickers");
	self AddOption("Weapon Models", 2, "Ice Picker Big Jump", ::SetIcePickerBigJump,  "Variant with jumping/swinging animations");
	self AddOption("Weapon Models", 3, "Test Names",          ::TestIcePickerNames,   "Try every name variant to find which one is bundled");

	self.BackMenu["Viewhands"] = "Models";
	self AddOption("Viewhands",  0, "USMC",                ::SetHandsUSMC,             "USMC standard hands");
	self AddOption("Viewhands",  1, "US Army",             ::SetHandsUSArmy,           "US Army hands");
	self AddOption("Viewhands",  2, "Sniper US Army",      ::SetHandsSniperUSArmy,     "US Army sniper hands");
	self AddOption("Viewhands",  3, "UDT",                 ::SetHandsUDT,              "Navy SEAL UDT hands");
	self AddOption("Viewhands",  4, "Sniper UDT",          ::SetHandsSniperUDT,        "Navy SEAL sniper UDT");
	self AddOption("Viewhands",  5, "Marine Sniper",       ::SetHandsMarineSniper,     "Marine sniper hands");
	self AddOption("Viewhands",  6, "SAS Woodland",        ::SetHandsSasWoodland,      "SAS woodland hands");
	self AddOption("Viewhands",  7, "Black Kit",           ::SetHandsBlackKit,         "Black tactical gloves");
	self AddOption("Viewhands",  8, "TF141",               ::SetHandsTF141,            "Task Force 141 hands");
	self AddOption("Viewhands",  9, "TF141 Sniper Desert", ::SetHandsSniperTF141Des,   "TF141 sniper desert");
	self AddOption("Viewhands", 10, "TF141 Sniper Forest", ::SetHandsSniperTF141For,   "TF141 sniper forest");
	self AddOption("Viewhands", 11, "TF141 Sniper Arctic", ::SetHandsSniperTF141Arc,   "TF141 sniper arctic");
	self AddOption("Viewhands", 12, "Arctic",              ::SetHandsArctic,           "Arctic winter gloves");
	self AddSubMenu("Viewhands",13, "Next Page →",         ::NewMenu, "Viewhands 2",   "OpFor + Ghillies");

	// === Viewhands 2 (page 2: OpFor + Ghillies) ===
	self.BackMenu["Viewhands 2"] = "Models";
	self AddOption("Viewhands 2",  0, "OpForce",                ::SetHandsOpForce,           "Generic OpFor hands");
	self AddOption("Viewhands 2",  1, "Sniper OpFor Arab",      ::SetHandsSniperOpArab,      "OpFor Arab sniper");
	self AddOption("Viewhands 2",  2, "Sniper OpFor Airborne",  ::SetHandsSniperOpAirborne,  "OpFor airborne sniper");
	self AddOption("Viewhands 2",  3, "Sniper OpFor Arctic",    ::SetHandsSniperOpArc,       "OpFor arctic sniper");
	self AddOption("Viewhands 2",  4, "Russian Airborne",       ::SetHandsRussianAirborne,   "Russian airborne hands");
	self AddOption("Viewhands 2",  5, "Militia",                ::SetHandsMilitia,           "Militia hands");
	self AddOption("Viewhands 2",  6, "Desert OpFor",           ::SetHandsDesertOp,          "OpFor desert tan");
	self AddOption("Viewhands 2",  7, "Arctic OpFor",           ::SetHandsArcticOp,          "OpFor arctic gloves");
	self AddOption("Viewhands 2",  8, "Ghillie Desert",         ::SetHandsGhillieDesert,     "Desert ghillie suit");
	self AddOption("Viewhands 2",  9, "Ghillie Forest",         ::SetHandsGhillieForest,     "Forest ghillie suit");
	self AddOption("Viewhands 2", 10, "Ghillie Urban",          ::SetHandsGhillieUrb,        "Urban ghillie suit");
	self AddOption("Viewhands 2", 11, "Ghillie Arctic",         ::SetHandsGhillieArctic,     "Arctic ghillie suit");
	self AddSubMenu("Viewhands 2",13, "← Previous Page",       ::NewMenu, "Viewhands",       "Back to page 1");

	// === Submenu 7 ===
	self.BackMenu["Submenu 7"] = "Main Menu";
	self AddOption("Submenu 7", 0, "Placeholder Option", ::placeholder, "Add your own options here");

	// === Submenu 8 ===
	self.BackMenu["Submenu 8"] = "Main Menu";
	self AddOption("Submenu 8", 0, "Placeholder Option", ::placeholder, "Add your own options here");

	// === Bot Settings ===
	self.BackMenu["Bot Settings"] = "Main Menu";
	self AddOption("Bot Settings", 0, "Add Enemy Bot",       ::SpawnEnemyBot,          "Spawn a frozen enemy bot");
	self AddOption("Bot Settings", 1, "Remove Enemy Bot",    ::RemoveEnemyBot,         "Remove one enemy bot");
	self AddOption("Bot Settings", 2, "Add Friendly Bot",    ::SpawnFriendlyBot,       "Spawn a frozen friendly bot");
	self AddOption("Bot Settings", 3, "Remove Friendly Bot", ::RemoveFriendlyBot,      "Remove one friendly bot");
	self AddOption("Bot Settings", 4, "Knockback Bind",      ::BotKnockbackBindToggle, "Cycle dpad — nearest ENEMY bot shoots you and sends you flying");
	self AddOption("Bot Settings", 5, "TP Friendly Bots",   ::TeleportFriendlyBotsToMe, "Teleport friendly bots to your position");

	// === Submenu 10 ===
	self.BackMenu["Submenu 10"] = "Main Menu";
	self AddOption("Submenu 10", 0, "Placeholder Option", ::placeholder, "Add your own options here");
}
