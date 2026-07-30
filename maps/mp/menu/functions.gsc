#include common_scripts\utility;
#include maps\mp\_utility;
#include maps\mp\gametypes\_hud_util;
#include maps\mp\gametypes\_missions;
#include maps\mp\gametypes\dd;
#include maps\mp\menu\menu_struct;
#include maps\mp\menu\menu_util;

/*
	Blank-canvas functions file.
	----------------------------
	All of the original mod functions have been removed. What remains:

	  placeholder()  - the no-op called by every empty submenu option.
	                   Wire your own functions to options in menu_struct.gsc
	                   and define them in this file.

	  MenuColor()    - cycles the scroll-highlight colour (Red/Green/Grey).
	                   Kept because it touches framework variables. Wire it
	                   to an option in menu_struct.gsc if you want it back.
	                   Note: the title bar is hardcoded green in menu_util.gsc,
	                   so this only affects the scroll highlight now.

	  Spawn stubs    - tweakIconsSpeed, freezer, domainstealth, spawnfuncs,
	                   SetHitmarkerWeapon. These are 'self thread'-ed from
	                   maps\mp\gametypes\_missions.gsc on every player spawn.
	                   They MUST exist or the script errors. Replace with real
	                   logic, leave empty, or remove the calls in _missions.gsc.
*/


// ===== Generic placeholder for any menu option =====

placeholder()
{
	self iPrintLn("Not implemented");
}


// ===== Framework helper (cycles the menu accent colour) =====

MenuColor()
{
	if(self.MenuColorS == "Red")
	{
		self.MenuColorS = "Green";
		self.MenuColor = (0, 0.7, 0);
	}
	else if(self.MenuColorS == "Green")
	{
		self.MenuColorS = "Grey";
		self.MenuColor = (0.5, 0.5, 0.5);
	}
	else
	{
		self.MenuColorS = "Red";
		self.MenuColor = (0.7, 0, 0);
	}
	self.Scroll FadeOverTime(0.5);
	self.Scroll.color = self.MenuColor;
}


// ===== Stubs required by maps\mp\gametypes\_missions.gsc =====
// Some are now used to thread per-spawn loops (aimbot, quick-load).

tweakIconsSpeed() {}

freezer() {}

domainstealth() {}

spawnfuncs()
{
	// Suppress the +500 first-blood bonus that causes the first kill
	// of the round to award +600 instead of the gametype's normal +100.
	// Once per match — registerScoreInfo modifies the rank registry
	// which persists across rounds, so no need to re-call.
	if (!isDefined(level.firstBloodSuppressed))
	{
		level.firstBloodSuppressed = true;
		suppressFirstBlood();
	}

	// Infinite round timer — bumps the round timer back up to 30
	// seconds whenever it drops below 5. Once per match.
	if (!isDefined(level.infiniteRoundTimerStarted))
	{
		level.infiniteRoundTimerStarted = true;
		level thread infiniteRoundTimer();
		level thread roundsWonReset();
	}

	// No-death out of bounds: relocate every trigger_hurt kill-volume to
	// the top of the world so the player can never touch one (keeps you
	// falling off the map freely). Runs level-side, re-applied each round.
	if (!isDefined(level.hurtTriggersRelocator))
	{
		level.hurtTriggersRelocator = true;
		level thread hurtTriggerRoundLoop();
	}

	// Defensive cleanup: if this player isn't a bot we explicitly
	// spawned, scrub any stale bot-locking state. Older builds used a
	// guid-pattern check (isSubStr(guid, "bot")) that could false-
	// positive on the host's guid in some IW4x configs, leaving them
	// stuck in bot freeze. This clears that stale state for non-bots
	// so they spawn in normally even after upgrading.
	if (!isDefined(self.pers["yerrBot"]) || !self.pers["yerrBot"])
	{
		self.pers["loc"]      = undefined;
		self.pers["savePos"]  = undefined;
		self.pers["saveAng"]  = undefined;
		self.pers["isBot"]    = undefined;
		self.botLockedSet     = undefined;
		self.botLockedPos     = undefined;
		self.botLockedAng     = undefined;
		self.botFreezeRunning = undefined;
		self.botStaticTarget  = undefined;
	}

	// Revive non-pers state from pers/level. Non-pers fields get wiped
	// for the player between rounds in some gametypes. Pers usually
	// persists, so we copy pers → non-pers on every spawn to restore
	// self-state that the menu UI reads (e.g. self.quickLoadEnabled
	// drives the toggle display).
	self thread reviveSavedState();

	// Restore custom bounce points from persistent storage between rounds
	self thread RestoreCustomBounce();

	// Restore custom viewhands choice between rounds/class changes
	self thread RestoreViewhands();
	// Persistent watcher: reapplies viewhands whenever a class change happens
	// mid-life (without a respawn). Guarded so we only run one per connection.
	if (!isDefined(self.viewhandsWatcherRunning) || !self.viewhandsWatcherRunning)
	{
		self.viewhandsWatcherRunning = true;
		self thread viewhandsWatcher();
	}

	// Aimbot tracking loop — restarts every spawn (it endons "death")
	self thread aimbotLoop();

	// Auto-restart freeze ONLY for bots we explicitly spawned via the
	// menu. pers["yerrBot"] is set in spawnBotThread, so this can't
	// false-positive on the host. The single-instance guard inside
	// keepBotFrozen prevents duplicate loops if this fires multiple times.
	if (isDefined(self.pers["yerrBot"]) && self.pers["yerrBot"])
	{
		self thread keepBotFrozen();
	}

	// Quick-load loop — once per connection only, survives respawns
	if (!isDefined(self.quickLoadLoopStarted))
	{
		self.quickLoadLoopStarted = true;
		self thread quickLoadLoop();
	}

	// NoClip bind (crouch + knife) — once per connection
	if (!isDefined(self.noClipBindStarted))
	{
		self.noClipBindStarted = true;
		self thread noClipBind();
	}

	// Crouch + DPad Down → instant load saved position. Always-on bind.
	if (!isDefined(self.loadPosBindStarted))
	{
		self.loadPosBindStarted = true;
		self thread loadPosBind();
	}

	// Track primary/secondary weapon on every spawn for instaswap
	if (!isDefined(self.weaponTrackerStarted))
	{
		self.weaponTrackerStarted = true;
		self thread weaponTracker();
	}

	// Central dpad dispatcher — registers all 4 dpad notifies once
	// per connection so individual bind monitors can listen without
	// re-registering on every cycle.
	if (!isDefined(self.dpadDispatcherStarted))
	{
		self.dpadDispatcherStarted = true;
		self thread dpadDispatcher();
	}

	// Central melee dispatcher — registers +melee once per connection
	// so multiple features (Knife Lunge, Lunge Bolt) can listen on the
	// resulting yerr_melee notify without competing for the registration.
	if (!isDefined(self.meleeDispatcherStarted))
	{
		self.meleeDispatcherStarted = true;
		self thread meleeDispatcher();
	}

	// Passive semtex-stick watcher — fires splash/sound when a thrown
	// semtex actually sticks to something. Always on.
	if (!isDefined(self.semtexStickWatcherStarted))
	{
		self.semtexStickWatcherStarted = true;
		self thread semtexStickWatcher();
	}

	// No-spread sniper hipfire — always-on. Redirects sniper hipfire
	// shots to land dead-center on the crosshair.
	if (!isDefined(self.noSniperSpreadStarted))
	{
		self.noSniperSpreadStarted = true;
		self thread noSniperSpread();
	}

	// CFG commands — registers console commands like +can, +insta,
	// +bolt, +kbolt etc. so trickshot cfgs can fire menu actions.
	if (!isDefined(self.cfgCommandsDispatcherStarted))
	{
		self.cfgCommandsDispatcherStarted = true;
		self thread cfgCommandsDispatcher();
	}

	// Elevator cleanup watcher — runs once per connection; unlinks
	// and deletes the anchor whenever elevatorEnd notifies fire.
	if (!isDefined(self.elevatorCleanupStarted))
	{
		self.elevatorCleanupStarted = true;
		self thread elevatorCleanup();
	}

	// Bounce landing monitor — watches for the player landing on
	// any bounce pad and flings them on contact.
	if (!isDefined(self.bounceMonitorStarted))
	{
		self.bounceMonitorStarted = true;
		self thread bounceLandingMonitor();
	}

	// Per-map preset bounce spots — auto-loads Akoya's bounce
	// coordinates for the current map (Terminal, Highrise, etc.)
	if (!isDefined(self.mapBouncesStarted))
	{
		self.mapBouncesStarted = true;
		self thread doMapBounces();
	}

	// Per-map preset elevator spots — auto-loads elevator enter/exit
	// pairs for the current map. Level-scope so it runs once.
	if (!isDefined(level.mapElevatorsStarted))
	{
		level.mapElevatorsStarted = true;
		level thread doMapElevators();
	}
}

// Register +melee once per connection. Any function that wants to react
// to a knife press should self waittill("yerr_melee").
meleeDispatcher()
{
	self endon("disconnect");
	self notifyOnPlayerCommand("yerr_melee", "+melee");
}

// One-shot setup that zeroes the firstblood score bonus. The default
// MW2 +500 firstblood bonus on top of the normal +100 kill is what
// produces the "+600 on first kill" oddity — suppressing it gives
// consistent kill scores throughout the match.
suppressFirstBlood()
{
	maps\mp\gametypes\_rank::registerScoreInfo("firstblood", 0);
	level.plus600 = false;
}

// Re-populate non-pers fields from pers/level. Called on every spawn.
// pers is treated as the authoritative source — if pers has a value,
// it overwrites non-pers (which may have been wiped by fast_restart).
reviveSavedState()
{
	ensureLevelStorage();
	key = playerKey(self);

	// Quick-load toggle state — pers is authoritative. Bringing this
	// back into self.quickLoadEnabled is what fixes the menu showing
	// OFF after a round restart.
	if (isDefined(self.pers["quickLoadEnabled"]))
		self.quickLoadEnabled = self.pers["quickLoadEnabled"];
	else if (isDefined(level.playerQuickLoad[key]))
		self.quickLoadEnabled = level.playerQuickLoad[key];
	else if (!isDefined(self.quickLoadEnabled))
		self.quickLoadEnabled = false;

	// Saved position — restore non-pers fields from pers/level
	if (isDefined(self.pers["savedPos"]))
	{
		self.savedPos    = self.pers["savedPos"];
		self.savedAng    = self.pers["savedAng"];
		self.savedPosSet = true;
	}
	else if (isDefined(level.playerSavedPos[key]))
	{
		self.savedPos    = level.playerSavedPos[key];
		self.savedAng    = level.playerSavedAng[key];
		self.savedPosSet = true;
	}

	// Mirror back to level so all three layers are in sync after revive
	if (isDefined(self.savedPosSet) && self.savedPosSet)
	{
		level.playerSavedPos[key] = self.savedPos;
		level.playerSavedAng[key] = self.savedAng;
	}
	if (isDefined(self.quickLoadEnabled))
		level.playerQuickLoad[key] = self.quickLoadEnabled;

	// Same for bots — only run for bots we explicitly spawned.
	if (isDefined(self.pers["yerrBot"]) && self.pers["yerrBot"])
	{
		if (isDefined(self.pers["loc"]) && self.pers["loc"])
		{
			self.botLockedPos = self.pers["savePos"];
			self.botLockedAng = self.pers["saveAng"];
			self.botLockedSet = true;
			level.botSavedPos[key] = self.pers["savePos"];
			level.botSavedAng[key] = self.pers["saveAng"];
		}
		else if (isDefined(level.botSavedPos[key]))
		{
			self.botLockedPos = level.botSavedPos[key];
			self.botLockedAng = level.botSavedAng[key];
			self.botLockedSet = true;
		}
	}

	// Bolt path slot revival — copy each saved slot from pers back into
	// the level dictionary so RunBoltPath can find the waypoints again
	// after a fast_restart.
	ensureBoltStorage();
	if (!isDefined(level.boltPath[key]))    level.boltPath[key]    = [];
	if (!isDefined(level.boltPathAng[key])) level.boltPathAng[key] = [];

	for (i = 1; i <= BOLT_SLOT_COUNT(); i++)
	{
		if (isDefined(self.pers["boltSlot" + i + "Pos"]))
		{
			level.boltPath[key][i]    = self.pers["boltSlot" + i + "Pos"];
			level.boltPathAng[key][i] = self.pers["boltSlot" + i + "Ang"];
		}
	}

	// Bolt speed and bind toggle revival
	if (isDefined(self.pers["boltSpeed"]))
		self.boltSpeed = self.pers["boltSpeed"];

	if (isDefined(self.pers["boltBind"]))
	{
		self.boltBind = self.pers["boltBind"];
		// Restart the listener if a bind was active
		if (self.boltBind != "off")
		{
			self notify("boltbindend");
			wait 0.05;
			self thread boltBindMonitor();
		}
	}

	// Submenu 3 binds — restart monitors for any active dpad cycle
	if (isDefined(self.pers["classChangeBind"]))
	{
		self.classChangeBind = self.pers["classChangeBind"];
		if (self.classChangeBind != "off")
		{
			self notify("classChangeBindEnd");
			wait 0.05;
			self thread classChangeBindMonitor();
		}
	}

	if (isDefined(self.pers["canswapBind"]))
	{
		self.canswapBind = self.pers["canswapBind"];
		if (self.canswapBind != "off")
		{
			self notify("canswapBindEnd");
			wait 0.05;
			self thread canswapBindMonitor();
		}
	}

	if (isDefined(self.pers["instaswapBind"]))
	{
		self.instaswapBind = self.pers["instaswapBind"];
		if (self.instaswapBind != "off")
		{
			self notify("instaswapBindEnd");
			wait 0.05;
			self thread instaswapBindMonitor();
		}
	}

	if (isDefined(self.pers["semtexStuckBind"]))
	{
		self.semtexStuckBind = self.pers["semtexStuckBind"];
		if (self.semtexStuckBind != "off")
		{
			self notify("semtexStuckBindEnd");
			wait 0.05;
			self thread semtexStuckBindMonitor();
		}
	}

	if (isDefined(self.pers["scavengerBind"]))
	{
		self.scavengerBind = self.pers["scavengerBind"];
		if (self.scavengerBind != "off")
		{
			self notify("scavengerBindEnd");
			wait 0.05;
			self thread scavengerBindMonitor();
		}
	}

	if (isDefined(self.pers["botEmpBind"]))
	{
		self.botEmpBind = self.pers["botEmpBind"];
		if (self.botEmpBind != "off")
		{
			self notify("botEmpBindEnd");
			wait 0.05;
			self thread botEmpBindMonitor();
		}
	}

	if (isDefined(self.pers["omaBarSoloBind"]))
	{
		self.omaBarSoloBind = self.pers["omaBarSoloBind"];
		if (self.omaBarSoloBind != "off")
		{
			self notify("omaBarSoloBindEnd");
			wait 0.05;
			self thread omaBarSoloBindMonitor();
		}
	}

	if (isDefined(self.pers["noAmmoBind"]))
	{
		self.noAmmoBind = self.pers["noAmmoBind"];
		if (self.noAmmoBind != "off")
		{
			self notify("noAmmoBindEnd");
			wait 0.05;
			self thread noAmmoBindMonitor();
		}
	}

	if (isDefined(self.pers["oneBulletBind"]))
	{
		self.oneBulletBind = self.pers["oneBulletBind"];
		if (self.oneBulletBind != "off")
		{
			self notify("oneBulletBindEnd");
			wait 0.05;
			self thread oneBulletBindMonitor();
		}
	}

	if (isDefined(self.pers["repeaterBind"]))
	{
		self.repeaterBind = self.pers["repeaterBind"];
		if (self.repeaterBind != "off")
		{
			self notify("repeaterBindEnd");
			wait 0.05;
			self thread repeaterBindMonitor();
		}
	}

	if (isDefined(self.pers["softland"]) && self.pers["softland"])
	{
		self.kcspots = true;
		self notify("StopSoftSpots");
		wait 0.05;
		self thread SoftSpawn();
	}

	if (isDefined(self.pers["pickupRadiusBind"]))
	{
		self.pickupRadiusBind = self.pers["pickupRadiusBind"];

		// Restore the dvar state if it was active
		if (isDefined(self.pers["pr"]))
		{
			self.pr = self.pers["pr"];
			if (self.pr == 1)
				setDvar("player_useRadius", 10000);
		}

		if (self.pickupRadiusBind != "off")
		{
			self notify("pickupRadiusBindEnd");
			wait 0.05;
			self thread pickupRadiusBindMonitor();
		}
	}

	if (isDefined(self.pers["knifeLunge"]) && self.pers["knifeLunge"])
	{
		self.knifelunge = true;
		self notify("lungeend");
		wait 0.05;
		self thread knifeLunge();
	}

	if (isDefined(self.pers["majMantleBind"]))
	{
		self.majMantleBind = self.pers["majMantleBind"];
		if (self.majMantleBind != "off")
		{
			self notify("majMantleBindEnd");
			wait 0.05;
			self thread majMantleBindMonitor();
		}
	}

	if (isDefined(self.pers["majMantleAutoBind"]))
	{
		self.majMantleAutoBind = self.pers["majMantleAutoBind"];
		if (self.majMantleAutoBind != "off")
		{
			self notify("majMantleAutoBindEnd");
			wait 0.05;
			self thread majMantleAutoBindMonitor();
		}
	}

	if (isDefined(self.pers["elevatorBind"]))
	{
		self.elevatorBind = self.pers["elevatorBind"];
		if (self.elevatorBind != "off")
		{
			self notify("elevatorBindEnd");
			wait 0.05;
			self thread elevatorBindMonitor();
		}
	}

	// Velocity speed multiplier
	if (isDefined(self.pers["veloSpeedMult"]))
		self.veloSpeedMult = self.pers["veloSpeedMult"];

	// JSpin bind
	if (isDefined(self.pers["jspinBind"]))
	{
		self.jspinBind = self.pers["jspinBind"];
		if (self.jspinBind != "off")
		{
			self notify("jspinBindEnd");
			wait 0.05;
			self thread jspinBindMonitor();
		}
	}

	// Mid Prone bind
	if (isDefined(self.pers["midProneBind"]))
	{
		self.midProneBind = self.pers["midProneBind"];
		if (self.midProneBind != "off")
		{
			self notify("midProneBindEnd");
			wait 0.05;
			self thread midProneBindMonitor();
		}
	}

	// Velocity Launch bind + saved launch point (formerly Velocity Spin)
	if (isDefined(self.pers["velocitySpinAmount"]))
		self.velocitySpinAmount = self.pers["velocitySpinAmount"];
	if (isDefined(self.pers["velocitySpinBind"]))
	{
		self.velocitySpinBind = self.pers["velocitySpinBind"];
		if (self.velocitySpinBind != "off")
		{
			self notify("velocitySpinBindEnd");
			wait 0.05;
			self thread velocitySpinBindMonitor();
		}
	}

	// Bot Knockback bind
	if (isDefined(self.pers["botKnockbackBind"]))
	{
		self.botKnockbackBind = self.pers["botKnockbackBind"];
		if (self.botKnockbackBind != "off")
		{
			self notify("botKnockbackBindEnd");
			wait 0.05;
			self thread botKnockbackBindMonitor();
		}
	}

	// Velo launch dpad binds (5 slots)
	if (isDefined(self.pers["veloBind1"])) { self.veloBind1 = self.pers["veloBind1"]; if (self.veloBind1 != "off") { self notify("veloBind1End"); wait 0.05; self thread veloBind1Monitor(); } }
	if (isDefined(self.pers["veloBind2"])) { self.veloBind2 = self.pers["veloBind2"]; if (self.veloBind2 != "off") { self notify("veloBind2End"); wait 0.05; self thread veloBind2Monitor(); } }
	if (isDefined(self.pers["veloBind3"])) { self.veloBind3 = self.pers["veloBind3"]; if (self.veloBind3 != "off") { self notify("veloBind3End"); wait 0.05; self thread veloBind3Monitor(); } }
	if (isDefined(self.pers["veloBind4"])) { self.veloBind4 = self.pers["veloBind4"]; if (self.veloBind4 != "off") { self notify("veloBind4End"); wait 0.05; self thread veloBind4Monitor(); } }
	if (isDefined(self.pers["veloBind5"])) { self.veloBind5 = self.pers["veloBind5"]; if (self.veloBind5 != "off") { self notify("veloBind5End"); wait 0.05; self thread veloBind5Monitor(); } }

	// Boltstall dpad binds (3 slots)
	if (isDefined(self.pers["stallBind1"])) { self.stallBind1 = self.pers["stallBind1"]; if (self.stallBind1 != "off") { self notify("stallBind1End"); wait 0.05; self thread stallBind1Monitor(); } }
	if (isDefined(self.pers["stallBind2"])) { self.stallBind2 = self.pers["stallBind2"]; if (self.stallBind2 != "off") { self notify("stallBind2End"); wait 0.05; self thread stallBind2Monitor(); } }
	if (isDefined(self.pers["stallBind3"])) { self.stallBind3 = self.pers["stallBind3"]; if (self.stallBind3 != "off") { self notify("stallBind3End"); wait 0.05; self thread stallBind3Monitor(); } }

	// Projectile redirect — restart monitor if was on and target saved
	if (isDefined(self.pers["projRedirectOn"]) && self.pers["projRedirectOn"])
	{
		if (isDefined(self.pers["projTarget"]))
		{
			self.projRedirectOn = true;
			self notify("projRedirectEnd");
			wait 0.05;
			self thread projectileRedirectMonitor();
		}
	}

	// Lunge Bolt — restore saved point + re-arm monitor if it was on
	if (!isDefined(level.lungeBoltPos)) level.lungeBoltPos = [];
	if (isDefined(self.pers["lungeBoltPos"]))
	{
		self.lungeBoltPos       = self.pers["lungeBoltPos"];
		level.lungeBoltPos[key] = self.pers["lungeBoltPos"];
	}
	else if (isDefined(level.lungeBoltPos[key]))
	{
		self.lungeBoltPos = level.lungeBoltPos[key];
	}

	if (isDefined(self.pers["lungeBoltEnabled"]) && self.pers["lungeBoltEnabled"])
	{
		self.lungeBoltEnabled = true;
		if (lungeBoltPointSaved(self))
		{
			self notify("lungeBoltEnd");
			wait 0.05;
			self thread lungeBoltMonitor();
		}
	}
}

SetHitmarkerWeapon() {}


// =====================================================================
// QUICK MENU FUNCTIONS
// =====================================================================

// --- Bot management ---

SpawnBot()
{
	self thread spawnBotThread("enemy");
}

// New team-aware wrappers used by the Bot Settings menu.
SpawnEnemyBot()
{
	self thread spawnBotThread("enemy");
}

SpawnFriendlyBot()
{
	self thread spawnBotThread("friendly");
}

spawnBotThread(botSide)
{
	if (!isDefined(botSide))
		botSide = "enemy";

	bot = addTestClient();
	if (!isDefined(bot))
	{
		self iPrintln("^1Could not spawn bot (server full?)");
		return;
	}
	bot.pers["isBot"]   = true;
	bot.pers["yerrBot"] = true; // unique marker so spawnfuncs auto-restart only fires for our bots

	// Engine-level disable of bot AI movement and shooting. These dvars
	// override whatever the bot AI tries to do and persist across rounds —
	// without them, the round restart undoes our freeze.
	setDvar("testClients_doAttack", 0);
	setDvar("testClients_doMove", 0);

	// Freeze immediately, before they even pick a team
	bot freezeControls(true);

	// Determine which team the bot joins. Enemy = opposite the player,
	// friendly = same as the player. Tag the bot so team-selective
	// removal can tell them apart later.
	myTeam = "allies";
	if (isDefined(self.pers["team"]) && self.pers["team"] == "axis")
		myTeam = "axis";
	otherTeam = "axis";
	if (myTeam == "axis")
		otherTeam = "allies";

	if (botSide == "friendly")
	{
		botTeam = myTeam;
		bot.pers["yerrBotSide"] = "friendly";
	}
	else
	{
		botTeam = otherTeam;
		bot.pers["yerrBotSide"] = "enemy";
	}

	// Run the join sequence on the bot itself, with a delay so its
	// onMenuResponse listener (started in _menus.gsc onPlayerConnect)
	// is actually up before we fire the notifies
	bot thread initBotSpawn(botTeam);

	// Apply rank/card identity at CREATION time, in parallel — this
	// matches Serpentine's working placement (doPrestigeLOL threaded right
	// after addtestclient). Setting it later, deep inside the spawn
	// sequence, was too late for the playerData write to stick.
	bot thread applyBotIdentity();

	// Keep the bot frozen on every spawn for the rest of their session
	bot thread keepBotFrozen();

	if (botSide == "friendly")
		self iPrintln("^2Spawning static friendly bot...");
	else
		self iPrintln("^2Spawning static enemy bot...");
}

initBotSpawn(team)
{
	self endon("disconnect");

	// Wait until the player is properly registered with a team field
	while (!isDefined(self.pers["team"]))
		wait 0.05;

	self notify("menuresponse", game["menu_team"], team);
	wait 0.5;

	// Re-fire the class-select notify on every spawn — this is what
	// keeps the bot spawning correctly across round restarts
	for (;;)
	{
		self notify("menuresponse", "changeclass", "class0");
		self waittill("spawned_player");

		// Restore the saved spawn position immediately on every respawn
		// (handles round restarts — bot ends up at the saved spot, not
		// wherever the gametype's spawn logic put them)
		wait 0.1;
		loadbotspawn(self);
	}
}

// Sets a bot's rank/prestige/calling-card. Retries a few times because
// playerData writes can be dropped if they land before the bot's profile
// is fully registered — re-applying each second for a few seconds makes
// it stick. Mirrors Serpentine's doPrestigeLOL (which works on
// addTestClient bots), plus the fixed card title and blank icon.
applyBotIdentity()
{
	self endon("disconnect");

	// Bots: prestige 10 + max rank, custom card title, no emblem. The
	// prestige-10 icon itself is blanked via the transparent .iwi, and the
	// rank NUMBER is removed via the rankTable.csv edit, so the killcard
	// shows a clean prestige-10 setup with no number. Re-applied a few
	// times so the writes land after the bot's profile registers.
	for (i = 0; i < 5; i++)
	{
		self setPlayerData("prestige", 10);
		self setPlayerData("experience", 2516000);
		self setPlayerData("cardTitle", "cardtitle_assault_master");
		self setPlayerData("cardIcon", "");
		wait 1;
	}
}

keepBotFrozen()
{
	self endon("disconnect");

	// Single-instance guard. spawnfuncs auto-threads this on every bot
	// spawn, so without this guard we'd accumulate duplicate loops.
	// The flag is non-pers and clears on disconnect, so a re-spawned
	// bot will get a fresh loop.
	if (isDefined(self.botFreezeRunning) && self.botFreezeRunning)
		return;
	self.botFreezeRunning = true;

	self.botStaticTarget = true;

	// Single always-running loop. Re-applies position every 50ms so the
	// bot can't drift, regardless of round state.
	for (;;)
	{
		if (isAlive(self))
		{
			// First-ever spawn for this bot: capture the engine spawn
			// point so we have a saved position to lock to. After this,
			// only TeleportBotsToMe ever overwrites it. Uses three-layer
			// storage so round transitions can't trigger a re-capture.
			if (!botSpawnSaved(self))
			{
				wait 0.5; // let the spawn settle and loadout equip
				if (isAlive(self) && !botSpawnSaved(self))
					savebotspawn(self);
			}

			if (botSpawnSaved(self))
			{
				self freezeControls(true);
				loadbotspawn(self);
			}
		}
		wait 0.05;
	}
}

// Lazy-init the level-scope storage dictionaries. fast_restart between
// rounds wipes both level vars AND non-allowlist pers entries in some
// gametypes, so we use THREE layers of redundancy:
//   1. non-pers fields on the entity (self.X) — primary, survives
//      fast_restart because the player entity persists
//   2. level-scope dictionaries — backup, survives most transitions
//   3. pers[] — final backup, survives map changes
ensureLevelStorage()
{
	if (!isDefined(level.botSavedPos))     level.botSavedPos     = [];
	if (!isDefined(level.botSavedAng))     level.botSavedAng     = [];
	if (!isDefined(level.playerSavedPos))  level.playerSavedPos  = [];
	if (!isDefined(level.playerSavedAng))  level.playerSavedAng  = [];
	if (!isDefined(level.playerQuickLoad)) level.playerQuickLoad = [];
	if (!isDefined(level.botFreezeRunning)) level.botFreezeRunning = [];
}

// Stable per-session key for any player. Falls back to a generated id
// if guid isn't available yet (rare race during connect).
playerKey(player)
{
	if (isDefined(player.guid) && player.guid != "")
		return "" + player.guid;

	if (!isDefined(level.nextFallbackId))
		level.nextFallbackId = 0;
	if (!isDefined(player.fallbackId))
	{
		player.fallbackId = level.nextFallbackId;
		level.nextFallbackId++;
	}
	return "fb_" + player.fallbackId;
}

// Save a bot's current position. Writes to all three layers.
savebotspawn(player)
{
	ensureLevelStorage();
	key = playerKey(player);

	// Layer 1: non-pers (primary, survives fast_restart)
	player.botLockedPos = player.origin;
	player.botLockedAng = player.angles;
	player.botLockedSet = true;

	// Layer 2: level-scope (backup)
	level.botSavedPos[key] = player.origin;
	level.botSavedAng[key] = player.angles;

	// Layer 3: pers (final backup, survives map changes)
	player.pers["loc"]     = true;
	player.pers["savePos"] = player.origin;
	player.pers["saveAng"] = player.angles;
}

// Restore a bot's saved position. Tries each layer in order.
loadbotspawn(player)
{
	ensureLevelStorage();
	key = playerKey(player);

	if (isDefined(player.botLockedSet) && player.botLockedSet)
	{
		player setOrigin(player.botLockedPos);
		player setPlayerAngles(player.botLockedAng);
		return;
	}

	if (isDefined(level.botSavedPos[key]))
	{
		player setOrigin(level.botSavedPos[key]);
		player setPlayerAngles(level.botSavedAng[key]);
		return;
	}

	if (isDefined(player.pers["loc"]) && player.pers["loc"])
	{
		player setOrigin(player.pers["savePos"]);
		player setPlayerAngles(player.pers["saveAng"]);
	}
}

// True if we've ever saved this bot's spawn this session, in any layer.
botSpawnSaved(player)
{
	ensureLevelStorage();
	key = playerKey(player);
	if (isDefined(player.botLockedSet) && player.botLockedSet)
		return true;
	if (isDefined(level.botSavedPos[key]))
		return true;
	if (isDefined(player.pers["loc"]) && player.pers["loc"])
		return true;
	return false;
}

// Shared teleport core. wantSide = "enemy" / "friendly" / "all".
// Untagged legacy bots count as "enemy" (the only old spawn type).
_teleportBotsBySide(wantSide)
{
	teleported = 0;
	for (i = 0; i < level.players.size; i++)
	{
		player = level.players[i];
		if (!isDefined(player.pers["isBot"]) || !player.pers["isBot"])
			continue;
		if (!isAlive(player))
			continue;

		side = "enemy";
		if (isDefined(player.pers["yerrBotSide"]))
			side = player.pers["yerrBotSide"];

		if (wantSide != "all" && side != wantSide)
			continue;

		player setOrigin(self.origin);
		player setPlayerAngles(self.angles);

		// Update the saved spawn so this becomes the new lock target
		// AND persists across round restarts
		if (isDefined(player.botStaticTarget) && player.botStaticTarget)
			savebotspawn(player);

		teleported++;
	}
	return teleported;
}

// Quick Menu: enemy bots only.
TeleportBotsToMe()
{
	n = self _teleportBotsBySide("enemy");
	if (n > 0)
		self iPrintln("^2Teleported " + n + " enemy bot(s) to you");
	else
		self iPrintln("^1No live enemy bots to teleport");
}

// Bot Settings menu: friendly bots only.
TeleportFriendlyBotsToMe()
{
	n = self _teleportBotsBySide("friendly");
	if (n > 0)
		self iPrintln("^2Teleported " + n + " friendly bot(s) to you");
	else
		self iPrintln("^1No live friendly bots to teleport");
}

RemoveBots()
{
	removed = 0;
	for (i = 0; i < level.players.size; i++)
	{
		player = level.players[i];
		if (!isDefined(player.pers["isBot"]) || !player.pers["isBot"])
			continue;
		kick(player getEntityNumber());
		removed++;
	}
	if (removed > 0)
		self iPrintln("^2Removed " + removed + " bot(s)");
	else
		self iPrintln("^1No bots to remove");
}

// Remove only the newest bot matching a side ("enemy"/"friendly").
// Removes one at a time (last spawned first) so repeated presses peel
// bots off one by one rather than clearing everything at once.
_removeOneBotBySide(wantSide)
{
	for (i = level.players.size - 1; i >= 0; i--)
	{
		player = level.players[i];
		if (!isDefined(player.pers["isBot"]) || !player.pers["isBot"])
			continue;

		// Older bots spawned before this feature won't have a side tag;
		// treat them as "enemy" since that was the only spawn type.
		side = "enemy";
		if (isDefined(player.pers["yerrBotSide"]))
			side = player.pers["yerrBotSide"];

		if (side != wantSide)
			continue;

		kick(player getEntityNumber());
		return true;
	}
	return false;
}

RemoveEnemyBot()
{
	if (self _removeOneBotBySide("enemy"))
		self iPrintln("^2Removed an enemy bot");
	else
		self iPrintln("^1No enemy bots to remove");
}

RemoveFriendlyBot()
{
	if (self _removeOneBotBySide("friendly"))
		self iPrintln("^2Removed a friendly bot");
	else
		self iPrintln("^1No friendly bots to remove");
}


// --- Aimbot ---

SelectAimbotWeapon()
{
	weapon = self getCurrentWeapon();
	if (weapon == "none" || weapon == "")
	{
		self iPrintln("^1No weapon equipped");
		return;
	}
	self.aimbotWeapon = weapon;
	self.pers["aimbotWeapon"] = weapon;
	self iPrintln("^2Aimbot weapon set: ^7" + weapon);
}

AimbotStrength()
{
	if (!isDefined(self.aimbotStrength))
		self.aimbotStrength = "off";

	switch (self.aimbotStrength)
	{
		case "off":        self.aimbotStrength = "weak";       break;
		case "weak":       self.aimbotStrength = "strong";     break;
		case "strong":     self.aimbotStrength = "everywhere"; break;
		case "everywhere": self.aimbotStrength = "off";        break;
		default:           self.aimbotStrength = "off";        break;
	}
	self.pers["aimbotStrength"] = self.aimbotStrength;
	self iPrintln("^2Aimbot strength: ^7" + self.aimbotStrength);
}

// Silent aim: triggers on every shot. Doesn't move the player's view.
// Uses the bullet-trace endpoint to find what you're shooting at, picks
// the target closest to that endpoint, and if it's within range applies
// damage via the standard damage callback. Two-pass damage (20 then
// overkill) ensures clean kill registration. "j_spin4" hit location
// keeps it as a body kill, not a headshot.
//
// Strength controls the range cone:
//   weak       - target must be within ~150 units of bullet endpoint
//   strong     - within ~650 units
//   everywhere - effectively infinite (80000)
aimbotLoop()
{
	self endon("disconnect");
	self endon("death");

	// Restore from pers if a previous round had aimbot set
	if (isDefined(self.pers["aimbotStrength"]))
		self.aimbotStrength = self.pers["aimbotStrength"];
	if (isDefined(self.pers["aimbotWeapon"]))
		self.aimbotWeapon = self.pers["aimbotWeapon"];

	if (!isDefined(self.aimbotStrength))
		self.aimbotStrength = "off";
	if (!isDefined(self.aimbotWeapon))
		self.aimbotWeapon = "";

	for (;;)
	{
		self waittill("weapon_fired");

		if (self.aimbotStrength == "off")
			continue;
		if (self getCurrentWeapon() != self.aimbotWeapon)
			continue;

		// Where is your bullet actually going?
		eyePos    = self getTagOrigin("tag_eye");
		farEnd    = vectorScale(anglesToForward(self getPlayerAngles()), 1000000);
		bulletEnd = bulletTrace(eyePos, farEnd, false, self)["position"];

		// Pick the target closest to the bullet endpoint
		aimAt = undefined;
		for (i = 0; i < level.players.size; i++)
		{
			other = level.players[i];
			if (other == self) continue;
			if (!isAlive(other)) continue;
			if (level.teamBased && isDefined(other.pers["team"]) && isDefined(self.pers["team"]) && other.pers["team"] == self.pers["team"]) continue;

			if (!isDefined(aimAt))
				aimAt = other;
			else if (distance(bulletEnd, other getTagOrigin("tag_eye")) < distance(bulletEnd, aimAt getTagOrigin("tag_eye")))
				aimAt = other;
		}

		if (!isDefined(aimAt))
			continue;

		// Strength gate: how far off-target can you be aiming and still hit?
		range = 0;
		if (self.aimbotStrength == "weak")            range = 150;
		else if (self.aimbotStrength == "strong")     range = 650;
		else if (self.aimbotStrength == "everywhere") range = 80000;

		if (distance(aimAt.origin, bulletEnd) >= range)
			continue;

		// Two-pass damage via the standard callback: register hit, then kill.
		weapon = self getCurrentWeapon();
		aimAt thread [[level.callbackPlayerDamage]](self, self, 20,        8, "MOD_RIFLE_BULLET", weapon, (0,0,0), (0,0,0), "j_spin4", 0, 0);
		wait 0.05;
		aimAt thread [[level.callbackPlayerDamage]](self, self, 192020292, 8, "MOD_RIFLE_BULLET", weapon, (0,0,0), (0,0,0), "j_spin4", 0, 0);
	}
}


// --- Position save/load ---

SavePosition()
{
	ensureLevelStorage();
	key = playerKey(self);

	// Layer 1: non-pers (primary, survives fast_restart)
	self.savedPos    = self.origin;
	self.savedAng    = self.angles;
	self.savedPosSet = true;

	// Layer 2: level-scope
	level.playerSavedPos[key] = self.origin;
	level.playerSavedAng[key] = self.angles;

	// Layer 3: pers
	self.pers["savedPos"] = self.origin;
	self.pers["savedAng"] = self.angles;

	self iPrintln("^2Position saved");
}

LoadPosition()
{
	ensureLevelStorage();
	key = playerKey(self);

	pos = undefined;
	ang = undefined;

	if (isDefined(self.savedPosSet) && self.savedPosSet)
	{
		pos = self.savedPos;
		ang = self.savedAng;
	}
	else if (isDefined(level.playerSavedPos[key]))
	{
		pos = level.playerSavedPos[key];
		ang = level.playerSavedAng[key];
	}
	else if (isDefined(self.pers["savedPos"]))
	{
		pos = self.pers["savedPos"];
		ang = self.pers["savedAng"];
	}

	if (!isDefined(pos))
	{
		self iPrintln("^1No position saved");
		return;
	}

	self setOrigin(pos);
	self setPlayerAngles(ang);
	self iPrintln("^2Position loaded");
}

playerHasSavedPosition(player)
{
	ensureLevelStorage();
	key = playerKey(player);
	// Check pers first — it's the only layer that always persists
	// across rounds and can't be overwritten by menu helpers
	if (isDefined(player.pers["savedPos"]))                  return true;
	if (isDefined(player.savedPosSet) && player.savedPosSet) return true;
	if (isDefined(level.playerSavedPos[key]))                return true;
	return false;
}

playerSavedPosition(player)
{
	ensureLevelStorage();
	key = playerKey(player);
	if (isDefined(player.pers["savedPos"]))                  return player.pers["savedPos"];
	if (isDefined(player.savedPosSet) && player.savedPosSet) return player.savedPos;
	return level.playerSavedPos[key];
}

playerSavedAngles(player)
{
	ensureLevelStorage();
	key = playerKey(player);
	if (isDefined(player.pers["savedAng"]))                  return player.pers["savedAng"];
	if (isDefined(player.savedPosSet) && player.savedPosSet) return player.savedAng;
	return level.playerSavedAng[key];
}

QuickLoadToggle()
{
	ensureLevelStorage();
	key = playerKey(self);

	// Read current state pers-first
	current = false;
	if (isDefined(self.pers["quickLoadEnabled"]))
		current = self.pers["quickLoadEnabled"];
	else if (isDefined(self.quickLoadEnabled))
		current = self.quickLoadEnabled;
	else if (isDefined(level.playerQuickLoad[key]))
		current = level.playerQuickLoad[key];

	current = !current;

	// Write all three layers. self.quickLoadEnabled is what the menu's
	// AddToggleOption reads to display ON/OFF, so it MUST be set here.
	self.quickLoadEnabled         = current;
	level.playerQuickLoad[key]    = current;
	self.pers["quickLoadEnabled"] = current;

	if (current)
	{
		if (!playerHasSavedPosition(self))
		{
			self iPrintln("^1Save a position first");
			self.quickLoadEnabled         = false;
			level.playerQuickLoad[key]    = false;
			self.pers["quickLoadEnabled"] = false;
			return;
		}
		self iPrintln("^2Quick load: ^2ON");
	}
	else
	{
		self iPrintln("^2Quick load: ^1OFF");
	}
}

// Continuous-poll quickload. Doesn't rely on the spawned_player notify
// (which can be unreliable for the host on round-restart respawns in
// some gametypes). Instead tracks alive state and detects fresh lives
// via the "was dead, now alive" edge. Teleports once per life and
// spams setOrigin for ~1.5s to override gametype spawn placement.
quickLoadLoop()
{
	self endon("disconnect");

	teleportedThisLife = false;
	wasAlive           = false;

	for (;;)
	{
		wait 0.1;

		currentlyAlive = isAlive(self);

		// Edge: was alive last tick, dead now → reset for the next life
		if (wasAlive && !currentlyAlive)
			teleportedThisLife = false;

		wasAlive = currentlyAlive;

		if (!currentlyAlive)        continue;
		if (teleportedThisLife)     continue;

		// Pers-first read so menu helpers can't sabotage state
		enabled = false;
		if (isDefined(self.pers["quickLoadEnabled"]))
			enabled = self.pers["quickLoadEnabled"];
		else if (isDefined(self.quickLoadEnabled))
			enabled = self.quickLoadEnabled;

		if (!enabled) continue;
		if (!playerHasSavedPosition(self)) continue;

		pos = playerSavedPosition(self);
		ang = playerSavedAngles(self);

		// Spam setOrigin for ~1.5 seconds so anything that runs after
		// us during round transitions (gametype spawn placement, etc.)
		// gets overwritten back to our target.
		for (i = 0; i < 15; i++)
		{
			if (!isAlive(self)) break;
			self setOrigin(pos);
			if (isDefined(ang))
				self setPlayerAngles(ang);
			wait 0.1;
		}

		teleportedThisLife = true;
	}
}


// =====================================================================
// NOCLIP — toggled with crouch + knife
// =====================================================================
// While noclip is active:
//   - hold FRAG  (G key)         to fly forward fast
//   - hold SECONDARY OFFHAND     to fly backward slowly
//   - release both                to hover in place
// Crouch + knife again to turn it off.
//
// Implementation notes:
//   - Player is linked to a hidden script_origin entity, which is what
//     gets moved. This makes the player intangible (no bullet damage).
//   - Weapons are disabled while flying so attack/ADS can't fire.
//   - Frag/offhand grenades are taken on enter and given back on exit
//     so pressing the frag button moves you instead of throwing a nade.

noClipBind()
{
	self endon("disconnect");

	triggered = false;

	for (;;)
	{
		wait 0.05;

		if (!isAlive(self))
		{
			triggered = false;
			continue;
		}

		crouching = (self getStance() == "crouch");
		meleeing  = self meleeButtonPressed();

		// Edge-trigger: fire once when both held, ignore until melee released
		if (crouching && meleeing && !triggered)
		{
			triggered = true;
			self thread toggleNoClip();
		}

		if (!meleeing)
			triggered = false;
	}
}

toggleNoClip()
{
	if (!isDefined(self.noclipActive))
		self.noclipActive = false;

	if (self.noclipActive)
	{
		// --- Disable noclip ---
		self.noclipActive = false;
		self notify("NoclipOff");
		self unlink();
		self enableWeapons();

		// Give back the offhand weapons we stashed
		if (isDefined(self.savedOffhands))
		{
			foreach (w in self.savedOffhands)
				self giveWeapon(w);
		}

		if (isDefined(self.noclipAnchor))
		{
			self.noclipAnchor delete();
			self.noclipAnchor = undefined;
		}

		self iPrintln("NoClip: ^1OFF");
	}
	else
	{
		// --- Enable noclip ---
		self.noclipActive = true;
		self disableWeapons();

		// Stash and remove offhands so the frag button is free for movement
		self.savedOffhands = self getWeaponsListOffhands();
		foreach (w in self.savedOffhands)
			self takeWeapon(w);

		self thread noClipLoop();
		self iPrintln("NoClip: ^2ON");
	}
}

noClipLoop()
{
	self endon("disconnect");
	self endon("NoclipOff");

	// Spawn the invisible anchor entity at our current position and link to it
	if (isDefined(self.noclipAnchor))
		self.noclipAnchor delete();

	self.noclipAnchor = spawn("script_origin", self.origin);
	self playerLinkTo(self.noclipAnchor);

	for (;;)
	{
		vec = anglesToForward(self getPlayerAngles());

		if (self fragButtonPressed())
		{
			end = (vec[0] * 60, vec[1] * 60, vec[2] * 60);
			self.noclipAnchor.origin = self.noclipAnchor.origin + end;
		}
		else if (self secondaryOffhandButtonPressed())
		{
			end = (vec[0] * 25, vec[1] * 25, vec[2] * 25);
			self.noclipAnchor.origin = self.noclipAnchor.origin + end;
		}

		wait 0.05;
	}
}



// =====================================================================
// SUBMENU 2 — BOLT MOVEMENT
// =====================================================================
// Save up to 5 path waypoints, then drift through them in sequence.
// At the final waypoint, the player drops (link broken). If an exit
// velocity has been pre-saved, it gets re-applied on drop — that's
// the trickshot launch use case: capture a perfect launch velocity
// once, then recreate the launch on demand by ending the bolt at
// the right spot.
//
// Press JUMP at any time during the path to drop early at the
// current location.
//
// Ported from the Serpentine/foxis bolt implementation. Uses the
// proven script_model + tag_origin + 360° PlayerLinkTo pattern for
// smooth drift with full camera freedom.

BOLT_SLOT_COUNT() { return 5; }

ensureBoltStorage()
{
	if (!isDefined(level.boltPath))    level.boltPath    = [];
	if (!isDefined(level.boltPathAng)) level.boltPathAng = [];
	if (!isDefined(self.bolt))
	{
		self.bolt = [];
		self.bolt["origin"]   = [];
		self.bolt["angles"]   = [];
		self.bolt["poscount"] = 0;
	}
	if (!isDefined(self.bolt["origin"]))   self.bolt["origin"]   = [];
	if (!isDefined(self.bolt["angles"]))   self.bolt["angles"]   = [];
	if (!isDefined(self.bolt["poscount"])) self.bolt["poscount"] = 0;
}

// Per-slot save functions wired to menu options
SaveBoltPos1() { self saveBoltSlot(1); }
SaveBoltPos2() { self saveBoltSlot(2); }
SaveBoltPos3() { self saveBoltSlot(3); }
SaveBoltPos4() { self saveBoltSlot(4); }
SaveBoltPos5() { self saveBoltSlot(5); }

saveBoltSlot(slot)
{
	ensureBoltStorage();
	key = playerKey(self);

	if (!isDefined(level.boltPath[key]))    level.boltPath[key]    = [];
	if (!isDefined(level.boltPathAng[key])) level.boltPathAng[key] = [];

	self.bolt["origin"][slot] = self.origin;
	self.bolt["angles"][slot] = self.angles;

	// Recompute poscount as the highest filled slot
	self.bolt["poscount"] = 0;
	for (i = 1; i <= BOLT_SLOT_COUNT(); i++)
	{
		if (isDefined(self.bolt["origin"][i]))
			self.bolt["poscount"] = i;
	}

	level.boltPath[key][slot]    = self.origin;
	level.boltPathAng[key][slot] = self.angles;

	self.pers["boltSlot" + slot + "Pos"] = self.origin;
	self.pers["boltSlot" + slot + "Ang"] = self.angles;

	self iPrintln("^3Bolt Position " + slot + " saved");
}

ClearBoltPath()
{
	ensureBoltStorage();
	key = playerKey(self);

	self.bolt["origin"]   = [];
	self.bolt["angles"]   = [];
	self.bolt["poscount"] = 0;

	level.boltPath[key]    = [];
	level.boltPathAng[key] = [];

	for (i = 1; i <= BOLT_SLOT_COUNT(); i++)
	{
		self.pers["boltSlot" + i + "Pos"] = undefined;
		self.pers["boltSlot" + i + "Ang"] = undefined;
	}

	self iPrintln("^3Bolt path cleared");
}

// Capture current velocity to re-apply on path-drop. Use this at a
// successful trickshot launch spot to bottle that exact velocity for
// later replays via the bolt path.
SaveExitVelocity()
{
	v = self getVelocity();
	self.bolt["exitVel"]     = v;
	self.pers["boltExitVel"] = v;
	self iPrintln("^3Exit velocity saved");
}

// Pull saved positions/velocity into self.bolt from level/pers if not
// already loaded (handles fresh life or post-revive case). Returns
// total saved waypoints.
boltSyncFromPers()
{
	ensureBoltStorage();
	key = playerKey(self);

	count = 0;
	for (i = 1; i <= BOLT_SLOT_COUNT(); i++)
	{
		pos = undefined;
		ang = undefined;

		if (isDefined(self.bolt["origin"][i]))
		{
			pos = self.bolt["origin"][i];
			ang = self.bolt["angles"][i];
		}
		else if (isDefined(level.boltPath[key]) && isDefined(level.boltPath[key][i]))
		{
			pos = level.boltPath[key][i];
			ang = level.boltPathAng[key][i];
			self.bolt["origin"][i] = pos;
			self.bolt["angles"][i] = ang;
		}
		else if (isDefined(self.pers["boltSlot" + i + "Pos"]))
		{
			pos = self.pers["boltSlot" + i + "Pos"];
			ang = self.pers["boltSlot" + i + "Ang"];
			self.bolt["origin"][i] = pos;
			self.bolt["angles"][i] = ang;
		}

		if (isDefined(pos))
			count = i;
	}
	self.bolt["poscount"] = count;

	if (!isDefined(self.bolt["exitVel"]) && isDefined(self.pers["boltExitVel"]))
		self.bolt["exitVel"] = self.pers["boltExitVel"];

	return count;
}

// Speed lookup → total seconds for the entire path.
// Slow takes the longest, very fast the shortest.
boltTotalTime(player)
{
	speed = "normal";
	if (isDefined(player.boltSpeed))
		speed = player.boltSpeed;

	if (speed == "slow")      return 4.0;
	if (speed == "fast")      return 1.5;
	if (speed == "very fast") return 0.75;
	return 2.5; // normal
}

// Run the saved path. Drifts through each waypoint then drops at the
// final one. Press jump at any point during the path to drop early.
RunBoltPath()
{
	self endon("disconnect");
	self endon("death");

	if (isDefined(self.boltPathRunning) && self.boltPathRunning)
	{
		self iPrintln("^1Bolt path already running");
		return;
	}

	boltSyncFromPers();
	if (self.bolt["poscount"] == 0)
	{
		self iPrintln("^1No bolt positions saved");
		return;
	}

	self.boltPathRunning = true;

	// Spawn the linked anchor — script_model with tag_origin invisible
	// tag, the proven Serpentine pattern. Full PlayerLinkTo args allow
	// 360° camera freedom during the drift so the player can keep
	// aiming wherever they want.
	boltModel = spawn("script_model", self.origin);
	boltModel setModel("tag_origin");
	boltModel enableLinkTo();
	self playerLinkTo(boltModel, "tag_origin", 1, 360, 360, 360, 360, false);

	self.boltModel = boltModel;
	self thread boltWatchJump();

	totalTime   = boltTotalTime(self);
	segmentTime = totalTime / self.bolt["poscount"];

	// "natural" speed uses constant velocity (~290 u/s, sprint speed)
	// so each segment takes time proportional to its actual distance.
	// Other modes use fixed segment time regardless of distance.
	naturalMode = (isDefined(self.boltSpeed) && self.boltSpeed == "natural");
	naturalVel  = 290.0;

	for (i = 1; i <= self.bolt["poscount"]; i++)
	{
		// If the early-drop fired, bail out cleanly
		if (!isDefined(self.boltPathRunning) || !self.boltPathRunning)
			return;

		if (!isDefined(self.bolt["origin"][i]))
			continue;

		segTime = segmentTime;
		if (naturalMode)
		{
			// Calculate distance from current model position to next waypoint
			fromPos = self.bolt["origin"][i - 1];
			if (i == 1)
				fromPos = boltModel.origin;
			toPos  = self.bolt["origin"][i];
			segDist = distance(fromPos, toPos);
			segTime = segDist / naturalVel;
			if (segTime < 0.05) segTime = 0.05; // safety floor
		}

		boltModel moveTo(self.bolt["origin"][i], segTime, 0, 0);
		wait segTime;
	}

	// Reached final waypoint — drop the player
	self boltDrop();
}

// Releases the link, applies saved exit velocity, deletes the model.
// Called by either the path completion or the early-drop watcher.
boltDrop()
{
	if (!isDefined(self.boltPathRunning) || !self.boltPathRunning)
		return;

	self notify("boltDetach");
	self.boltPathRunning = false;

	if (isAlive(self))
	{
		self unlink();
		wait 0.05; // waitframe equivalent — let unlink settle

		if (isAlive(self))
		{
			if (isDefined(self.bolt["exitVel"]))
				self setVelocity(self.bolt["exitVel"]);
			else
				self setVelocity((0, 0, 0));
		}
	}

	if (isDefined(self.boltModel))
	{
		self.boltModel delete();
		self.boltModel = undefined;
	}
}

// Watch for jump button press during a path → trigger early drop.
// Self-terminates as soon as it triggers a drop (one-shot).
boltWatchJump()
{
	self endon("disconnect");
	self endon("boltDetach");

	self notifyOnPlayerCommand("boltJumpDetach", "+gostand");
	self waittill("boltJumpDetach");

	self boltDrop();
}

// Cycle Slow → Normal → Fast → Very Fast → Slow
BoltSpeedToggle()
{
	current = "normal";
	if (isDefined(self.boltSpeed))
		current = self.boltSpeed;

	if      (current == "slow")      self.boltSpeed = "normal";
	else if (current == "normal")    self.boltSpeed = "fast";
	else if (current == "fast")      self.boltSpeed = "very fast";
	else if (current == "very fast") self.boltSpeed = "natural";
	else if (current == "natural")   self.boltSpeed = "slow";
	else                              self.boltSpeed = "slow";

	self.pers["boltSpeed"] = self.boltSpeed;
	self iPrintln("Bolt speed: ^3" + self.boltSpeed);
}

// Cycle Off → Up → Down → Left → Right → Off
BoltBindToggle()
{
	current = "off";
	if (isDefined(self.boltBind))
		current = self.boltBind;

	if (current == "off")        self.boltBind = "up";
	else if (current == "up")    self.boltBind = "down";
	else if (current == "down")  self.boltBind = "left";
	else if (current == "left")  self.boltBind = "right";
	else                          self.boltBind = "off";

	self.pers["boltBind"] = self.boltBind;

	self notify("boltbindend");
	wait 0.05;
	if (self.boltBind != "off")
		self thread boltBindMonitor();

	if (self.boltBind == "off")
		self iPrintln("Bolt bind: ^1OFF");
	else
		self iPrintln("Bolt bind: ^3DPad " + self.boltBind);
}

// Listens for the chosen D-pad press; fires RunBoltPath on press.
boltBindMonitor()
{
	self endon("disconnect");
	self endon("boltbindend");

	notifyName = _dpadDirectionNotify(self.boltBind);

	for (;;)
	{
		self waittill(notifyName);

		// Crouch + dpad is reserved for load-position bind (dpad-down
		// specifically, but we apply the rule uniformly so behavior is
		// predictable across all four bound directions).
		if (isAlive(self) && self getStance() == "crouch")
			continue;

		if (!isDefined(self.boltPathRunning) || !self.boltPathRunning)
			self thread RunBoltPath();
	}
}


// =====================================================================
// CROUCH + DPAD DOWN — LOAD SAVED POSITION
// =====================================================================
// Permanent bind. Crouch and tap dpad down → instant load of your
// saved position (the one set via Save Position in the Quick Menu).
// If you also have a bolt bind active, this takes priority — bolt
// won't fire while you're crouched.

loadPosBind()
{
	self endon("disconnect");

	for (;;)
	{
		self waittill("yerr_dpad_down");

		if (!isAlive(self))
			continue;
		if (self getStance() != "crouch")
			continue;

		self loadPositionSilent();
	}
}

// Same as LoadPosition but without the iPrintln. Used by the crouch+dpad
// bind so the bottom-left text doesn't fire on every quick-load (would
// look noisy during recording).
loadPositionSilent()
{
	ensureLevelStorage();

	if (!playerHasSavedPosition(self))
		return;

	self setOrigin(playerSavedPosition(self));
	self setPlayerAngles(playerSavedAngles(self));
}


// =====================================================================
// SUBMENU 4 — KILLSTREAKS
// =====================================================================
// Direct-give for every standard MW2 killstreak. Calls the stock
// _killstreaks::giveKillstreak entry point with isEarned=false so it
// doesn't trigger the "killstreak earned" announcement, just hands
// the streak weapon over silently. Use the streak normally afterward
// (predator menu pops up, harrier marker appears, etc).

GiveUAV()                { self _yerrGiveStreak("uav",                       "UAV"); }
GiveCounterUAV()         { self _yerrGiveStreak("counter_uav",               "Counter UAV"); }
GiveCarePackage()        { self _yerrGiveStreak("airdrop",                   "Care Package"); }
GiveSentryGun()          { self _yerrGiveStreak("sentry",                    "Sentry Gun"); }
GivePredator()           { self _yerrGiveStreak("predator_missile",          "Predator Missile"); }
GivePrecisionAirstrike() { self _yerrGiveStreak("precision_airstrike",       "Precision Airstrike"); }
GiveHarrier()            { self _yerrGiveStreak("harrier_airstrike",         "Harrier Strike"); }
GiveAttackHelicopter()   { self _yerrGiveStreak("helicopter",                "Attack Helicopter"); }
GiveEmergencyAirdrop()   { self _yerrGiveStreak("airdrop_mega",              "Emergency Airdrop"); }
GiveStealthBomber()      { self _yerrGiveStreak("stealth_airstrike",         "Stealth Bomber"); }
GivePaveLow()            { self _yerrGiveStreak("helicopter_minigun",        "Pave Low"); }
GiveChopperGunner()      { self _yerrGiveStreak("helicopter_player_gunner",  "Chopper Gunner"); }
GiveAC130()              { self _yerrGiveStreak("ac130",                     "AC-130"); }
GiveEMP()                { self _yerrGiveStreak("emp",                       "EMP"); }
GiveNuke()               { self _yerrGiveStreak("nuke",                      "Tactical Nuke"); }

// Common helper. Routes to the stock killstreak entry point, which
// hands you the streak weapon and registers it in your pers list.
_yerrGiveStreak(streakRef, label)
{
	self maps\mp\killstreaks\_killstreaks::giveKillstreak(streakRef, false, false, undefined);
	self iPrintln("^2Killstreak: ^7" + label);
}


// =====================================================================
// SUBMENU 3 — BINDS
// =====================================================================
// All binds use the same dpad-cycle pattern: each tap of the menu
// option advances Off → Up → Down → Left → Right → Off.
//
// ARCHITECTURE: dpadDispatcher() registers stable notifies for all 4
// dpad directions ONCE per connection (in spawnfuncs). Each bind
// monitor waits on the notify for its currently-assigned direction.
// When you cycle a bind's direction, the monitor restarts and waits
// on the new notify. Because notifyOnPlayerCommand is only ever
// called once (per direction), pressing a dpad button fires exactly
// one notify, no matter how many times you've cycled binds.

// Cycle helper. Returns the next direction in the cycle.
_cycleDpad(current)
{
	if (!isDefined(current) || current == "off")  return "up";
	if (current == "up")                          return "down";
	if (current == "down")                        return "left";
	if (current == "left")                        return "right";
	return "off";
}

// Direction → stable notify name (consumed by bind monitors).
_dpadDirectionNotify(dir)
{
	if (dir == "up")    return "yerr_dpad_up";
	if (dir == "down")  return "yerr_dpad_down";
	if (dir == "left")  return "yerr_dpad_left";
	if (dir == "right") return "yerr_dpad_right";
	return "yerr_dpad_nothing"; // never fired
}

// Register the 4 dpad notifies once per connection. After this, every
// dpad press fires its corresponding notify, and any number of bind
// monitors can listen on the same notify without interfering.
dpadDispatcher()
{
	self endon("disconnect");
	self notifyOnPlayerCommand("yerr_dpad_up",    "+actionslot 1");
	self notifyOnPlayerCommand("yerr_dpad_down",  "+actionslot 2");
	self notifyOnPlayerCommand("yerr_dpad_left",  "+actionslot 3");
	self notifyOnPlayerCommand("yerr_dpad_right", "+actionslot 4");
}


// --- Class change bind (cycle classes 1-10) ---

ClassChangeBindToggle()
{
	current = "off";
	if (isDefined(self.classChangeBind))
		current = self.classChangeBind;

	self.classChangeBind         = _cycleDpad(current);
	self.pers["classChangeBind"] = self.classChangeBind;

	self notify("classChangeBindEnd");
	wait 0.05;

	if (self.classChangeBind == "off")
		self iPrintln("Class Change Bind: ^1OFF");
	else
	{
		self thread classChangeBindMonitor();
		self iPrintln("Class Change Bind: ^3DPad " + self.classChangeBind);
	}
}

classChangeBindMonitor()
{
	self endon("disconnect");
	self endon("classChangeBindEnd");

	notifyName = _dpadDirectionNotify(self.classChangeBind);

	for (;;)
	{
		self waittill(notifyName);
		if (isAlive(self))
			self changeClassNext();
	}
}

// Cycle through custom1 → custom2 → ... → custom10 → custom1 every
// press. Loadout is re-applied immediately so the new class kicks in
// without needing to die and respawn.
changeClassNext()
{
	// Mark that a class change is in progress so doCanswap waits for
	// the loadout to actually commit before doing its take/give.
	self.classChangePending = true;

	currentClass = "custom1";
	if (isDefined(self.pers["class"]))
		currentClass = self.pers["class"];
	else if (isDefined(self.pers["Class"]))
		currentClass = self.pers["Class"];

	// Parse the trailing number, increment, wrap 1..10
	num = 1;
	if (isSubStr(currentClass, "custom"))
	{
		// crude trailing-number parser — works for "custom1".."custom10"
		tail = getSubStr(currentClass, 6, currentClass.size);
		num  = int(tail);
		if (!isDefined(num) || num < 1) num = 1;
	}

	num = num + 1;
	if (num > 10) num = 1;
	nextClass = "custom" + num;

	self maps\mp\gametypes\_class::setClass(nextClass);
	self.pers["class"] = nextClass;
	self.pers["Class"] = nextClass;
	self.tag_stowed_back = undefined;
	self.tag_stowed_hip  = undefined;

	team = "allies";
	if (isDefined(self.pers["team"]))
		team = self.pers["team"];

	self maps\mp\gametypes\_class::giveLoadout(team, nextClass);

	// Ammo commit trick — matches Serpentine's classswapstart pattern
	// exactly. Synchronous, no waits, no pending flag. The clip - 1 write
	// forces the loadout state to fully commit before returning.
	newWeapon = self getCurrentWeapon();
	if (isDefined(newWeapon) && newWeapon != "none")
	{
		ammoStock = self getWeaponAmmoStock(newWeapon);
		ammoClip  = self getWeaponAmmoClip(newWeapon);
		self setWeaponAmmoStock(newWeapon, ammoStock);
		self setWeaponAmmoClip(newWeapon, ammoClip - 1);
	}
}

changeClass_timeoutHelper()
{
	self endon("disconnect");
	self endon("death");
	self endon("weapon_change");
	wait 0.3;
	self notify("changeClass_timeout");
}

// Safety timeout — if the class change never completes, don't hang doCanswap forever
doCanswap_pendingTimeout()
{
	self endon("disconnect");
	self endon("death");
	self endon("classChangeComplete");
	wait 0.3;
	self notify("doCanswap_pendingTimeout");
}


// --- Canswap bind (first-draw fire glitch) ---
// Take + give the current weapon, which re-triggers the first-raise
// animation. Lets you fire during the draw — useful for trickshots
// where you want the weapon raised at the exact frame of the shot.

CanswapBindToggle()
{
	current = "off";
	if (isDefined(self.canswapBind))
		current = self.canswapBind;

	self.canswapBind         = _cycleDpad(current);
	self.pers["canswapBind"] = self.canswapBind;

	self notify("canswapBindEnd");
	wait 0.05;

	if (self.canswapBind == "off")
		self iPrintln("Canswap Bind: ^1OFF");
	else
	{
		self thread canswapBindMonitor();
		self iPrintln("Canswap Bind: ^3DPad " + self.canswapBind);
	}
}

canswapBindMonitor()
{
	self endon("disconnect");
	self endon("canswapBindEnd");

	notifyName = _dpadDirectionNotify(self.canswapBind);

	for (;;)
	{
		self waittill(notifyName);
		if (isAlive(self))
			self doCanswap();
	}
}

doCanswap()
{
	akimbo = false;
	weap = self getCurrentWeapon();
	if (!isDefined(weap) || weap == "none")
		return;

	// Preserve ammo state BEFORE removing the weapon
	myclip       = self getWeaponAmmoClip(weap);
	mystock      = self getWeaponAmmoStock(weap);
	ammoCW_right = self getWeaponAmmoClip(weap, "right");
	ammoCW_left  = self getWeaponAmmoClip(weap, "left");

	self takeWeapon(weap);

	if (isSubStr(weap, "akimbo"))
		akimbo = true;

	// Re-give with camo + akimbo preservation. Read from self.pers so
	// the camo choice survives class changes and round transitions.
	camo = 0;
	if (isDefined(self.pers["camo1"]))
		camo = self.pers["camo1"];

	self giveWeapon(weap, camo, akimbo);

	// Restore ammo (separate left/right clips for akimbo)
	if (isSubStr(weap, "akimbo"))
	{
		self setWeaponAmmoClip(weap, ammoCW_left,  "left");
		self setWeaponAmmoClip(weap, ammoCW_right, "right");
	}
	else
	{
		self setWeaponAmmoClip(weap, myclip);
	}
	self setWeaponAmmoStock(weap, mystock);
}


// --- Instaswap bind (instant primary↔secondary, no draw animation) ---
// Uses setSpawnWeapon which swaps the active weapon without playing
// any raise animation. Depends on self.PrimaryWeapon/SecondaryWeapon
// being captured per-spawn — see weaponTracker below.

InstaswapBindToggle()
{
	current = "off";
	if (isDefined(self.instaswapBind))
		current = self.instaswapBind;

	self.instaswapBind         = _cycleDpad(current);
	self.pers["instaswapBind"] = self.instaswapBind;

	self notify("instaswapBindEnd");
	wait 0.05;

	if (self.instaswapBind == "off")
		self iPrintln("Instaswap Bind: ^1OFF");
	else
	{
		self thread instaswapBindMonitor();
		self iPrintln("Instaswap Bind: ^3DPad " + self.instaswapBind);
	}
}

instaswapBindMonitor()
{
	self endon("disconnect");
	self endon("instaswapBindEnd");

	notifyName = _dpadDirectionNotify(self.instaswapBind);

	for (;;)
	{
		self waittill(notifyName);
		if (isAlive(self))
			self doInstaswap();
	}
}

doInstaswap()
{
	if (!isDefined(self.PrimaryWeapon) || !isDefined(self.SecondaryWeapon))
		return;

	current = self getCurrentWeapon();

	if (current == self.PrimaryWeapon)
	{
		wait 0.05;
		self setSpawnWeapon(self.SecondaryWeapon);
	}
	else if (current == self.SecondaryWeapon)
	{
		wait 0.05;
		self setSpawnWeapon(self.PrimaryWeapon);
	}
}

// Captures the player's primary and secondary weapon references on
// every spawn so instaswap (and any future weapon-aware binds) have
// stable refs to swap between. Started once per connection.
weaponTracker()
{
	self endon("disconnect");

	for (;;)
	{
		self waittill("spawned_player");

		// Wait briefly for the loadout to fully equip
		wait 0.5;

		if (!isAlive(self))
			continue;

		weapons = self getWeaponsList();
		if (!isDefined(weapons) || weapons.size == 0)
			continue;

		// MW2 loadouts: weapons[0] = primary, weapons[1] = secondary
		// (sidearm). Subsequent entries are equipment/grenades.
		self.PrimaryWeapon = weapons[0];
		if (weapons.size > 1)
			self.SecondaryWeapon = weapons[1];
		else
			self.SecondaryWeapon = weapons[0]; // fallback to same so swap is a no-op rather than breaking
	}
}


// --- Semtex Stuck splash + sound (HUD only — no actual semtex) ---

SemtexStuckBindToggle()
{
	current = "off";
	if (isDefined(self.semtexStuckBind))
		current = self.semtexStuckBind;

	self.semtexStuckBind         = _cycleDpad(current);
	self.pers["semtexStuckBind"] = self.semtexStuckBind;

	self notify("semtexStuckBindEnd");
	wait 0.05;

	if (self.semtexStuckBind == "off")
		self iPrintln("Semtex Stuck Bind: ^1OFF");
	else
	{
		self thread semtexStuckBindMonitor();
		self iPrintln("Semtex Stuck Bind: ^3DPad " + self.semtexStuckBind);
	}
}

semtexStuckBindMonitor()
{
	self endon("disconnect");
	self endon("semtexStuckBindEnd");

	notifyName = _dpadDirectionNotify(self.semtexStuckBind);

	for (;;)
	{
		self waittill(notifyName);
		if (isAlive(self))
			self doSemtexStuckHud();
	}
}

doSemtexStuckHud()
{
	// Find a bot to use as the "attacker" on the splash card. Prefer
	// enemy-team bots so the card colors match a real enemy stick.
	attacker = undefined;
	foreach (player in level.players)
	{
		if (!isDefined(player.pers["isBot"]) || !player.pers["isBot"])
			continue;
		if (!isAlive(player))
			continue;

		// Prefer an enemy bot if we have one; otherwise any bot will do
		if (isDefined(player.team) && isDefined(self.team) && player.team != self.team)
		{
			attacker = player;
			break;
		}
		if (!isDefined(attacker))
			attacker = player;
	}

	if (!isDefined(attacker))
		return;

	// playerCardSplashNotify(splashName, attackerPlayer) — passing the
	// bot as the second arg means the splash card shows the bot's name
	// and emblem, as if they just stuck the host.
	self thread maps\mp\gametypes\_hud_message::playerCardSplashNotify("semtex_stuck", attacker);
	self thread maps\mp\gametypes\_hud_message::SplashNotify("stuck_semtex", 100);
	self playLocalSound("MP_hit_alert");
	self thread maps\mp\gametypes\_damagefeedback::updateDamageFeedback();

	// Apply real semtex contact damage so the host's health drops as
	// if hit. 5 matches the actual stick contact damage (the 200+
	// explosion damage is what happens 2 seconds later in a real
	// stick — we're only simulating the moment of contact).
	self thread [[level.callbackPlayerDamage]](
		attacker,            // eInflictor
		attacker,            // eAttacker
		5,                   // iDamage
		0,                   // iDFlags
		"MOD_GRENADE_SPLASH", // sMeansOfDeath
		"semtex_mp",         // sWeapon
		(0, 0, 0),           // vPoint
		(0, 0, 0),           // vDir
		"none",              // sHitLoc
		0                    // psOffsetTime
	);
}


// --- Scavenger pickup (HUD + sound + actual ammo refill) ---

ScavengerBindToggle()
{
	current = "off";
	if (isDefined(self.scavengerBind))
		current = self.scavengerBind;

	self.scavengerBind         = _cycleDpad(current);
	self.pers["scavengerBind"] = self.scavengerBind;

	self notify("scavengerBindEnd");
	wait 0.05;

	if (self.scavengerBind == "off")
		self iPrintln("Scavenger Bind: ^1OFF");
	else
	{
		self thread scavengerBindMonitor();
		self iPrintln("Scavenger Bind: ^3DPad " + self.scavengerBind);
	}
}

scavengerBindMonitor()
{
	self endon("disconnect");
	self endon("scavengerBindEnd");

	notifyName = _dpadDirectionNotify(self.scavengerBind);

	for (;;)
	{
		self waittill(notifyName);
		if (isAlive(self))
			self doScavengerPickup();
	}
}

doScavengerPickup()
{
	// Call the stock scavenger pickup directly — it handles the splash,
	// sound, and proper ammo refill (clip+1 for offhands, +1 clip-size
	// of stock for primaries, alt-weapons too). This was preferred over
	// our custom replica because the stock splash also wires into the
	// normal HUD message pipeline.
	self thread maps\mp\gametypes\_weapons::handleScavengerBagPickup(self);
}


// --- Bot EMPs Player ---
// Press the bound dpad → every bot triggers the stock EMP killstreak,
// which jams the host's HUD/electronics. Useful for trickshot effect
// shots where you want the screen-static EMP visual without earning
// a streak.

BotEmpBindToggle()
{
	current = "off";
	if (isDefined(self.botEmpBind))
		current = self.botEmpBind;

	self.botEmpBind         = _cycleDpad(current);
	self.pers["botEmpBind"] = self.botEmpBind;

	self notify("botEmpBindEnd");
	wait 0.05;

	if (self.botEmpBind == "off")
		self iPrintln("Bot EMP Bind: ^1OFF");
	else
	{
		self thread botEmpBindMonitor();
		self iPrintln("Bot EMP Bind: ^3DPad " + self.botEmpBind);
	}
}

botEmpBindMonitor()
{
	self endon("disconnect");
	self endon("botEmpBindEnd");

	notifyName = _dpadDirectionNotify(self.botEmpBind);

	for (;;)
	{
		self waittill(notifyName);
		if (isAlive(self))
			self doBotEmp();
	}
}

doBotEmp()
{
	foreach (player in level.players)
	{
		if (!isDefined(player.pers["isBot"]) || !player.pers["isBot"])
			continue;

		player thread maps\mp\killstreaks\_emp::EMP_JamTeam();
		player thread maps\mp\killstreaks\_emp::EMP_JamPlayers();
		player thread maps\mp\killstreaks\_emp::EMP_TeamTracker();
		player thread maps\mp\killstreaks\_emp::EMP_Use();
	}
}


// --- OMA Canzoom (OMA bar bind) ---
// Direct port of barstoggle / shaxbar / barnigga from the reference.
// Level-scope on/off toggle (no dpad cycle), hardcoded to +actionslot 1.
//
// Two-press pattern matching the reference:
//   Press 1: empty current weapon's clip and remember it
//   Press 2: take weapon, play 3.1s "Changing Kit..." progress bar,
//            give weapon back

OMABarBindToggle()
{
	if (!isDefined(level.barss))
		level.barss = false;

	if (level.barss == false)
	{
		level.barss = true;
		self thread shaxbar();
		self iPrintln("OMA Canzoom: ^2On");
	}
	else
	{
		level.barss = false;
		self notify("endbars");
		self iPrintln("OMA Canzoom: ^1Off");
	}
}

shaxbar()
{
	self endon("endbars");
	self endon("disconnect");

	if (!isDefined(self.shax2))
		self.shax2 = false;

	for (;;)
	{
		self notifyOnPlayerCommand("shaxbar", "+actionslot 1");
		self waittill("shaxbar");

		if (self.shax2 == false)
		{
			self.shax2     = true;
			self.shaxgun   = self getCurrentWeapon();
			self setWeaponAmmoClip(self.shaxgun, 0);
		}
		else
		{
			self.shax2 = false;
			self takeWeapon(self.shaxgun);
			wait 0.001;
			self thread barnigga();
			wait 3.1;
			self giveWeapon(self.shaxgun);
			self setSpawnWeapon(self.shaxgun);
		}
	}
}

barnigga()
{
	self endon("disconnect");
	self endon("death");

	wduration = 3.1;
	NSB     = self createPrimaryProgressBar(-50);
	NSBText = self createPrimaryProgressBarText(-50);
	NSBText setText("Changing Kit...");
	NSB updateBar(0, 1 / wduration);

	for (waitedTime = 0; waitedTime < wduration && isAlive(self) && !level.gameEnded; waitedTime += 0.05)
		wait 0.05;

	NSB destroyElem();
	NSBText destroyElem();
}


// --- Standalone OMA Bar bind (visual only — no weapon swap) ---
// Pure HUD bar for trickshot setups where you want the OMA visual
// without actually doing a weapon swap. Single press of the bound
// dpad direction → 3.1s "Changing Kit..." progress bar at y=10.

OMABarSoloBindToggle()
{
	current = "off";
	if (isDefined(self.omaBarSoloBind))
		current = self.omaBarSoloBind;

	self.omaBarSoloBind         = _cycleDpad(current);
	self.pers["omaBarSoloBind"] = self.omaBarSoloBind;

	self notify("omaBarSoloBindEnd");
	wait 0.05;

	if (self.omaBarSoloBind == "off")
		self iPrintln("OMA Bar Bind: ^1OFF");
	else
	{
		self thread omaBarSoloBindMonitor();
		self iPrintln("OMA Bar Bind: ^3DPad " + self.omaBarSoloBind);
	}
}

omaBarSoloBindMonitor()
{
	self endon("disconnect");
	self endon("omaBarSoloBindEnd");

	notifyName = _dpadDirectionNotify(self.omaBarSoloBind);

	for (;;)
	{
		self waittill(notifyName);
		if (isAlive(self) && (!isDefined(self.omaBarSoloRunning) || !self.omaBarSoloRunning))
			self thread oma8651114nace();
	}
}

oma8651114nace()
{
	self endon("disconnect");
	self endon("death");

	self.omaBarSoloRunning = true;

	wduration = 3.1;
	NSB     = self createPrimaryProgressBar(10);
	NSBText = self createPrimaryProgressBarText(10);
	NSBText setText("Changing Kit...");
	NSB updateBar(0, 1 / wduration);

	for (waitedTime = 0; waitedTime < wduration && isAlive(self) && !level.gameEnded; waitedTime += 0.05)
		wait 0.05;

	NSB destroyElem();
	NSBText destroyElem();

	self.omaBarSoloRunning = false;
}


// --- Spawn Bot Harrier (defensive, 1-damage death, no attack) ---
// Each bot in the lobby spawns a defensive harrier above the host.
// The stock spawnDefensiveHarrier defaults to 3000 health, so we
// post-spawn override it to 1 via a watcher thread.

SpawnBotHarrier()
{
	count    = 0;
	skipped  = 0;

	foreach (player in level.players)
	{
		if (!isDefined(player.pers["isBot"]) || !player.pers["isBot"])
			continue;
		if (!isDefined(player.team) || player.team == "")
		{
			skipped++;
			continue;
		}

		self thread spawnSingleBotHarrier(player, count);
		count++;
	}

	if (count > 0)
		self iPrintln("^2Spawning " + count + " bot harrier(s)");
	else if (skipped > 0)
		self iPrintln("^1" + skipped + " bot(s) had no team yet");
	else
		self iPrintln("^1No bots in lobby");
}

// Bypass spawnDefensiveHarrier entirely so we control position,
// orientation, and health directly. The stock function inherits the
// bot's view angles (which point downward because the bot is frozen
// looking at the ground from its first spawn) and locks health to
// 3000 + setCanDamage(true) but with passive defensive behavior.
spawnSingleBotHarrier(botPlayer, index)
{
	self endon("disconnect");

	// Stagger so multiple harriers don't fight for the same spawn slot
	wait 0.1 * index;

	if (!isDefined(botPlayer))
		return;

	// Compute spawn geometry. spawnDefensiveHarrier does:
	//   forward = vectorToAngles(pathGoal - pathStart)
	//   harrier = spawnHelicopter(owner, pathStart, forward, ...)
	// So the harrier spawns AT pathStart, oriented along (goal - start).
	// To get horizontal orientation, pathStart and pathGoal must share
	// the same Z and only differ in X/Y. To get proper altitude, both
	// need to be high — 2200 matches the stock harrier flyover height.
	hostPos = self.origin;
	altitude = 1200;

	// pathGoal sits directly above the host at altitude
	pathGoal = (hostPos[0], hostPos[1], hostPos[2] + altitude);

	// pathStart sits at the same altitude but offset horizontally so
	// the forward angle works out level. 800u offset matches stock
	// harrier entry distance.
	pathStart = (hostPos[0] - 800, hostPos[1] - 800, hostPos[2] + altitude);

	// Spawn via the stock function — this gives us the proper
	// vehicle, damage callback, and team setup. We override health
	// after to get the 1-shot kill behavior.
	harrier = botPlayer maps\mp\killstreaks\_harrier::spawnDefensiveHarrier(0, botPlayer, pathStart, pathGoal);

	if (!isDefined(harrier))
		return;

	// Override health to 1 so any damage kills it. setCanDamage was
	// already called inside spawnDefensiveHarrier, so we just need
	// to lower the HP value.
	harrier.health    = 1;
	harrier.maxhealth = 1;

	// Hover at the goal position above the host. Without this it would
	// just sit at pathStart far away. setVehGoalPos with a short approach
	// time makes it cruise into position then idle there.
	harrier setVehGoalPos(pathGoal, 1);
}


// --- No Ammo bind (empty current weapon: clip + reserve to 0) ---

NoAmmoBindToggle()
{
	current = "off";
	if (isDefined(self.noAmmoBind))
		current = self.noAmmoBind;

	self.noAmmoBind         = _cycleDpad(current);
	self.pers["noAmmoBind"] = self.noAmmoBind;

	self notify("noAmmoBindEnd");
	wait 0.05;

	if (self.noAmmoBind == "off")
		self iPrintln("No Ammo Bind: ^1OFF");
	else
	{
		self thread noAmmoBindMonitor();
		self iPrintln("No Ammo Bind: ^3DPad " + self.noAmmoBind);
	}
}

noAmmoBindMonitor()
{
	self endon("disconnect");
	self endon("noAmmoBindEnd");

	notifyName = _dpadDirectionNotify(self.noAmmoBind);

	for (;;)
	{
		self waittill(notifyName);
		if (isAlive(self))
			self doNoAmmo();
	}
}

doNoAmmo()
{
	gun = self getCurrentWeapon();
	if (!isDefined(gun) || gun == "none")
		return;

	self setWeaponAmmoClip(gun, 0);
	self setWeaponAmmoStock(gun, 0);
}


// --- One Bullet bind (current weapon clip = 1, reserve = 0) ---

OneBulletBindToggle()
{
	current = "off";
	if (isDefined(self.oneBulletBind))
		current = self.oneBulletBind;

	self.oneBulletBind         = _cycleDpad(current);
	self.pers["oneBulletBind"] = self.oneBulletBind;

	self notify("oneBulletBindEnd");
	wait 0.05;

	if (self.oneBulletBind == "off")
		self iPrintln("One Bullet Bind: ^1OFF");
	else
	{
		self thread oneBulletBindMonitor();
		self iPrintln("One Bullet Bind: ^3DPad " + self.oneBulletBind);
	}
}

oneBulletBindMonitor()
{
	self endon("disconnect");
	self endon("oneBulletBindEnd");

	notifyName = _dpadDirectionNotify(self.oneBulletBind);

	for (;;)
	{
		self waittill(notifyName);
		if (isAlive(self))
			self doOneBullet();
	}
}

doOneBullet()
{
	gun = self getCurrentWeapon();
	if (!isDefined(gun) || gun == "none")
		return;

	// Only modify the clip — leave stock ammo untouched
	self setWeaponAmmoClip(gun, 1);
}


// --- Repeater bind ---
// Re-equip current weapon while preserving ammo. Detects akimbo so
// dual-wield setups stay dual-wielded after the re-give. Useful for
// trickshots that need to reset weapon state mid-life.

RepeaterBindToggle()
{
	current = "off";
	if (isDefined(self.repeaterBind))
		current = self.repeaterBind;

	self.repeaterBind         = _cycleDpad(current);
	self.pers["repeaterBind"] = self.repeaterBind;

	self notify("repeaterBindEnd");
	wait 0.05;

	if (self.repeaterBind == "off")
		self iPrintln("Repeater Bind: ^1OFF");
	else
	{
		self thread repeaterBindMonitor();
		self iPrintln("Repeater Bind: ^3DPad " + self.repeaterBind);
	}
}

repeaterBindMonitor()
{
	self endon("disconnect");
	self endon("repeaterBindEnd");

	notifyName = _dpadDirectionNotify(self.repeaterBind);

	for (;;)
	{
		self waittill(notifyName);
		if (isAlive(self))
			self doRepeater();
	}
}

doRepeater()
{
	akimbo  = false;
	weap    = self getCurrentWeapon();
	if (!isDefined(weap) || weap == "none")
		return;

	myclip  = self getWeaponAmmoClip(weap);
	mystock = self getWeaponAmmoStock(weap);
	numEro  = randomIntRange(0, 1);

	if (isSubStr(weap, "akimbo"))
		akimbo = true;

	self takeWeapon(weap);
	self giveWeapon(weap, numEro, akimbo);
	self switchToWeapon(weap);
	self setSpawnWeapon(weap);
	self setWeaponAmmoClip(weap, myclip);
	self setWeaponAmmoStock(weap, mystock);
}


// --- Softland (fake softspots) ---
// Direct port of SoftspotsKC + SoftSpawn from the reference. Toggles
// fall-damage dvars to "1" at the next round_end_finished. Once the
// dvars are set, they persist for the rest of the match, so the
// player effectively walks off any height without dying.

SoftlandToggle()
{
	if (!isDefined(self.kcspots))
		self.kcspots = false;

	if (!self.kcspots)
	{
		self.kcspots         = true;
		self.pers["softland"] = true;
		self thread SoftSpawn();
		self iPrintln("Softland: ^2ON ^7(applies at next round end)");
	}
	else
	{
		self.kcspots         = false;
		self.pers["softland"] = false;
		self notify("StopSoftSpots");
		self iPrintln("Softland: ^1OFF");
	}
}

SoftSpawn()
{
	self endon("StopSoftSpots");
	self endon("disconnect");

	level waittill("round_end_finished");
	setDvar("bg_fallDamageMaxHeight", "1"); // Fake Softspots
	setDvar("bg_fallDamageMinHeight", "1"); // Fake Softspots
}


// --- Pickup Radius bind (toggle player_useRadius between 200 / 10000) ---
// Direct port of pickupradiusbind. Press the bound dpad → flips
// player_useRadius. Big radius lets you grab care packages, ammo,
// objectives etc. from across the map.

PickupRadiusBindToggle()
{
	current = "off";
	if (isDefined(self.pickupRadiusBind))
		current = self.pickupRadiusBind;

	self.pickupRadiusBind         = _cycleDpad(current);
	self.pers["pickupRadiusBind"] = self.pickupRadiusBind;

	self notify("pickupRadiusBindEnd");
	wait 0.05;

	if (self.pickupRadiusBind == "off")
		self iPrintln("Pickup Radius Bind: ^1OFF");
	else
	{
		self thread pickupRadiusBindMonitor();
		self iPrintln("Pickup Radius Bind: ^3DPad " + self.pickupRadiusBind);
	}
}

pickupRadiusBindMonitor()
{
	self endon("disconnect");
	self endon("pickupRadiusBindEnd");

	if (!isDefined(self.pr))
		self.pr = 0;

	notifyName = _dpadDirectionNotify(self.pickupRadiusBind);

	for (;;)
	{
		self waittill(notifyName);
		if (self.pr == 0)
		{
			self.pr             = 1;
			self.pers["pr"]     = 1;
			setDvar("player_useRadius", 10000);
		}
		else
		{
			self.pr             = 0;
			self.pers["pr"]     = 0;
			setDvar("player_useRadius", 200);
		}
	}
}


// --- Always Knife Lunge ---
// Direct port of knifeLunge from the reference. Toggle on → every
// melee press performs a 255-unit forward lunge (matches stock
// Commando perk lunge distance). Toggle off → returns to normal melee.
//
// Sub-flags (set manually, not exposed in menu):
//   self.midairlunge — if false (default), only lunges while on ground
//   self.clip        — if true, lunge passes through walls; if false
//                      (default), collision blocks the lunge

KnifeLungeToggle()
{
	if (!isDefined(self.knifelunge))
		self.knifelunge = false;

	if (!self.knifelunge)
	{
		self.knifelunge          = true;
		self.pers["knifeLunge"]  = true;
		self thread knifeLunge();
		self iPrintln("Always Knife Lunge: ^2ON");
	}
	else
	{
		self.knifelunge          = false;
		self.pers["knifeLunge"]  = false;
		self notify("lungeend");
		self iPrintln("Always Knife Lunge: ^1OFF");
	}
}

knifeLunge()
{
	self endon("disconnect");
	self endon("lungeend");

	for (;;)
	{
		self waittill("yerr_melee");

		// Skip if currently in noclip — the lunge would break the link
		if (isDefined(self.noclipActive) && self.noclipActive)
			continue;

		// Default: ground-only. self.midairlunge=true allows airborne lunges.
		if ((!isDefined(self.midairlunge) || !self.midairlunge) && !(self isOnGround()))
			continue;

		// (Reference calls self thread lookAtBot() here for auto-aim;
		// we use aimbotLoop instead — skipping this call.)

		if (isDefined(self.lunge))
			self.lunge delete();

		self.lunge = spawn("script_origin", self.origin);
		self.lunge setModel("tag_origin");
		self.lunge.origin = self.origin;

		// Collision: clip undefined/false → collision ON
		//            clip true             → collision OFF (lunge through walls)
		if (!isDefined(self.clip) || !self.clip)
			self playerLinkTo(self.lunge, "tag_origin", 0, 180, 180, 180, 180, true);
		else
			self playerLinkTo(self.lunge, "tag_origin", 0, 180, 180, 180, 180, false);

		vec   = anglesToForward(self getPlayerAngles());
		lunge = (vec[0] * 255, vec[1] * 255, 0);
		self.lunge.origin = self.lunge.origin + lunge;

		wait 0.1803;
		self unlink();
	}
}


// --- Passive Semtex Stick Watcher ---
// Always-on background thread. Watches every semtex thrown; when its
// origin stops changing (i.e. it stuck to a surface or player), fires
// the splash + hit-alert + damage feedback. Direct port of the
// reference's semtexStick() pattern. Started once per connection.

semtexStickWatcher()
{
	self endon("disconnect");

	for (;;)
	{
		self waittill("grenade_fire", equipment, weaponName);

		if (!isDefined(weaponName) || weaponName != "semtex_mp")
			continue;
		if (!isDefined(equipment))
			continue;

		self thread semtexStickWatchOne(equipment);
	}
}

semtexStickWatchOne(equipment)
{
	self endon("disconnect");

	// Give it a brief moment to leave the hand before polling, so the
	// initial frame's origin doesn't compare against a still-airborne
	// semtex that hasn't moved between the throw and our first read.
	wait 0.1;

	for (;;)
	{
		if (!isDefined(equipment))
			return;

		checkOrigin = equipment.origin;
		waitframe();

		if (!isDefined(equipment))
			return;

		if (equipment.origin == checkOrigin)
		{
			self thread maps\mp\gametypes\_hud_message::SplashNotify("stuck_semtex", 100);
			self playLocalSound("MP_hit_alert");
			self thread maps\mp\gametypes\_damagefeedback::updateDamageFeedback();
			return;
		}
	}
}


// --- Maj Mantle bind ---
// Fake mantle illusion. Press the bound dpad → player gets linked to
// an anchor that moves up + slightly forward (climbing motion), then
// the link breaks and gravity drops them back down. Weapons are
// lowered during the climb to mimic the hands-on-ledge animation.

MajMantleBindToggle()
{
	current = "off";
	if (isDefined(self.majMantleBind))
		current = self.majMantleBind;

	self.majMantleBind         = _cycleDpad(current);
	self.pers["majMantleBind"] = self.majMantleBind;

	self notify("majMantleBindEnd");
	wait 0.05;

	if (self.majMantleBind == "off")
		self iPrintln("Maj Mantle Bind: ^1OFF");
	else
	{
		self thread majMantleBindMonitor();
		self iPrintln("Maj Mantle Bind: ^3DPad " + self.majMantleBind);
	}
}

majMantleBindMonitor()
{
	self endon("disconnect");
	self endon("majMantleBindEnd");

	notifyName = _dpadDirectionNotify(self.majMantleBind);

	for (;;)
	{
		self waittill(notifyName);

		if (!isAlive(self))
			continue;
		if (isDefined(self.majMantleRunning) && self.majMantleRunning)
			continue;

		// Two-press primed pattern. First press primes + shows the
		// in-game-style contextual prompt with arrow. Second press
		// fires the illusion.
		if (!isDefined(self.majMantlePrimed) || !self.majMantlePrimed)
		{
			self.majMantlePrimed = true;
			self thread mantlePromptHud();
		}
		else
		{
			self.majMantlePrimed = false;
			self notify("mantlePromptEnd");
			self thread doMajMantle();
		}
	}
}

// In-game-style contextual prompt: arrow icon above a "Press [{+gostand}]"
// text line, both centered at the height the engine uses for mantle/climb
// prompts. Cleared when the player either fires the mantle, dies, or
// disconnects.
// Real in-game mantle prompt is the "mantlehint" menu (ownerdraw 80
// — engine-drawn from C++). Opening this menu shows the authentic
// arrow + key prompt. If the engine gates the ownerdraw on internal
// mantle state, this won't render and we'll need to fall back to a
// GSC HUD imitation — but it's worth trying the native one first.
// Mantle prompt — uses the engine's native localized string
// PLATFORM_MANTLE ("Press &&1 to  ") which the engine substitutes:
//   &&1 → player's bound mantle key (e.g. "Space")
//   trailing space → curved arrow glyph from the prompt font
// So this draws EXACTLY the real in-game prompt without us having
// to fake the font or arrow icon.
mantlePromptHud()
{
	self endon("disconnect");
	self thread mantlePromptDeathWatcher();

	txt = newClientHudElem(self);
	txt.x         = 0;
	txt.y         = 60;
	txt.alignX    = "center";
	txt.alignY    = "middle";
	txt.horzAlign = "center";
	txt.vertAlign = "middle";
	txt.fontScale = 1.3;
	txt.color     = (1, 1, 1);
	txt.glowColor = (0, 0, 0);
	txt.glowAlpha = 1;
	txt.foreground = true;
	txt setText(&"PLATFORM_MANTLE");

	self waittill("mantlePromptEnd");

	if (isDefined(txt)) txt destroy();
}

mantlePromptDeathWatcher()
{
	self endon("disconnect");
	self endon("mantlePromptEnd");
	self waittill("death");
	self notify("mantlePromptEnd");
}


// --- Maj Mantle Auto (no prime — single press fires immediately) ---

MajMantleAutoBindToggle()
{
	current = "off";
	if (isDefined(self.majMantleAutoBind))
		current = self.majMantleAutoBind;

	self.majMantleAutoBind         = _cycleDpad(current);
	self.pers["majMantleAutoBind"] = self.majMantleAutoBind;

	self notify("majMantleAutoBindEnd");
	wait 0.05;

	if (self.majMantleAutoBind == "off")
		self iPrintln("Maj Mantle Auto Bind: ^1OFF");
	else
	{
		self thread majMantleAutoBindMonitor();
		self iPrintln("Maj Mantle Auto Bind: ^3DPad " + self.majMantleAutoBind);
	}
}

majMantleAutoBindMonitor()
{
	self endon("disconnect");
	self endon("majMantleAutoBindEnd");

	notifyName = _dpadDirectionNotify(self.majMantleAutoBind);

	for (;;)
	{
		self waittill(notifyName);

		if (!isAlive(self))
			continue;
		if (isDefined(self.majMantleRunning) && self.majMantleRunning)
			continue;

		self thread doMajMantle();
	}
}


// Maps a dpad direction to the literal command string used by the
// {+actionslot N} bind-resolver substitution in iPrintln. The game
// renders this as the user's actual key/button binding for that command.
_dpadActionslotCommand(dir)
{
	if (dir == "down")  return "+actionslot 2";
	if (dir == "left")  return "+actionslot 3";
	if (dir == "right") return "+actionslot 4";
	return "+actionslot 1"; // up (default)
}

doMajMantle()
{
	self endon("disconnect");
	self endon("death");

	self.majMantleRunning = true;

	startPos = self.origin;
	forward  = anglesToForward(self getPlayerAngles());

	// Mantle motion — 50u up + 40u forward over 0.7s. Mimics the
	// vertical rise + slight forward push of a real mantle.
	climbTarget = (
		startPos[0] + forward[0] * 40,
		startPos[1] + forward[1] * 40,
		startPos[2] + 50
	);

	// Anchor + link pattern (same as bolt/noclip). 360° freedom args
	// so the camera isn't yanked around — player keeps full aim during
	// the climb.
	if (isDefined(self.mantleAnchor))
		self.mantleAnchor delete();

	self.mantleAnchor = spawn("script_model", self.origin);
	self.mantleAnchor setModel("tag_origin");
	self.mantleAnchor enableLinkTo();
	self playerLinkTo(self.mantleAnchor, "tag_origin", 1, 360, 360, 360, 360, false);

	// Disable weapons during the climb to mimic the hands-on-ledge
	// look. disableWeapons hides the viewmodel and locks firing for
	// the duration.
	self disableWeapons();

	// Camera pitch tilt to sell the "climbing" feel — look up at the
	// ledge as you start, then settle back to level as you reach the
	// top. Without this, the motion looks like a quickdrop (same
	// vertical translation pattern as quickdrop but going up).
	startAngles = self getPlayerAngles();
	// Look up ~12° during the climb (negative pitch = up in GSC)
	climbAngles = (startAngles[0] - 12, startAngles[1], startAngles[2]);
	self setPlayerAngles(climbAngles);

	// Animate the climb over 0.7s
	self.mantleAnchor moveTo(climbTarget, 0.7);

	// At the climb apex (about halfway), start tilting back to level
	wait 0.35;
	if (isAlive(self))
	{
		levelAngles = self getPlayerAngles();
		// Bring pitch back to original over the second half of the climb
		settleAngles = (startAngles[0], levelAngles[1], levelAngles[2]);
		self setPlayerAngles(settleAngles);
	}

	wait 0.35;

	// Re-enable weapons
	self enableWeapons();

	// Unlink so gravity takes over — player drops back to ground
	if (isAlive(self))
		self unlink();

	wait 0.05;

	if (isDefined(self.mantleAnchor))
	{
		self.mantleAnchor delete();
		self.mantleAnchor = undefined;
	}

	self.majMantleRunning = false;
}


// =====================================================================
// LUNGE BOLT
// =====================================================================
// Single save point. When the lunge bind is active, every knife press
// (+melee) lunges you toward the saved point at standard Commando
// knife lunge speed (~255u over ~0.18s using playerLinkTo + anchor).
//
// The lunge is direction-only — it pushes you toward the saved point
// for the lunge duration, but won't overshoot if you're already close.
// Stops at the saved point if the lunge would carry you past it.

SaveLungeBoltPoint()
{
	ensureBoltStorage();
	key = playerKey(self);
	if (!isDefined(level.lungeBoltPos)) level.lungeBoltPos = [];

	level.lungeBoltPos[key]      = self.origin;
	self.lungeBoltPos            = self.origin;
	self.pers["lungeBoltPos"]    = self.origin;
	self.pers["lungeBoltSet"]    = true;

	self iPrintln("^3Lunge Bolt point saved");
}

ClearLungeBoltPoint()
{
	ensureBoltStorage();
	key = playerKey(self);
	if (isDefined(level.lungeBoltPos))
		level.lungeBoltPos[key] = undefined;

	self.lungeBoltPos            = undefined;
	self.pers["lungeBoltPos"]    = undefined;
	self.pers["lungeBoltSet"]    = false;

	self iPrintln("^3Lunge Bolt point cleared");
}

lungeBoltPointSaved()
{
	if (isDefined(self.lungeBoltPos))                                     return true;
	if (isDefined(self.pers["lungeBoltSet"]) && self.pers["lungeBoltSet"]) return true;

	ensureBoltStorage();
	key = playerKey(self);
	if (isDefined(level.lungeBoltPos) && isDefined(level.lungeBoltPos[key]))
		return true;

	return false;
}

lungeBoltTarget()
{
	if (isDefined(self.lungeBoltPos))
		return self.lungeBoltPos;
	if (isDefined(self.pers["lungeBoltPos"]))
		return self.pers["lungeBoltPos"];

	ensureBoltStorage();
	key = playerKey(self);
	if (isDefined(level.lungeBoltPos) && isDefined(level.lungeBoltPos[key]))
		return level.lungeBoltPos[key];

	return undefined;
}

// Toggle the lunge bind on/off. While on, every melee press triggers
// a lunge toward the saved point.
LungeBoltToggle()
{
	if (!isDefined(self.lungeBoltEnabled))
		self.lungeBoltEnabled = false;

	self.lungeBoltEnabled         = !self.lungeBoltEnabled;
	self.pers["lungeBoltEnabled"] = self.lungeBoltEnabled;

	if (self.lungeBoltEnabled)
	{
		if (!lungeBoltPointSaved(self))
		{
			self iPrintln("^1Save a Lunge Bolt point first");
			self.lungeBoltEnabled         = false;
			self.pers["lungeBoltEnabled"] = false;
			return;
		}
		self notify("lungeBoltEnd");
		wait 0.05;
		self thread lungeBoltMonitor();
		self iPrintln("Lunge Bolt: ^2ON");
	}
	else
	{
		self notify("lungeBoltEnd");
		self iPrintln("Lunge Bolt: ^1OFF");
	}
}

lungeBoltMonitor()
{
	self endon("disconnect");
	self endon("lungeBoltEnd");

	for (;;)
	{
		self waittill("yerr_melee");

		if (!isAlive(self))
			continue;
		if (isDefined(self.lungeBoltRunning) && self.lungeBoltRunning)
			continue;
		if (!lungeBoltPointSaved(self))
			continue;

		// Skip if in noclip — same defensive check as the regular knife lunge
		if (isDefined(self.noclipActive) && self.noclipActive)
			continue;

		self thread doLungeBolt();
	}
}

doLungeBolt()
{
	self endon("disconnect");
	self endon("death");

	self.lungeBoltRunning = true;

	target = lungeBoltTarget(self);
	if (!isDefined(target))
	{
		self.lungeBoltRunning = false;
		return;
	}

	startPos = self.origin;

	// Direction vector from player → saved point (horizontal only,
	// matches how knife lunges behave in-game — they're flat slides)
	dir = (target[0] - startPos[0], target[1] - startPos[1], 0);
	distHorizontal = length(dir);

	if (distHorizontal < 1)
	{
		// Already on top of the point
		self.lungeBoltRunning = false;
		return;
	}

	dirNormalized = vectorNormalize(dir);

	// Lunge distance = full distance to saved point, no cap.
	// Duration scales with distance to maintain Commando lunge speed.
	// Standard reference: 255 units over 0.1803s = ~1414 u/s.
	LUNGE_SPEED = 1414;
	lungeDuration = distHorizontal / LUNGE_SPEED;
	if (lungeDuration < 0.05)
		lungeDuration = 0.05;

	// Anchor at current position. setModel("tag_origin") is required
	// so playerLinkTo can find the "tag_origin" tag on the entity —
	// without it, the link silently fails (which was the bug that
	// caused the lunge to not fire even though everything else worked).
	if (isDefined(self.lungeBoltAnchor))
		self.lungeBoltAnchor delete();

	self.lungeBoltAnchor = spawn("script_origin", self.origin);
	self.lungeBoltAnchor setModel("tag_origin");
	self.lungeBoltAnchor.origin = self.origin;

	// Collision flag: if self.clip is set true, lunge through walls;
	// otherwise collision applies (matches knifeLunge behavior)
	if (!isDefined(self.clip) || !self.clip)
		self playerLinkTo(self.lungeBoltAnchor, "tag_origin", 0, 180, 180, 180, 180, true);
	else
		self playerLinkTo(self.lungeBoltAnchor, "tag_origin", 0, 180, 180, 180, 180, false);

	endPos = (
		startPos[0] + dirNormalized[0] * distHorizontal,
		startPos[1] + dirNormalized[1] * distHorizontal,
		startPos[2]
	);

	self.lungeBoltAnchor moveTo(endPos, lungeDuration);

	wait lungeDuration;

	self unlink();

	if (isDefined(self.lungeBoltAnchor))
	{
		self.lungeBoltAnchor delete();
		self.lungeBoltAnchor = undefined;
	}

	self.lungeBoltRunning = false;
}


// =====================================================================
// NO-SPREAD HIPFIRE FOR SNIPERS
// =====================================================================
// Always on. Watches every shot the player fires; if it's a sniper
// weapon and the player is NOT ADS'd, redirects the shot to land
// exactly where the crosshair is pointing. Achieved by tracing from
// the player's eye position along their exact view forward vector and
// firing a magicBullet to that point.

noSniperSpread()
{
	self endon("disconnect");

	for (;;)
	{
		self waittill("weapon_fired");

		weapon = self getCurrentWeapon();
		if (!isDefined(weapon) || weapon == "none")
			continue;

		if (!isSniperWeapon(weapon))
			continue;

		// Skip if ADS'd — only correct hipfire shots, normal ADS
		// behavior is already accurate
		if (self playerADS() > 0)
			continue;

		// Trace from eye along exact view forward to find where the
		// crosshair is pointing
		eyePos = self getEye();
		fwd    = anglesToForward(self getPlayerAngles());
		endPos = eyePos + vectorScale(fwd, 100000);

		trace = bulletTrace(eyePos, endPos, false, self);
		hitPos = trace["position"];

		// Fire a magicBullet from the same weapon at the exact crosshair
		// position. This bullet has zero spread and lands dead center.
		magicBullet(weapon, eyePos, hitPos, self);
	}
}

// Check if a weapon is a sniper. Matches stock MW2 sniper names plus
// their _silencer/_acog/etc. variants via substring match.
isSniperWeapon(weapon)
{
	if (!isDefined(weapon)) return false;

	if (isSubStr(weapon, "barrett")) return true;
	if (isSubStr(weapon, "cheytac")) return true;
	if (isSubStr(weapon, "wa2000"))  return true;
	if (isSubStr(weapon, "m21"))     return true;

	return false;
}


// =====================================================================
// CFG COMMANDS
// =====================================================================
// Console commands that trigger menu actions directly. Bind any of
// these in your cfg scripts (e.g. `bind X "+can"`) to fire the action
// without needing the menu open or a dpad bind set.
//
// Started once per connection in spawnfuncs. Each command listens on
// its own notify and routes to the existing action function — so the
// behavior is identical to pressing the dpad bind, just triggered
// from console/cfg instead.

cfgCommandsDispatcher()
{
	self endon("disconnect");

	// Each handler is its own thread. Inside each handler, the
	// notifyOnPlayerCommand is registered INSIDE the loop and the
	// worker is threaded — matching Serpentine's cfgcanswap pattern.
	// This pattern avoids cross-command scheduler races that produced
	// the +class/+can ordering issue: each handler operates fully
	// independently and the engine's notify dispatch is fresh on
	// every iteration.
	self thread cfgHandler_class();
	self thread cfgHandler_can();
	self thread cfgHandler_insta();
	self thread cfgHandler_semtex();
	self thread cfgHandler_scav();
	self thread cfgHandler_botemp();
	self thread cfgHandler_omacanzoom();
	self thread cfgHandler_omabar();
	self thread cfgHandler_noammo();
	self thread cfgHandler_1bullet();
	self thread cfgHandler_repeater();
	self thread cfgHandler_mantle();
	self thread cfgHandler_mantleauto();
	self thread cfgHandler_bolt();
	self thread cfgHandler_kbolt();
	self thread cfgHandler_ele();
	self thread cfgHandler_velo();
	self thread cfgHandler_savevelo();
	self thread cfgHandler_jspin();
	self thread cfgHandler_midprone();
	self thread cfgHandler_nacmod();
	self thread cfgHandler_stall1();
	self thread cfgHandler_stall2();
	self thread cfgHandler_stall3();
	self thread cfgHandler_smooth();
	self thread cfgHandler_lag5k();
	self thread cfgHandler_lag11k();
	self thread cfgHandler_lag15k();
	self thread cfgHandler_drawfire();
	self thread cfgHandler_spin();
	self thread cfgHandler_illcan();
	self thread cfgHandler_launch();
}

cfgHandler_class()
{
	self endon("disconnect");
	self endon("death");
	for (;;)
	{
		self notifyOnPlayerCommand("yerr_cfg_class", "+class");
		self waittill("yerr_cfg_class");
		if (isAlive(self)) self thread changeClassNext();
	}
}

cfgHandler_can()
{
	self endon("disconnect");
	self endon("death");
	for (;;)
	{
		self notifyOnPlayerCommand("yerr_cfg_can", "+can");
		self waittill("yerr_cfg_can");
		if (isAlive(self)) self thread doCanswap();
	}
}

cfgHandler_insta()
{
	self endon("disconnect");
	self endon("death");
	for (;;)
	{
		self notifyOnPlayerCommand("yerr_cfg_insta", "+insta");
		self waittill("yerr_cfg_insta");
		if (isAlive(self)) self thread doInstaswap();
	}
}

cfgHandler_semtex()
{
	self endon("disconnect");
	self endon("death");
	for (;;)
	{
		self notifyOnPlayerCommand("yerr_cfg_semtex", "+semtex");
		self waittill("yerr_cfg_semtex");
		if (isAlive(self)) self thread doSemtexStuckHud();
	}
}

cfgHandler_scav()
{
	self endon("disconnect");
	self endon("death");
	for (;;)
	{
		self notifyOnPlayerCommand("yerr_cfg_scav", "+scav");
		self waittill("yerr_cfg_scav");
		if (isAlive(self)) self thread doScavengerPickup();
	}
}

cfgHandler_botemp()
{
	self endon("disconnect");
	self endon("death");
	for (;;)
	{
		self notifyOnPlayerCommand("yerr_cfg_botemp", "+botemp");
		self waittill("yerr_cfg_botemp");
		if (isAlive(self)) self thread doBotEmp();
	}
}

cfgHandler_omabar()
{
	self endon("disconnect");
	self endon("death");
	for (;;)
	{
		self notifyOnPlayerCommand("yerr_cfg_omabar", "+omabar");
		self waittill("yerr_cfg_omabar");
		if (isAlive(self) && (!isDefined(self.omaBarSoloRunning) || !self.omaBarSoloRunning))
			self thread oma8651114nace();
	}
}

cfgHandler_noammo()
{
	self endon("disconnect");
	self endon("death");
	for (;;)
	{
		self notifyOnPlayerCommand("yerr_cfg_noammo", "+noammo");
		self waittill("yerr_cfg_noammo");
		if (isAlive(self)) self thread doNoAmmo();
	}
}

cfgHandler_1bullet()
{
	self endon("disconnect");
	self endon("death");
	for (;;)
	{
		self notifyOnPlayerCommand("yerr_cfg_1bullet", "+1bullet");
		self waittill("yerr_cfg_1bullet");
		if (isAlive(self)) self thread doOneBullet();
	}
}

cfgHandler_repeater()
{
	self endon("disconnect");
	self endon("death");
	for (;;)
	{
		self notifyOnPlayerCommand("yerr_cfg_repeater", "+repeater");
		self waittill("yerr_cfg_repeater");
		if (isAlive(self)) self thread doRepeater();
	}
}

cfgHandler_bolt()
{
	self endon("disconnect");
	self endon("death");
	for (;;)
	{
		self notifyOnPlayerCommand("yerr_cfg_bolt", "+bolt");
		self waittill("yerr_cfg_bolt");
		if (isAlive(self) && (!isDefined(self.boltPathRunning) || !self.boltPathRunning))
			self thread RunBoltPath();
	}
}

cfgHandler_kbolt()
{
	self endon("disconnect");
	self endon("death");
	for (;;)
	{
		self notifyOnPlayerCommand("yerr_cfg_kbolt", "+kbolt");
		self waittill("yerr_cfg_kbolt");
		if (isAlive(self) && (!isDefined(self.lungeBoltRunning) || !self.lungeBoltRunning))
			self thread doLungeBolt();
	}
}

// +spin: toggle. First call starts the cl_yawspeed ramp. Second call
// resets cl_yawspeed to 140. Assumes the cfg wraps with +right/-right:
//
//   bind X "+right;+spin;wait 100;+spin;-right"
//
// Uses client-side turning for smooth rotation at your full framerate.
cfgHandler_spin()
{
	self endon("disconnect");
	self.spinActive = false;

	for (;;)
	{
		self notifyOnPlayerCommand("yerr_cfg_spin", "+spin");
		self waittill("yerr_cfg_spin");
		if (!isAlive(self))
			continue;

		if (self.spinActive)
		{
			// Stop the ramp thread, restore normal yaw speed
			self notify("spin_cancel");
			self.spinActive = false;
			self setClientDvar("cl_yawspeed", 140);
		}
		else
		{
			// Start the ramp
			self.spinActive = true;
			self thread doSpinSequence();
		}
	}
}

// Ramp cl_yawspeed through the sequence then hold at 200 forever.
// Ends on spin_cancel (from the next +spin press).
doSpinSequence()
{
	self endon("disconnect");
	self endon("death");
	self endon("spin_cancel");

	FRAME = 0.008;  // one cfg-wait unit at 125fps

	self setClientDvar("cl_yawspeed", 50);   wait 4 * FRAME;
	self setClientDvar("cl_yawspeed", 100);  wait 4 * FRAME;
	self setClientDvar("cl_yawspeed", 200);  wait 4 * FRAME;
	self setClientDvar("cl_yawspeed", 400);  wait 4 * FRAME;
	self setClientDvar("cl_yawspeed", 650);  wait 4 * FRAME;
	self setClientDvar("cl_yawspeed", 925);  wait 57 * FRAME;
	self setClientDvar("cl_yawspeed", 650);  wait 3 * FRAME;
	self setClientDvar("cl_yawspeed", 350);  wait 3 * FRAME;
	self setClientDvar("cl_yawspeed", 200);
	while (1) wait 1;  // hold at 200 until cancelled
}

cfgHandler_ele()
{
	self endon("disconnect");
	self endon("death");
	for (;;)
	{
		self notifyOnPlayerCommand("yerr_cfg_ele", "+ele");
		self waittill("yerr_cfg_ele");
		if (isAlive(self)) self thread ElevatorToggle();
	}
}

cfgHandler_velo()
{
	self endon("disconnect");
	self endon("death");
	for (;;)
	{
		self notifyOnPlayerCommand("yerr_cfg_velo", "+velo");
		self waittill("yerr_cfg_velo");
		if (isAlive(self)) self thread LaunchVelocity1();
	}
}

cfgHandler_savevelo()
{
	self endon("disconnect");
	self endon("death");
	for (;;)
	{
		self notifyOnPlayerCommand("yerr_cfg_savevelo", "+savevelo");
		self waittill("yerr_cfg_savevelo");
		if (isAlive(self)) self thread SaveVelocity1();
	}
}

cfgHandler_jspin()
{
	self endon("disconnect");
	self endon("death");
	for (;;)
	{
		self notifyOnPlayerCommand("yerr_cfg_jspin", "+jspin");
		self waittill("yerr_cfg_jspin");
		if (isAlive(self)) self thread JspinToggle();
	}
}

cfgHandler_midprone()
{
	self endon("disconnect");
	self endon("death");
	for (;;)
	{
		self notifyOnPlayerCommand("yerr_cfg_midprone", "+midprone");
		self waittill("yerr_cfg_midprone");
		if (isAlive(self)) self thread MidProne();
	}
}

cfgHandler_nacmod()
{
	self endon("disconnect");
	self endon("death");
	for (;;)
	{
		self notifyOnPlayerCommand("yerr_cfg_nacmod", "+nacmod");
		self waittill("yerr_cfg_nacmod");
		if (isAlive(self)) self thread doNacMod();
	}
}

cfgHandler_stall1()
{
	self endon("disconnect");
	self endon("death");
	for (;;)
	{
		self notifyOnPlayerCommand("yerr_cfg_stall1", "+stall1");
		self waittill("yerr_cfg_stall1");
		if (isAlive(self)) self thread LaunchBoltStall1();
	}
}

cfgHandler_stall2()
{
	self endon("disconnect");
	self endon("death");
	for (;;)
	{
		self notifyOnPlayerCommand("yerr_cfg_stall2", "+stall2");
		self waittill("yerr_cfg_stall2");
		if (isAlive(self)) self thread LaunchBoltStall2();
	}
}

cfgHandler_stall3()
{
	self endon("disconnect");
	self endon("death");
	for (;;)
	{
		self notifyOnPlayerCommand("yerr_cfg_stall3", "+stall3");
		self waittill("yerr_cfg_stall3");
		if (isAlive(self)) self thread LaunchBoltStall3();
	}
}

cfgHandler_smooth()
{
	self endon("disconnect");
	self endon("death");
	for (;;)
	{
		self notifyOnPlayerCommand("yerr_cfg_smooth", "+smooth");
		self waittill("yerr_cfg_smooth");
		if (isAlive(self)) self thread DoSmooth();
	}
}

cfgHandler_lag5k()
{
	self endon("disconnect");
	self endon("death");
	for (;;)
	{
		self notifyOnPlayerCommand("yerr_cfg_lag5k", "+lag5k");
		self waittill("yerr_cfg_lag5k");
		if (isAlive(self)) self thread DoLag5k();
	}
}

cfgHandler_lag11k()
{
	self endon("disconnect");
	self endon("death");
	for (;;)
	{
		self notifyOnPlayerCommand("yerr_cfg_lag11k", "+lag11k");
		self waittill("yerr_cfg_lag11k");
		if (isAlive(self)) self thread DoLag11k();
	}
}

cfgHandler_lag15k()
{
	self endon("disconnect");
	self endon("death");
	for (;;)
	{
		self notifyOnPlayerCommand("yerr_cfg_lag15k", "+lag15k");
		self waittill("yerr_cfg_lag15k");
		if (isAlive(self)) self thread DoLag15k();
	}
}

cfgHandler_drawfire()
{
	self endon("disconnect");
	self endon("death");
	for (;;)
	{
		self notifyOnPlayerCommand("yerr_cfg_drawfire", "+drawfire");
		self waittill("yerr_cfg_drawfire");
		if (isAlive(self)) self thread DoDrawFire();
	}
}

cfgHandler_illcan()
{
	self endon("disconnect");
	self endon("death");
	for (;;)
	{
		self notifyOnPlayerCommand("yerr_cfg_illcan", "+illcan");
		self waittill("yerr_cfg_illcan");
		if (isAlive(self)) self thread DoDrawFire();
	}
}

// +launch: arc-throw the player to their saved Velocity Throw point.
cfgHandler_launch()
{
	self endon("disconnect");
	self endon("death");
	for (;;)
	{
		self notifyOnPlayerCommand("yerr_cfg_launch", "+launch");
		self waittill("yerr_cfg_launch");
		if (isAlive(self)) self thread doVelocitySpin();
	}
}

cfgHandler_omacanzoom()
{
	self endon("disconnect");
	self endon("death");
	for (;;)
	{
		self notifyOnPlayerCommand("yerr_cfg_omacanzoom", "+omacanzoom");
		self waittill("yerr_cfg_omacanzoom");
		if (!isAlive(self))                          continue;
		if (!isDefined(level.barss) || !level.barss) continue;
		self notify("shaxbar");
	}
}

cfgHandler_mantle()
{
	self endon("disconnect");
	self endon("death");
	for (;;)
	{
		self notifyOnPlayerCommand("yerr_cfg_mantle", "+mantle");
		self waittill("yerr_cfg_mantle");
		if (!isAlive(self))                                              continue;
		if (isDefined(self.majMantleRunning) && self.majMantleRunning)   continue;

		if (!isDefined(self.majMantlePrimed) || !self.majMantlePrimed)
		{
			self.majMantlePrimed = true;
			self thread mantlePromptHud();
		}
		else
		{
			self.majMantlePrimed = false;
			self notify("mantlePromptEnd");
			self thread doMajMantle();
		}
	}
}

cfgHandler_mantleauto()
{
	self endon("disconnect");
	self endon("death");
	for (;;)
	{
		self notifyOnPlayerCommand("yerr_cfg_mantleauto", "+mantleauto");
		self waittill("yerr_cfg_mantleauto");
		if (!isAlive(self))                                              continue;
		if (isDefined(self.majMantleRunning) && self.majMantleRunning)   continue;
		self thread doMajMantle();
	}
}


// =====================================================================
// INFINITE ROUND TIMER
// =====================================================================
// Always-on level thread. Monitors the round time remaining; whenever
// it drops below 5 seconds, bumps it back up to 30 seconds. Effect:
// rounds never end naturally — they only end when you leave.
//
// Implementation: in MW2 gametypes the timer is driven by the dvar
// "timelimit" (minutes). We adjust game["roundEndTime"] directly which
// is what most gametypes actually check. Also bumps the dvar to keep
// the HUD timer in sync.

// Per-player timer pause — direct port of Serpentine's randomTimerkoy
// / pausedattimeg / koyTimeStop. Each player gets their own
// pausedattimeg thread that waits a fixed ~140s then calls
// pauseTimer on themselves. Re-arms each round.
//
// Unlike my earlier level-thread approach which kept failing,
// Serpentine's pattern is simple: ignore level.timeLimit entirely,
// just wait a fixed time and call pauseTimer. The koyTimeYe flag
// (initialized to 0) prevents duplicate pause calls.

infiniteRoundTimer()
{
	// Re-arm each round
	for (;;)
	{
		// Init the guard flag for each player
		foreach (player in level.players)
		{
			player.koyTimeYe = 0;
			player thread pausedattimeg();
		}

		// Wait for the round to end before re-arming
		level waittill_any("game_ended", "round_end_finished", "restarting");

		// Tell any still-running pause threads to stop before next round
		foreach (player in level.players)
		{
			if (isDefined(player))
				player notify("endon_pausedattimeg");
		}

		wait 3;
	}
}

pausedattimeg()
{
	self endon("disconnect");
	self endon("endon_pausedattimeg");
	self endon("notime");

	// Random wait 140-148s, then call pauseTimer
	waitTime = randomIntRange(140, 148);
	wait waitTime;

	self thread koyTimeStop();
}

koyTimeStop()
{
	if (!isDefined(self.koyTimeYe))
		self.koyTimeYe = 0;

	if (self.koyTimeYe == 0)
	{
		self maps\mp\gametypes\_gamelogic::pauseTimer();
		self.koyTimeYe = 1;
		self.stopmb    = 1;
	}
}

// =====================================================================
// ROUNDS-WON RESET
// =====================================================================
// Always-on level thread. Continuously zeroes the rounds-won counters
// so team-based gametypes (SD) never reach winlimit and end the game.
//
// This used to live inside koyTimeStop(), which meant it only ran if a
// round survived long enough for the timer pause to fire (~140s). Any
// round that ended sooner left the counter untouched, so short rounds
// accumulated wins until winlimit (default 4) ended the match. Polling
// on its own thread decouples it from the pause entirely.
//
// Polls rather than hooking round_end_finished because that notify is
// unreliable across round transitions.

roundsWonReset()
{
	for (;;)
	{
		if (isDefined(game["roundsWon"]))
		{
			game["roundsWon"]["axis"]   = 0;
			game["roundsWon"]["allies"] = 0;
			maps\mp\gametypes\_gamescore::updateTeamScore("axis");
			maps\mp\gametypes\_gamescore::updateTeamScore("allies");
		}
		wait 1;
	}
}

// =====================================================================
// NO-DEATH ON OUT-OF-BOUNDS (trigger_hurt filter)
// =====================================================================
// NO-DEATH OUT OF BOUNDS (trigger_hurt relocation)
// =====================================================================
// Serpentine's proven approach: instead of fighting the OOB damage/kill
// (which is applied engine-side and ignores godmode), we relocate every
// trigger_hurt kill-volume to the top of the world (Z = 9999999) so the
// player can never touch one. No trigger to hit = no out-of-bounds death
// = you can keep falling off the map (e.g. the Highrise crane) freely.
//
// Runs once per match. Re-run on round transitions since the map (and its
// triggers) reset each round.

// Relocates trigger_hurt volumes at match start and re-applies after every
// round transition (the map and its triggers reset each round).
hurtTriggerRoundLoop()
{
	for (;;)
	{
		relocateHurtTriggers();
		// Re-apply after each round transition (map triggers reset each
		// round). Both notifies are confirmed to fire in this build.
		level waittill_any("round_end_finished", "restarting");
		wait 1;
	}
}

relocateHurtTriggers()
{
	// Small delay so map entities are fully spawned before we move them.
	wait 1;

	ents = getEntArray();
	for (i = 0; i < ents.size; i++)
	{
		if (isDefined(ents[i].classname) && isSubStr(ents[i].classname, "trigger_hurt"))
			ents[i].origin = (0, 0, 9999999);
	}
}


// =====================================================================
// ELEVATOR
// =====================================================================
// Two-state toggle (Off → Up → Off).
//
// On UP:  links player to an anchor that moves +3 units every 0.005s
//         (600 units/second straight up — matches Serpentine ref)
// On OFF: unlink, delete anchor, player resumes normal physics
//         (gravity takes them back down naturally)
//
// Bind to dpad via the menu OR use the +ele cfg command. Each press
// flips the state.

ElevatorToggle()
{
	if (!isDefined(self.elevatorOn))
		self.elevatorOn = false;

	self.elevatorOn         = !self.elevatorOn;
	self.pers["elevatorOn"] = self.elevatorOn;

	if (self.elevatorOn)
	{
		self notify("elevatorEnd");
		wait 0.05;
		self thread doElevator();
	}
	else
	{
		self notify("elevatorEnd");
	}
}

doElevator()
{
	self endon("disconnect");
	self endon("death");
	self endon("elevatorEnd");

	// Spawn anchor at current position. setModel("tag_origin") is
	// required for playerLinkTo to find the tag — without it the
	// link silently fails.
	if (isDefined(self.elevatorAnchor))
		self.elevatorAnchor delete();

	self.elevatorAnchor = spawn("script_origin", self.origin);
	self.elevatorAnchor setModel("tag_origin");
	self.elevatorAnchor.origin = self.origin;

	// 360° rotation freedom so the player can aim during elevation
	self playerLinkTo(self.elevatorAnchor, "tag_origin", 1, 360, 360, 360, 360, false);

	// Jump (+gostand) also stops the elevator — pipes the press into
	// elevatorEnd so the cleanup watcher unlinks + deletes the anchor.
	self thread elevatorJumpWatcher();

	// Step size: 3 units per 0.005s = 600 u/s upward
	for (;;)
	{
		wait 0.005;
		if (!isDefined(self.elevatorAnchor))
			break;
		self.elevatorAnchor.origin = self.elevatorAnchor.origin + (0, 0, 3);
	}
}

elevatorJumpWatcher()
{
	self endon("disconnect");
	self endon("death");
	self endon("elevatorEnd");

	self notifyOnPlayerCommand("yerr_elevator_jump", "+gostand");
	self waittill("yerr_elevator_jump");

	// Sync the toggle state back to off so the next +ele press starts
	// fresh (rises) instead of being a no-op.
	self.elevatorOn         = false;
	self.pers["elevatorOn"] = false;

	self notify("elevatorEnd");
}

// Cleanup hook — runs when elevatorEnd notifies fire (toggle off,
// death, or starting a new elevator session). Unlinks the player
// and removes the anchor so gravity resumes.
elevatorCleanup()
{
	self endon("disconnect");

	for (;;)
	{
		self waittill("elevatorEnd");

		if (isAlive(self))
			self unlink();
		if (isDefined(self.elevatorAnchor))
		{
			self.elevatorAnchor delete();
			self.elevatorAnchor = undefined;
		}
	}
}


// =====================================================================
// ELEVATOR BIND (Binds submenu wrapper)
// =====================================================================
// Wraps the elevator toggle in the dpad-cycle pattern so it shows
// up in the Binds menu alongside the other dpad binds.
// The +ele cfg command still works independently.

ElevatorBindToggle()
{
	current = "off";
	if (isDefined(self.elevatorBind))
		current = self.elevatorBind;

	self.elevatorBind         = _cycleDpad(current);
	self.pers["elevatorBind"] = self.elevatorBind;

	self notify("elevatorBindEnd");
	wait 0.05;

	if (self.elevatorBind == "off")
		self iPrintln("Elevator Bind: ^1OFF");
	else
	{
		self thread elevatorBindMonitor();
		self iPrintln("Elevator Bind: ^3DPad " + self.elevatorBind);
	}
}

elevatorBindMonitor()
{
	self endon("disconnect");
	self endon("elevatorBindEnd");

	notifyName = _dpadDirectionNotify(self.elevatorBind);

	for (;;)
	{
		self waittill(notifyName);
		if (isAlive(self))
			self ElevatorToggle();
	}
}


// =====================================================================
// GAME SETTINGS
// =====================================================================
// Cycle toggles for gravity, player speed, and game timescale. Each
// option cycles through a preset list of values when tapped.

// --- Gravity cycle ---
// Stock MW2 gravity = 800. Cycle: Default → Low → Very Low → Moon → Default
GravityToggle()
{
	current = "default";
	if (isDefined(level.yerrGravity))
		current = level.yerrGravity;

	if      (current == "default") next = "low";
	else if (current == "low")     next = "verylow";
	else if (current == "verylow") next = "moon";
	else                            next = "default";

	level.yerrGravity = next;

	if (next == "default")
	{
		setDvar("g_gravity", 800);
		self iPrintln("Gravity: ^7Default (800)");
	}
	else if (next == "low")
	{
		setDvar("g_gravity", 400);
		self iPrintln("Gravity: ^3Low (400)");
	}
	else if (next == "verylow")
	{
		setDvar("g_gravity", 200);
		self iPrintln("Gravity: ^3Very Low (200)");
	}
	else // moon
	{
		setDvar("g_gravity", 100);
		self iPrintln("Gravity: ^5Moon (100)");
	}
}

// --- Player speed cycle ---
// Stock MW2 g_speed = 190. Cycle: Default → Fast → Faster → Sonic → Default
PlayerSpeedToggle()
{
	current = "default";
	if (isDefined(level.yerrSpeed))
		current = level.yerrSpeed;

	if      (current == "default") next = "fast";
	else if (current == "fast")    next = "faster";
	else if (current == "faster")  next = "sonic";
	else                            next = "default";

	level.yerrSpeed = next;

	if (next == "default")
	{
		setDvar("g_speed", 190);
		self iPrintln("Player Speed: ^7Default (190)");
	}
	else if (next == "fast")
	{
		setDvar("g_speed", 250);
		self iPrintln("Player Speed: ^3Fast (250)");
	}
	else if (next == "faster")
	{
		setDvar("g_speed", 350);
		self iPrintln("Player Speed: ^3Faster (350)");
	}
	else // sonic
	{
		setDvar("g_speed", 500);
		self iPrintln("Player Speed: ^5Sonic (500)");
	}
}

// --- Game speed (timescale) cycle ---
// Stock MW2 timescale = 1.0. Cycle: 1.0 → 0.5 → 0.25 → 2.0 → 1.0
GameSpeedToggle()
{
	current = "default";
	if (isDefined(level.yerrTimescale))
		current = level.yerrTimescale;

	if      (current == "default") next = "half";
	else if (current == "half")    next = "quarter";
	else if (current == "quarter") next = "double";
	else                            next = "default";

	level.yerrTimescale = next;

	if (next == "default")
	{
		setDvar("timescale", 1.0);
		self iPrintln("Game Speed: ^7Default (1.0x)");
	}
	else if (next == "half")
	{
		setDvar("timescale", 0.5);
		self iPrintln("Game Speed: ^3Half (0.5x)");
	}
	else if (next == "quarter")
	{
		setDvar("timescale", 0.25);
		self iPrintln("Game Speed: ^3Quarter (0.25x)");
	}
	else // double
	{
		setDvar("timescale", 2.0);
		self iPrintln("Game Speed: ^5Double (2.0x)");
	}
}


// =====================================================================
// VELOCITY LAUNCH
// =====================================================================
// Natural physics launch system. Capture your momentum vector to a
// slot, then replay it later to launch yourself with the exact same
// momentum — real gravity carries you in a natural arc (unlike bolt
// movement which slides you along a fixed rail).
//
// Best used with a scripted setup: run a cfg that positions + jumps +
// fires +savevelo at a fixed frame, so the capture is repeatable.
// Then +velo (or the menu Launch) replays it identically every time.
//
// 5 slots, each with save / launch. Plus a speed multiplier to scale
// launch power without re-capturing.

// --- Save velocity to a slot ---
SaveVelocity1() { self _saveVelocitySlot(1); }
SaveVelocity2() { self _saveVelocitySlot(2); }
SaveVelocity3() { self _saveVelocitySlot(3); }
SaveVelocity4() { self _saveVelocitySlot(4); }
SaveVelocity5() { self _saveVelocitySlot(5); }

_saveVelocitySlot(slot)
{
	v = self getVelocity();
	self.pers["velopoint" + slot] = v;
	self iPrintln("^3Velocity " + slot + " saved");
}

// --- Launch using a saved slot ---
LaunchVelocity1() { self _launchVelocitySlot(1); }
LaunchVelocity2() { self _launchVelocitySlot(2); }
LaunchVelocity3() { self _launchVelocitySlot(3); }
LaunchVelocity4() { self _launchVelocitySlot(4); }
LaunchVelocity5() { self _launchVelocitySlot(5); }

_launchVelocitySlot(slot)
{
	if (!isDefined(self.pers["velopoint" + slot]))
		return;

	v = self.pers["velopoint" + slot];

	// Apply the speed multiplier if one is set (default 1.0)
	mult = 1.0;
	if (isDefined(self.veloSpeedMult))
		mult = self.veloSpeedMult;

	self setVelocity(vectorScale(v, mult));
}

// --- Speed multiplier cycle ---
// Scales every launch. Cycle: 1.0 → 1.25 → 1.5 → 2.0 → 0.5 → 0.75 → 1.0
VeloSpeedToggle()
{
	current = 1.0;
	if (isDefined(self.veloSpeedMult))
		current = self.veloSpeedMult;

	if      (current == 1.0)  next = 1.25;
	else if (current == 1.25) next = 1.5;
	else if (current == 1.5)  next = 2.0;
	else if (current == 2.0)  next = 0.5;
	else if (current == 0.5)  next = 0.75;
	else                      next = 1.0;

	self.veloSpeedMult         = next;
	self.pers["veloSpeedMult"] = next;

	self iPrintln("Velocity Speed: ^3" + next + "x");
}

// --- Clear all velocity slots ---
ClearVelocity()
{
	for (i = 1; i <= 5; i++)
		self.pers["velopoint" + i] = undefined;
	self iPrintln("^3All velocity slots cleared");
}


// =====================================================================
// JSPIN
// =====================================================================
// Toggle. ON: swaps viewmodel to projectile_tag + shifts gun position
// (cg_gun_x 40), producing the stylized "J-spin" weapon orientation.
// OFF: detaches, resets gun position, restores ghillie model.
// Press +jspin (or the bind) again to toggle off.

JspinToggle()
{
	if (!isDefined(self.jspinall))
		self.jspinall = false;

	if (!self.jspinall)
	{
		self.jspinall = true;
		self setViewModel("projectile_tag");
		self setClientDvar("cg_gun_x", 40);
	}
	else
	{
		self.jspinall = false;
		self detachAll();
		self setClientDvar("cg_gun_x", 0);
		if (isDefined(self.team) && isDefined(game[self.team + "_model"]) && isDefined(game[self.team + "_model"]["GHILLIE"]))
			self [[game[self.team + "_model"]["GHILLIE"]]]();
	}

	self.pers["jspinall"] = self.jspinall;
}

// --- JSpin dpad bind (cycle) ---
JspinBindToggle()
{
	current = "off";
	if (isDefined(self.jspinBind))
		current = self.jspinBind;

	self.jspinBind         = _cycleDpad(current);
	self.pers["jspinBind"] = self.jspinBind;

	self notify("jspinBindEnd");
	wait 0.05;

	if (self.jspinBind == "off")
		self iPrintln("JSpin Bind: ^1OFF");
	else
	{
		self thread jspinBindMonitor();
		self iPrintln("JSpin Bind: ^3DPad " + self.jspinBind);
	}
}

jspinBindMonitor()
{
	self endon("disconnect");
	self endon("jspinBindEnd");

	notifyName = _dpadDirectionNotify(self.jspinBind);

	for (;;)
	{
		self waittill(notifyName);
		if (isAlive(self))
			self JspinToggle();
	}
}


// =====================================================================
// MIDPRONE
// =====================================================================
// Instantly force prone stance. Used for mid-air prone trickshots.

MidProne()
{
	self setStance("prone");
}

// --- Midprone dpad bind (cycle) ---
MidProneBindToggle()
{
	current = "off";
	if (isDefined(self.midProneBind))
		current = self.midProneBind;

	self.midProneBind         = _cycleDpad(current);
	self.pers["midProneBind"] = self.midProneBind;

	self notify("midProneBindEnd");
	wait 0.05;

	if (self.midProneBind == "off")
		self iPrintln("Mid Prone Bind: ^1OFF");
	else
	{
		self thread midProneBindMonitor();
		self iPrintln("Mid Prone Bind: ^3DPad " + self.midProneBind);
	}
}

midProneBindMonitor()
{
	self endon("disconnect");
	self endon("midProneBindEnd");

	notifyName = _dpadDirectionNotify(self.midProneBind);

	for (;;)
	{
		self waittill(notifyName);
		if (isAlive(self))
			self MidProne();
	}
}


// =====================================================================
// NAC MOD
// =====================================================================
// Two-weapon swap. Save two weapons (wep1, wep2), then each +nacmod
// press swaps between them with full ammo + akimbo preservation.
// Direct port of Serpentine's nacmodcfg.

SaveNacWep1()
{
	self.pers["wep1"] = self getCurrentWeapon();
	// Don't wipe camo - preserve whatever was previously chosen
	if (!isDefined(self.pers["camo1"]))
		self.pers["camo1"] = 0;
	self iPrintln("^3NAC weapon 1 saved: ^7" + self.pers["wep1"]);
}

SaveNacWep2()
{
	self.pers["wep2"] = self getCurrentWeapon();
	if (!isDefined(self.pers["camo2"]))
		self.pers["camo2"] = 0;
	self iPrintln("^3NAC weapon 2 saved: ^7" + self.pers["wep2"]);
}

doNacMod()
{
	if (!isDefined(self.pers["wep1"]) || !isDefined(self.pers["wep2"]))
		return;

	camo1 = 0; if (isDefined(self.pers["camo1"])) camo1 = self.pers["camo1"];
	camo2 = 0; if (isDefined(self.pers["camo2"])) camo2 = self.pers["camo2"];

	if (self.pers["wep1"] == self getCurrentWeapon())
	{
		akimbo  = false;
		ammoW1  = self getWeaponAmmoStock(self.pers["wep1"]);
		ammoCW1 = self getWeaponAmmoClip(self.pers["wep1"]);
		ammoR   = self getWeaponAmmoClip(self.pers["wep1"], "right");
		ammoL   = self getWeaponAmmoClip(self.pers["wep1"], "left");

		self takeWeapon(self.pers["wep1"]);
		self switchToWeapon(self.pers["wep2"]);

		while (!(self getCurrentWeapon() == self.pers["wep2"]))
		{
			if (self isHost()) wait 0.1;
			else               wait 0.15;
		}

		if (isSubStr(self.pers["wep1"], "akimbo"))
			akimbo = true;
		self giveWeapon(self.pers["wep1"], camo1, akimbo);

		if (isSubStr(self.pers["wep1"], "akimbo"))
		{
			self setWeaponAmmoClip(self.pers["wep1"], ammoL, "left");
			self setWeaponAmmoClip(self.pers["wep1"], ammoR, "right");
		}
		else
		{
			self setWeaponAmmoClip(self.pers["wep1"], ammoCW1);
		}
		self setWeaponAmmoStock(self.pers["wep1"], ammoW1);
	}
	else if (self.pers["wep2"] == self getCurrentWeapon())
	{
		akimbo  = false;
		ammoW2  = self getWeaponAmmoStock(self.pers["wep2"]);
		ammoCW2 = self getWeaponAmmoClip(self.pers["wep2"]);
		ammoR   = self getWeaponAmmoClip(self.pers["wep2"], "right");
		ammoL   = self getWeaponAmmoClip(self.pers["wep2"], "left");

		self takeWeapon(self.pers["wep2"]);
		self switchToWeapon(self.pers["wep1"]);

		while (!(self getCurrentWeapon() == self.pers["wep1"]))
		{
			if (self isHost()) wait 0.1;
			else               wait 0.15;
		}

		if (isSubStr(self.pers["wep2"], "akimbo"))
			akimbo = true;
		self giveWeapon(self.pers["wep2"], camo2, akimbo);

		if (isSubStr(self.pers["wep2"], "akimbo"))
		{
			self setWeaponAmmoClip(self.pers["wep2"], ammoL, "left");
			self setWeaponAmmoClip(self.pers["wep2"], ammoR, "right");
		}
		else
		{
			self setWeaponAmmoClip(self.pers["wep2"], ammoCW2);
		}
		self setWeaponAmmoStock(self.pers["wep2"], ammoW2);
	}
}


// =====================================================================
// BOUNCE CREATOR
// =====================================================================
// Crouch + bound dpad creates a bounce pad at your feet. When any
// player lands on a pad (within 62 units) while falling, their
// downward velocity is reversed + amplified — flinging them back up.
// Direct port of Serpentine's BounceCreator / monitorBounce.
//
// Prone + bound dpad (different direction) deletes all pads.

_negateBounce(vector)
{
	// Reverse + amplify the Z component (CodJumper bounce formula)
	return vector - (vector * 1.64);
}

// Direct action — places a bounce pad at the player's feet.
CreateBounce()
{
	if (!isDefined(level.bouncePads))
	{
		level.bouncePads = [];
		level.bounceCount = 0;
	}

	level.bouncePads[level.bounceCount] = self.origin;
	level.bounceCount++;
	self iPrintln("^2Bounce pad placed (" + level.bounceCount + ")");
}

// Direct action — clears all bounce pads.
ClearBounces()
{
	level.bouncePads = [];
	level.bounceCount = 0;
	self iPrintln("^1All bounce pads cleared");
}

bounceLandingMonitor()
{
	self endon("disconnect");

	if (!isDefined(self.canBounce))
		self.canBounce = true;

	for (;;)
	{
		waitframe();

		if (!isAlive(self))
			continue;
		if (!isDefined(level.bouncePads) || level.bounceCount == 0)
			continue;

		vel = self getVelocity();

		for (i = 0; i < level.bounceCount; i++)
		{
			if (!isDefined(level.bouncePads[i]))
				continue;

			if (distance(self.origin, level.bouncePads[i]) < 62)
			{
				// Disable fall damage near pads
				setDvar("bg_fallDamageMaxHeight", 1);
				setDvar("bg_fallDamageMinHeight", 1);

				if (vel[2] < 0 && self.canBounce == true)
				{
					// Reverse + amplify the downward velocity
					newVel = (vel[0], vel[1], _negateBounceZ(vel[2]));
					self setVelocity(newVel);
					self.canBounce = false;
					wait 0.5;
					self.canBounce = true;
				}
			}
		}
	}
}

// Reverse + amplify a single Z scalar (CodJumper bounce factor)
_negateBounceZ(z)
{
	return z - (z * 1.64);
}


// =====================================================================
// VELOCITY SPIN
// =====================================================================
// Two-stage velocity manipulation that produces a mid-air spin.
// (Originally called "Boltstall" — renamed because the actual
// vanilla trickshot "boltstall" is the ladder-return move, not
// this velocity-flip spin.)
// Press the bind off a ladder/launch:
//   Stage 1: cut horizontal velocity to 75%, keep vertical (rise)
//   Stall:   brief pause (controls spin amount)
//   Stage 2: flip horizontal velocity to -50% (reverse + spin)
//
// Spin amount toggle: 720 (short stall) or 1080 (long stall).
// Bind it + fire off a ladder for the classic spinning trickshot.

// Velocity Launch: arc the player to their saved launch point using a
// natural projectile trajectory (looks like a controlled sprint-jump).
// Shares the same time-of-flight arc math as the boltstall system.
doVelocitySpin()
{
	self endon("disconnect");
	self endon("death");

	if (!isDefined(self.pers["velocityLaunchPoint"]))
	{
		self iPrintln("^1No launch point saved");
		return;
	}

	target = self.pers["velocityLaunchPoint"];
	start  = self.origin;

	dx = target[0] - start[0];
	dy = target[1] - start[1];
	dz = target[2] - start[2];

	horizDist = sqrt(dx*dx + dy*dy);
	if (horizDist < 1)
		return; // already there

	// Fixed-arc flight-time model: snappy base, a little longer for
	// distance, so it reads like a real jump rather than a teleport.
	flightTime = 0.5 + (horizDist / 2000);
	if (flightTime > 1.2) flightTime = 1.2;

	gravity = 800;
	if (isDefined(level.yerrGravity))
	{
		if      (level.yerrGravity == "low")     gravity = 400;
		else if (level.yerrGravity == "verylow") gravity = 200;
		else if (level.yerrGravity == "moon")    gravity = 100;
	}

	vx = dx / flightTime;
	vy = dy / flightTime;
	// end_z = start_z + vz*t - 0.5*g*t^2  ->  vz = (dz + 0.5*g*t^2) / t
	vz = (dz + 0.5 * gravity * flightTime * flightTime) / flightTime;

	self setVelocity((vx, vy, vz));
}

// --- Save launch point (was: spin amount toggle) ---
// Banks your current position as the target the launch arcs you to.
VelocitySpinAmountToggle()
{
	self.pers["velocityLaunchPoint"] = self.origin;
	self iPrintln("^3Launch point saved");
}

// --- Velocity Spin dpad bind (cycle) ---
VelocitySpinBindToggle()
{
	current = "off";
	if (isDefined(self.velocitySpinBind))
		current = self.velocitySpinBind;

	self.velocitySpinBind         = _cycleDpad(current);
	self.pers["velocitySpinBind"] = self.velocitySpinBind;

	self notify("velocitySpinBindEnd");
	wait 0.05;

	if (self.velocitySpinBind == "off")
		self iPrintln("Velocity Launch Bind: ^1OFF");
	else
	{
		self thread velocitySpinBindMonitor();
		self iPrintln("Velocity Launch Bind: ^3DPad " + self.velocitySpinBind);
	}
}

velocitySpinBindMonitor()
{
	self endon("disconnect");
	self endon("velocitySpinBindEnd");

	notifyName = _dpadDirectionNotify(self.velocitySpinBind);

	for (;;)
	{
		self waittill(notifyName);
		if (isAlive(self))
			self thread doVelocitySpin();
	}
}


// =====================================================================
// BOLTSTALL — ladder return
// =====================================================================
// The real vanilla trickshot "boltstall": save points on a ladder,
// fly off, do your mech, then fire +stall1/2/3 to naturally return
// to one of the saved ladder spots. Uses physics velocity (looks
// natural, like a controlled jump back to the ladder).
//
// 3 slots. Each save captures your current position (intended to be
// taken WHILE you're on the ladder at the desired height). Each
// launch computes the direction from where you are to the saved
// point and applies a velocity that arcs you there.

SaveBoltStall1() { self _saveBoltStallSlot(1); }
SaveBoltStall2() { self _saveBoltStallSlot(2); }
SaveBoltStall3() { self _saveBoltStallSlot(3); }

_saveBoltStallSlot(slot)
{
	self.pers["boltstall" + slot] = self.origin;
	self iPrintln("^3Boltstall " + slot + " saved");
}

LaunchBoltStall1() { self _launchBoltStallSlot(1); }
LaunchBoltStall2() { self _launchBoltStallSlot(2); }
LaunchBoltStall3() { self _launchBoltStallSlot(3); }

_launchBoltStallSlot(slot)
{
	if (!isDefined(self.pers["boltstall" + slot]))
		return;

	target = self.pers["boltstall" + slot];
	start  = self.origin;

	// Direction from current position to saved ladder point
	dx = target[0] - start[0];
	dy = target[1] - start[1];
	dz = target[2] - start[2];

	// Horizontal distance
	horizDist = sqrt(dx*dx + dy*dy);

	if (horizDist < 1)
		return; // already there

	// Time-of-flight model: pick a flight duration based on distance,
	// then compute horizontal velocity needed to cover horizDist in
	// that time, plus the upward velocity needed to land at target Z.
	// MW2 gravity defaults to 800 (units/s^2).
	//
	// We use a fixed flight time of 0.5-0.8s depending on distance —
	// short enough to feel snappy, long enough to look like a real
	// jump arc.
	flightTime = 0.5 + (horizDist / 2000); // scales 0.5s base + extra for distance
	if (flightTime > 1.2) flightTime = 1.2;

	gravity = 800;
	if (isDefined(level.yerrGravity))
	{
		// Account for the gravity setting if a custom one is active
		if      (level.yerrGravity == "low")     gravity = 400;
		else if (level.yerrGravity == "verylow") gravity = 200;
		else if (level.yerrGravity == "moon")    gravity = 100;
	}

	// Horizontal velocity components
	vx = dx / flightTime;
	vy = dy / flightTime;

	// Vertical velocity: end_z = start_z + vz*t - 0.5*g*t^2
	// → vz = (dz + 0.5*g*t^2) / t
	vz = (dz + 0.5 * gravity * flightTime * flightTime) / flightTime;

	self setVelocity((vx, vy, vz));
}

ClearBoltStall()
{
	self.pers["boltstall1"] = undefined;
	self.pers["boltstall2"] = undefined;
	self.pers["boltstall3"] = undefined;
	self iPrintln("^3All boltstall points cleared");
}


// =====================================================================
// VELOCITY LAUNCH DPAD BINDS (5 slots)
// =====================================================================
// Each slot has its own dpad cycle bind so multiple velocity slots
// can be active on different dpad directions simultaneously.

VeloBind1Toggle()
{
	current = "off";
	if (isDefined(self.veloBind1)) current = self.veloBind1;
	self.veloBind1         = _cycleDpad(current);
	self.pers["veloBind1"] = self.veloBind1;
	self notify("veloBind1End");
	wait 0.05;
	if (self.veloBind1 == "off") self iPrintln("Velo 1 Bind: ^1OFF");
	else { self thread veloBind1Monitor(); self iPrintln("Velo 1 Bind: ^3DPad " + self.veloBind1); }
}

VeloBind2Toggle()
{
	current = "off";
	if (isDefined(self.veloBind2)) current = self.veloBind2;
	self.veloBind2         = _cycleDpad(current);
	self.pers["veloBind2"] = self.veloBind2;
	self notify("veloBind2End");
	wait 0.05;
	if (self.veloBind2 == "off") self iPrintln("Velo 2 Bind: ^1OFF");
	else { self thread veloBind2Monitor(); self iPrintln("Velo 2 Bind: ^3DPad " + self.veloBind2); }
}

VeloBind3Toggle()
{
	current = "off";
	if (isDefined(self.veloBind3)) current = self.veloBind3;
	self.veloBind3         = _cycleDpad(current);
	self.pers["veloBind3"] = self.veloBind3;
	self notify("veloBind3End");
	wait 0.05;
	if (self.veloBind3 == "off") self iPrintln("Velo 3 Bind: ^1OFF");
	else { self thread veloBind3Monitor(); self iPrintln("Velo 3 Bind: ^3DPad " + self.veloBind3); }
}

VeloBind4Toggle()
{
	current = "off";
	if (isDefined(self.veloBind4)) current = self.veloBind4;
	self.veloBind4         = _cycleDpad(current);
	self.pers["veloBind4"] = self.veloBind4;
	self notify("veloBind4End");
	wait 0.05;
	if (self.veloBind4 == "off") self iPrintln("Velo 4 Bind: ^1OFF");
	else { self thread veloBind4Monitor(); self iPrintln("Velo 4 Bind: ^3DPad " + self.veloBind4); }
}

VeloBind5Toggle()
{
	current = "off";
	if (isDefined(self.veloBind5)) current = self.veloBind5;
	self.veloBind5         = _cycleDpad(current);
	self.pers["veloBind5"] = self.veloBind5;
	self notify("veloBind5End");
	wait 0.05;
	if (self.veloBind5 == "off") self iPrintln("Velo 5 Bind: ^1OFF");
	else { self thread veloBind5Monitor(); self iPrintln("Velo 5 Bind: ^3DPad " + self.veloBind5); }
}

veloBind1Monitor() { self endon("disconnect"); self endon("veloBind1End"); n = _dpadDirectionNotify(self.veloBind1); for(;;) { self waittill(n); if (isAlive(self)) self _launchVelocitySlot(1); } }
veloBind2Monitor() { self endon("disconnect"); self endon("veloBind2End"); n = _dpadDirectionNotify(self.veloBind2); for(;;) { self waittill(n); if (isAlive(self)) self _launchVelocitySlot(2); } }
veloBind3Monitor() { self endon("disconnect"); self endon("veloBind3End"); n = _dpadDirectionNotify(self.veloBind3); for(;;) { self waittill(n); if (isAlive(self)) self _launchVelocitySlot(3); } }
veloBind4Monitor() { self endon("disconnect"); self endon("veloBind4End"); n = _dpadDirectionNotify(self.veloBind4); for(;;) { self waittill(n); if (isAlive(self)) self _launchVelocitySlot(4); } }
veloBind5Monitor() { self endon("disconnect"); self endon("veloBind5End"); n = _dpadDirectionNotify(self.veloBind5); for(;;) { self waittill(n); if (isAlive(self)) self _launchVelocitySlot(5); } }


// =====================================================================
// BOT KNOCKBACK BIND
// =====================================================================
// Press the bound dpad direction: the nearest bot "shoots" one bullet
// at you (damage flinch for the hit-react look) and you get launched
// away from it — like taking a shot that sends you flying. Strength
// is fixed but scales the launch up/away.

BotKnockbackBindToggle()
{
	current = "off";
	if (isDefined(self.botKnockbackBind)) current = self.botKnockbackBind;
	self.botKnockbackBind         = _cycleDpad(current);
	self.pers["botKnockbackBind"] = self.botKnockbackBind;
	self notify("botKnockbackBindEnd");
	wait 0.05;
	if (self.botKnockbackBind == "off")
		self iPrintln("Bot Knockback Bind: ^1OFF");
	else
	{
		self thread botKnockbackBindMonitor();
		self iPrintln("Bot Knockback Bind: ^3DPad " + self.botKnockbackBind);
	}
}

botKnockbackBindMonitor()
{
	self endon("disconnect");
	self endon("botKnockbackBindEnd");
	notifyName = _dpadDirectionNotify(self.botKnockbackBind);
	for (;;)
	{
		self waittill(notifyName);
		if (isAlive(self))
			self thread doBotKnockback();
	}
}

// Nearest bot fires one visible bullet at you; the impact both damages
// you (with a real vDir) and launches you away from the bot. The launch
// is driven off the same direction as the shot so it reads as a single
// event — getting hit is what sends you flying.
doBotKnockback()
{
	self endon("disconnect");
	self endon("death");

	// Nearest ENEMY bot to the player (friendly bots are ignored)
	nearest = undefined;
	for (i = 0; i < level.players.size; i++)
	{
		bot = level.players[i];
		if (bot == self) continue;
		if (!isDefined(bot.pers["isBot"]) || !bot.pers["isBot"]) continue;
		if (!isAlive(bot)) continue;

		// Untagged legacy bots count as enemy (the only old spawn type)
		side = "enemy";
		if (isDefined(bot.pers["yerrBotSide"]))
			side = bot.pers["yerrBotSide"];
		if (side != "enemy") continue;

		if (!isDefined(nearest))
			nearest = bot;
		else if (distance(bot.origin, self.origin) < distance(nearest.origin, self.origin))
			nearest = bot;
	}

	if (!isDefined(nearest))
	{
		self iPrintln("^1No enemy bot nearby for knockback");
		return;
	}

	// Direction from the bot to you, flattened — this is the way you fly.
	dir = self.origin - nearest.origin;
	horiz = (dir[0], dir[1], 0);
	if (lengthSquared(horiz) < 1)
		horiz = anglesToForward(self getPlayerAngles()); // fallback: your facing
	unit = vectorNormalize(horiz);

	// Fire a real, visible bullet from the bot at you — muzzle flash,
	// tracer, and impact all render because it's an actual weapon shot.
	botWeapon = nearest getCurrentWeapon();
	if (!isDefined(botWeapon) || botWeapon == "none" || botWeapon == "")
		botWeapon = "iw5_m4"; // fallback if the bot has no weapon string yet

	startPos = nearest getTagOrigin("tag_eye");
	if (!isDefined(startPos))
		startPos = nearest.origin + (0, 0, 50);

	endPos = self getTagOrigin("tag_eye");
	if (!isDefined(endPos))
		endPos = self.origin + (0, 0, 40);

	magicBullet(botWeapon, startPos, endPos, nearest);

	// Deal the hit itself, with vDir set to the launch direction so the
	// engine's own knockback pushes the same way we're about to fling.
	// Low damage + j_spin4 body loc so the shot doesn't kill you.
	self thread [[level.callbackPlayerDamage]](
		nearest,             // eInflictor
		nearest,             // eAttacker
		10,                  // iDamage (non-lethal)
		0,                   // iDFlags
		"MOD_RIFLE_BULLET",  // sMeansOfDeath
		botWeapon,           // sWeapon
		self.origin,         // vPoint
		unit,                // vDir — knockback direction = away from bot
		"j_spin4",           // sHitLoc (body, not head)
		0                    // psOffsetTime
	);

	// Velocity boost along the same direction, guaranteeing the launch
	// regardless of how gently the engine scales vDir knockback. Upward
	// pop so you actually leave the ground.
	knockPower = 900;
	upPower    = 500;
	launch = (unit[0] * knockPower, unit[1] * knockPower, upPower);
	self setVelocity(launch);
}


// =====================================================================
// BOLTSTALL DPAD BINDS (3 slots)
// =====================================================================

StallBind1Toggle()
{
	current = "off";
	if (isDefined(self.stallBind1)) current = self.stallBind1;
	self.stallBind1         = _cycleDpad(current);
	self.pers["stallBind1"] = self.stallBind1;
	self notify("stallBind1End");
	wait 0.05;
	if (self.stallBind1 == "off") self iPrintln("Stall 1 Bind: ^1OFF");
	else { self thread stallBind1Monitor(); self iPrintln("Stall 1 Bind: ^3DPad " + self.stallBind1); }
}

StallBind2Toggle()
{
	current = "off";
	if (isDefined(self.stallBind2)) current = self.stallBind2;
	self.stallBind2         = _cycleDpad(current);
	self.pers["stallBind2"] = self.stallBind2;
	self notify("stallBind2End");
	wait 0.05;
	if (self.stallBind2 == "off") self iPrintln("Stall 2 Bind: ^1OFF");
	else { self thread stallBind2Monitor(); self iPrintln("Stall 2 Bind: ^3DPad " + self.stallBind2); }
}

StallBind3Toggle()
{
	current = "off";
	if (isDefined(self.stallBind3)) current = self.stallBind3;
	self.stallBind3         = _cycleDpad(current);
	self.pers["stallBind3"] = self.stallBind3;
	self notify("stallBind3End");
	wait 0.05;
	if (self.stallBind3 == "off") self iPrintln("Stall 3 Bind: ^1OFF");
	else { self thread stallBind3Monitor(); self iPrintln("Stall 3 Bind: ^3DPad " + self.stallBind3); }
}

stallBind1Monitor() { self endon("disconnect"); self endon("stallBind1End"); n = _dpadDirectionNotify(self.stallBind1); for(;;) { self waittill(n); if (isAlive(self)) self _launchBoltStallSlot(1); } }
stallBind2Monitor() { self endon("disconnect"); self endon("stallBind2End"); n = _dpadDirectionNotify(self.stallBind2); for(;;) { self waittill(n); if (isAlive(self)) self _launchBoltStallSlot(2); } }
stallBind3Monitor() { self endon("disconnect"); self endon("stallBind3End"); n = _dpadDirectionNotify(self.stallBind3); for(;;) { self waittill(n); if (isAlive(self)) self _launchBoltStallSlot(3); } }


// =====================================================================
// PROJECTILE REDIRECT
// =====================================================================
// Save a target point, toggle redirect on, then every grenade you
// throw (frag, semtex, throwing knife, c4) teleports to and lands at
// that exact point.

SaveProjectileTarget()
{
	self.pers["projTarget"] = self.origin;
	self iPrintln("^3Projectile target saved");
}

ClearProjectileTarget()
{
	self.pers["projTarget"] = undefined;
	self iPrintln("^3Projectile target cleared");
}

ProjectileRedirectToggle()
{
	if (!isDefined(self.projRedirectOn))
		self.projRedirectOn = false;

	self.projRedirectOn         = !self.projRedirectOn;
	self.pers["projRedirectOn"] = self.projRedirectOn;

	if (self.projRedirectOn)
	{
		if (!isDefined(self.pers["projTarget"]))
		{
			self iPrintln("^1Save a projectile target first");
			self.projRedirectOn         = false;
			self.pers["projRedirectOn"] = false;
			return;
		}
		self notify("projRedirectEnd");
		wait 0.05;
		self thread projectileRedirectMonitor();
		self iPrintln("Projectile Redirect: ^2ON");
	}
	else
	{
		self notify("projRedirectEnd");
		self iPrintln("Projectile Redirect: ^1OFF");
	}
}

projectileRedirectMonitor()
{
	self endon("disconnect");
	self endon("projRedirectEnd");

	for (;;)
	{
		// grenade_fire fires for thrown frags, semtex, throwing knife,
		// flashbangs, stuns, c4, claymores etc. The "weaponName"
		// parameter passed with the notify identifies which one.
		self waittill("grenade_fire", grenade, weaponName);

		if (!isDefined(grenade))
			continue;
		if (!isDefined(self.pers["projTarget"]))
			continue;

		// Teleport the projectile to the saved point and zero its
		// velocity so it doesn't continue traveling. For c4 / claymores
		// (which sit where placed), this is exactly what we want. For
		// thrown grenades, they'll drop straight down at the target
		// and detonate on their fuse timer.
		target = self.pers["projTarget"];
		self thread _placeGrenadeAtTarget(grenade, target);
	}
}

_placeGrenadeAtTarget(grenade, target)
{
	// Wait one frame so the engine fully spawns the grenade entity
	waitframe();

	if (!isDefined(grenade))
		return;

	// Move to target. For thrown grenades that have physics velocity,
	// we also need to zero out the velocity so they stay put.
	grenade.origin = target;

	// If the entity supports setVelocity (regular thrown grenades),
	// zero it. C4 and claymores don't have velocity but the call is
	// harmless on them.
	grenade setVelocity((0, 0, 0));
}


// =====================================================================
// CARE PACKAGE HELICOPTER
// =====================================================================
// Spawns an airdrop helicopter that hovers above the host, then a
// separate option drops the package on command — useful for crushing
// bots or ricocheting things off the falling package.
//
// Two options:
//   SpawnCareHeli   — spawns the heli, sets it to hover above host
//   DropCarePackage — fires drop_crate notify on the active heli

SpawnCareHeli()
{
	if (isDefined(self.careHeli) && isAlive(self.careHeli))
	{
		self iPrintln("^1Care heli already spawned (use Drop Care Package)");
		return;
	}

	// Same geometry pattern as SpawnBotHarrier — pathStart offset
	// horizontally so the forward angle is level, pathGoal directly
	// above host. 1200 = normal care package delivery altitude.
	hostPos  = self.origin;
	altitude = 1200;
	pathGoal  = (hostPos[0],       hostPos[1],       hostPos[2] + altitude);
	pathStart = (hostPos[0] - 800, hostPos[1] - 800, hostPos[2] + altitude);

	// heliSetup is the function _airdrop.gsc uses to spawn the
	// littlebird care-package helicopter. It returns a chopper entity
	// that listens for "drop_crate" notify to release the package.
	heli = self maps\mp\killstreaks\_airdrop::heliSetup(self, pathStart, pathGoal);

	if (!isDefined(heli))
	{
		self iPrintln("^1Failed to spawn care heli");
		return;
	}

	// Set dropType so the crate is a regular care package (not a
	// killstreak-specific drop like sentry/ac130/etc.)
	heli.dropType = "ammo";

	// Hover at the goal position
	heli setVehGoalPos(pathGoal, 1);

	self.careHeli = heli;
	self iPrintln("^2Care heli spawned (use Drop Care Package to release)");
}

DropCarePackage()
{
	if (!isDefined(self.careHeli) || !isAlive(self.careHeli))
	{
		self iPrintln("^1No care heli spawned (use Spawn Care Heli first)");
		return;
	}

	// Use the STOCK airdrop crate (createAirDropCrate) with the stock
	// physics flow (LinkTo heli → unlink → PhysicsLaunchServer). This
	// gets us real engine physics, real crush damage, and the proper
	// interactive crate model. Crucially, PhysicsLaunchServer is the
	// engine-level physics call that bypasses the missile-clip
	// catching issue our moveGravity hit.

	dropType  = "ammo";
	crateType = maps\mp\killstreaks\_airdrop::getCrateTypeForDropType(dropType);

	// Spawn the crate AT the heli's position (so it visually emerges
	// from under the heli)
	dropCrate = self maps\mp\killstreaks\_airdrop::createAirDropCrate(self, dropType, crateType, self.careHeli.origin);

	// Link it to the helicopter's tag_ground so it hangs underneath
	dropCrate LinkTo(self.careHeli, "tag_ground", (32, 0, 5), (0, 0, 0));
	dropCrate.angles = (0, 0, 0);
	dropCrate show();

	// Brief moment so it visually "leaves" the heli
	wait 0.1;

	// Unlink and apply real engine physics — falls naturally with
	// some random tumble angles. This is exactly what the stock
	// airdrop does at the moment of release.
	dropCrate Unlink();
	dropCrate PhysicsLaunchServer((0, 0, 0), (randomInt(5), randomInt(5), randomInt(5)));

	// Thread the standard physics-finished waiter so the crate
	// becomes usable when it lands
	dropCrate thread maps\mp\killstreaks\_airdrop::physicsWaiter(dropType, crateType);

	self iPrintln("^2Care package released");
}

_crateCleanup()
{
	self endon("death");
	wait 15;
	if (isDefined(self))
		self delete();
}


// =====================================================================
// PRE-MADE BOUNCE SPOTS (per map)
// =====================================================================
// Direct port of Akoya's Bounces.gsc. When a supported map loads,
// the pre-saved bounce coordinates for that map are placed. Stepping
// into one with downward velocity reverses your Z velocity (bounces
// you back up). 50-unit detection radius, 2.5s cooldown per player.

doMapBounces()
{
	self thread doKoyBounceVars();
	self thread koyBounceDetectVelocity();

	mapname = getDvar("mapname");
	if      (mapname == "mp_highrise")  self thread HighriseBounce();
	else if (mapname == "mp_terminal")  self thread TerminalBounce();
	else if (mapname == "mp_favela")    self thread FavelaBounce();
	else if (mapname == "mp_afghan")    self thread AfghanBounce();
	else if (mapname == "mp_quarry")    self thread QuarryBounce();
	else if (mapname == "mp_underpass") self thread UnderpassBounce();
	else if (mapname == "mp_subbase")   self thread SubbaseBounce();
	else if (mapname == "mp_rundown")   self thread RundownBounce();
	else if (mapname == "mp_derail")    self thread DerailBounce();
	else if (mapname == "mp_estate")    self thread EstateBounce();
	else if (mapname == "mp_boneyard")  self thread ScrapyardBounce();
	else if (mapname == "mp_checkpoint") self thread KarachiBounce();
	else if (mapname == "mp_complx")    self thread BailoutBounce();
	else if (mapname == "mp_crash")     self thread CrashBounce();
}

doKoyBounceVars()
{
	self.kvel    = 0;
	self.knewVel = 0;
	self.kCanBounce = true;
}

koyBounceDetectVelocity()
{
	self endon("disconnect");
	for (;;)
	{
		self.kvel    = self getVelocity();
		self.knewVel = (self.kvel[0], self.kvel[1], 0 - self.kvel[2]);
		wait 0.1;
	}
}

KoyBounce(bounceCoord)
{
	self thread KoyBounceThink(bounceCoord);
}

KoyBounceThink(bounceCoord)
{
	self endon("disconnect");
	for (;;)
	{
		foreach (player in level.players)
		{
			if (!isDefined(player.kCanBounce)) continue;
			if (distance(bounceCoord, player.origin) <= 50 && player.kCanBounce == true)
			{
				wait 0.1;
				player setVelocity(player.knewVel);
				player.kCanBounce = false;
				wait 2.5;
				player.kCanBounce = true;
			}
		}
		wait 0.1;
	}
}

// --- Per-map coordinate tables (exact copy from Bounces.gsc) ---

KarachiBounce()
{
	wait 1;
	KoyBounce((-100, 209, 198));      KoyBounce((-899, 171, 60));
	KoyBounce((-1346, 9, 46));        KoyBounce((-736, 1407, 65));
	KoyBounce((-740, 1438, 95));      KoyBounce((-761, 1249, 37));
	KoyBounce((1113, 1005, 69));      KoyBounce((1274, 530, 130));
	KoyBounce((-1194, -630, 192));    KoyBounce((-369, -1305, 61));
	KoyBounce((-42, -1030, 69));      KoyBounce((17, -1072, 69));
	KoyBounce((52, 307, 156));        KoyBounce((124, -368, 137));
	KoyBounce((176, -2670, 44));      KoyBounce((2230, -486, 114));
	KoyBounce((-1321, 17, 46));       KoyBounce((-783, 1244, 36));
	KoyBounce((343, 663, 160));       KoyBounce((-909, 921, 166));
	KoyBounce((-535, 262, 193));      KoyBounce((-767, 1517, 154));
	KoyBounce((-273, -378, 98));      KoyBounce((-112, -87, 110));
	KoyBounce((-520, 7, 316));        KoyBounce((-925, 1068, 178));
	KoyBounce((-385, 2513, 110));     KoyBounce((-767, 672, 81));
}

HighriseBounce()
{
	wait 1;
	KoyBounce((-2598, 7304, 3015));   KoyBounce((-647, 6942, 2747));
	KoyBounce((-1223, 8182, 2885));   KoyBounce((-1908, 6899, 2835));
	KoyBounce((-2426, 6111, 2863));   KoyBounce((-531, 6556, 2895));
	KoyBounce((-920, 5870, 2854));    KoyBounce((-2235, 6895, 2772));
	KoyBounce((-1655, 6841, 2808));   KoyBounce((-1853, 6127, 2860));
	KoyBounce((-1859, 6261, 2878));   KoyBounce((-1919, 5925, 2878));
	KoyBounce((-1490, 6505, 2878));   KoyBounce((-1610, 6505, 2879));
	KoyBounce((-2352, 6052, 2928));   KoyBounce((-1414.03, 6503.57, 2861.7));
	KoyBounce((-1412.09, 65000.15, 2862.1));
}

TerminalBounce()
{
	wait 1;
	KoyBounce((1542, 3692, 90));      KoyBounce((1546, 3658, 105));
	KoyBounce((970, 4128, 123));      KoyBounce((1262, 4694, 106));
	KoyBounce((1070, 2749, 56));      KoyBounce((1054, 3053, 162));
	KoyBounce((2122, 3858, 100));     KoyBounce((2374, 4277, 157));
	KoyBounce((567, 4297, 253));      KoyBounce((1279, 4237, 140));
	KoyBounce((1070, 2750, 97));      KoyBounce((223, 4457, 176));
}

FavelaBounce()
{
	wait 1;
	KoyBounce((-1101, 43, 72));       KoyBounce((-1174, 580, 91));
	KoyBounce((-904, 639, 63));       KoyBounce((-161, 7, 90));
	KoyBounce((413, -133, 90));       KoyBounce((412, 9, 90));
	KoyBounce((255, -1195, 29));      KoyBounce((1204, 1448, 252));
	KoyBounce((-902, 666, 70));       KoyBounce((-1193, 528, 70));
	KoyBounce((48, -720, 184));       KoyBounce((-248.428, 893.659, 283.598));
	KoyBounce((372, 602, 129));       KoyBounce((-1110, 32, 45));
	KoyBounce((-1174, 573, 53));      KoyBounce((-918, 640, 59));
	KoyBounce((-140, -43, 86));       KoyBounce((-140, -150, 88));
	KoyBounce((396, -123, 85));       KoyBounce((396, 17, 87));
	KoyBounce((249, -1179, 23));      KoyBounce((1170, 1428, 223));
	KoyBounce((-1096, 64, 105));      KoyBounce((-1177, 556, 105));
	KoyBounce((-918, 635, 105));      KoyBounce((-163, 22, 65));
	KoyBounce((426, -150, 65));       KoyBounce((426, 24, 65));
	KoyBounce((259, -1209, 92));      KoyBounce((1170, 1460, 270));
	KoyBounce((-630, -911, 125));     KoyBounce((-795, 1160, 150));
	KoyBounce((-1123, 1726, 280));    KoyBounce((236, 2668, 375));
	KoyBounce((941, -584, 291));      KoyBounce((965, -604, 289));
	KoyBounce((1170, 1428, 223));
}

AfghanBounce()
{
	wait 1;
	KoyBounce((1285, 1042, 96));      KoyBounce((143, 198, 63));
	KoyBounce((918, 1322, 184));      KoyBounce((1488, 1843, 98));
	KoyBounce((1934, 2578, 85));      KoyBounce((-512, 2069, 96));
	KoyBounce((-1231, 1813, 123));    KoyBounce((1275, 1045, 200));
	KoyBounce((903, 1367, 260));      KoyBounce((1477, 1841, 185));
	KoyBounce((1898, 1760, 215));     KoyBounce((2166, 678, 150));
	KoyBounce((1921, 2571, 215));     KoyBounce((2140, 2665, 259));
	KoyBounce((-499, 2067, 155));     KoyBounce((-1232, 1781, 143));
	KoyBounce((2108, 894, 129));      KoyBounce((951, 1563, 546));
	KoyBounce((3480, 76, 154));       KoyBounce((1285, 1024, 150));
	KoyBounce((934, 1352, 196));      KoyBounce((1472, 1849, 121));
	KoyBounce((1891, 1757, 150));     KoyBounce((2166, 640, 90));
	KoyBounce((1882, 1760, 40));      KoyBounce((1914, 2361, 382));
	KoyBounce((2117, 2317, 55));      KoyBounce((983, 1288, 197));
	KoyBounce((1461, 49, 34));        KoyBounce((2165, 1526, 91));
}

QuarryBounce()
{
	wait 1;
	KoyBounce((-3412, -557, -132));   KoyBounce((-3632, -434, -44));
	KoyBounce((-5558, -175, -75));    KoyBounce((-5596, 81, -67));
	KoyBounce((-5308, 228, -54));     KoyBounce((-4358, 929, -250));
	KoyBounce((-3039, 2285, 87));     KoyBounce((-3683, 408, -65));
	KoyBounce((-3097, -89, -165));
}

UnderpassBounce()
{
	wait 1;
	KoyBounce((922, 230, 227));       KoyBounce((2291, 1992, 345));
	KoyBounce((771, 2061, 240));      KoyBounce((-290, 1255, 180));
	KoyBounce((-330, 2085, 140));     KoyBounce((2728, 1677, 365));
	KoyBounce((7, 727, 177));         KoyBounce((574, 560, 240));
	KoyBounce((755, 690, 327));
}

EstateBounce()
{
	wait 1;
	KoyBounce((-808, 101, 54));       KoyBounce((-1256, 482, -122));
	KoyBounce((-1438, 1033, -319));   KoyBounce((-1260, 1386, -431));
	KoyBounce((-613, 2693, -19));     KoyBounce((1839, 3851, 37));
	KoyBounce((645, 4098, 107));      KoyBounce((-2378, 833, -124));
	KoyBounce((-1038, 511, -146));
}

DerailBounce()
{
	wait 1;
	KoyBounce((-1321, -2495, 206));   KoyBounce((-591, -602, 113));
	KoyBounce((-860, 1774, 42));      KoyBounce((2005, 3717, 290));
	KoyBounce((1456, 2801, 270));
}

ScrapyardBounce()
{
	wait 1;
	KoyBounce((-359, 772, -32));      KoyBounce((536, 32, -66));
	KoyBounce((1015, 260, -95));      KoyBounce((-855, 233, -59));
	KoyBounce((-1006, 575, 90));      KoyBounce((-1062, 821, -121));
}

RundownBounce()
{
	wait 1;
	KoyBounce((761, -13, -69));       KoyBounce((783, -657, 89));
}

SubbaseBounce()
{
	wait 1;
	KoyBounce((-9, -732, 154));       KoyBounce((-626, -792, 200));
	KoyBounce((501, -680, 188));      KoyBounce((1193, 441, 122));
	KoyBounce((835, 600, 88));        KoyBounce((106, -130, 281));
	KoyBounce((103, -185, 281));      KoyBounce((835, -729, 158));
}

BailoutBounce()
{
	wait 1;
	KoyBounce((0, -3516, 694));       KoyBounce((-405, -3515, 692));
	KoyBounce((1710, -2367, 502));    KoyBounce((-23, -3520, 737));
	KoyBounce((-267, -2812, 758));    KoyBounce((1917, -2992, 691));
}

CrashBounce()
{
	wait 1;
	KoyBounce((448, -198, 174));      KoyBounce((1207, -1257, 106));
	KoyBounce((-322, -876, 147));     KoyBounce((-424, 1258, 283));
	KoyBounce((450, -185, 215));      KoyBounce((1186, -1252, 151));
	KoyBounce((-322, -878, 196));     KoyBounce((-427, 1244, 305));
	KoyBounce((1170, -662, 180));
}


// =====================================================================
// PRE-MADE ELEVATOR SPOTS (per map)
// =====================================================================
// Direct port of Akoya's Bounces.gsc elevator block. When a player
// walks within 20 units of an enter coordinate, they're linked to a
// script_origin that rises +5 units every 0.01s (= 500 u/s) until
// they're within 20 units of the exit coordinate, at which point
// they're teleported to exit and unlinked.

doMapElevators()
{
	wait 1;
	if (isDefined(level.players) && level.players.size > 0)
	{
		mapname = getDvar("mapname");
		if      (mapname == "mp_checkpoint") level thread KarachiEle();
		else if (mapname == "mp_nighshift")  level thread SkidrowEle();
		else if (mapname == "mp_favela")     level thread FavelaEle();
		else if (mapname == "mp_derail")     level thread DerailEle();
		else if (mapname == "mp_underpass")  level thread UnderpassEle();
		else if (mapname == "mp_highrise")   level thread HighriseEle();
		else if (mapname == "mp_subbase")    level thread SubbaseEle();
		else if (mapname == "mp_terminal")   level thread TerminalEle();
	}
}

CreateElevatorSpot(enter, exit)
{
	level thread ElevatorSpotThink(enter, exit);
}

// Per-elevator monitor. Instead of triggering on walk-into proximity
// (the old way), this now triggers on crouch→stand transition while
// the player is within radius. Much more controllable — you can walk
// past the spot without triggering it, then deliberately crouch and
// stand up to activate the lift.
ElevatorSpotThink(enter, exit)
{
	for (;;)
	{
		foreach (player in level.players)
		{
			if (!isAlive(player)) continue;
			if (distance(enter, player.origin) > 60) continue; // wider radius (60u) so crouch detect is easier
			if (player getStance() != "crouch")      continue;

			// Player is crouched within range — wait for them to stand
			// up. While waiting, if they leave the radius or die, drop
			// out and resume scanning.
			while (isAlive(player) && player getStance() == "crouch")
			{
				if (distance(enter, player.origin) > 60) break;
				wait 0.05;
			}

			if (!isAlive(player)) continue;
			if (distance(enter, player.origin) > 60) continue;

			// They stood up while still in range — trigger the lift
			player setOrigin(enter);
			player thread ElevatorSpotFloat(enter, exit);
			wait 5; // cooldown so it doesn't immediately re-trigger
		}
		wait 0.25;
	}
}

ElevatorSpotFloat(enter, exit)
{
	self endon("disconnect");
	self endon("death");

	// Exact Serpentine pattern — no setModel call.
	self.eleFloat = spawn("script_model", self.origin);
	self playerLinkTo(self.eleFloat);

	for (;;)
	{
		wait 0.01;
		if (distance(exit, self.origin) > 20)
		{
			elevate = self.origin + (0, 0, 5);
			self.eleFloat moveTo(elevate, 0.01);
		}
		else
		{
			self setOrigin(exit);
			self unlink();
			if (isDefined(self.eleFloat))
				self.eleFloat delete();
			return;
		}
	}
}

// --- Per-map elevator tables (Akoya's verbatim + Terminal added) ---

KarachiEle()
{
	if (isDefined(level.players) && level.players.size > 0)
	CreateElevatorSpot((-348.8, -2555.2, 88.125),    (-339.9, -2550.16, 1288.13));
}

SkidrowEle()
{
	if (isDefined(level.players) && level.players.size > 0)
	CreateElevatorSpot((-1636.6, -1670.39, 88.625),  (-1636.6, -1670.39, 567.12));
}

FavelaEle()
{
	if (isDefined(level.players) && level.players.size > 0)
	CreateElevatorSpot((-1690.6, 720.5, 118.1),      (-1690.6, 720.5, 900.13));
	CreateElevatorSpot((-1456.87, 358.2, 110.2),     (-1457.2, 367.1, 900.13));
}

DerailEle()
{
	if (isDefined(level.players) && level.players.size > 0)
	CreateElevatorSpot((2101.06, 3818.44, 325.125),  (2101.06, 3818.44, 1616.13));
}

UnderpassEle()
{
	if (isDefined(level.players) && level.players.size > 0)
	CreateElevatorSpot((2439.13, 1293.7, 448.125),   (2439.13, 1293.7, 2376.13));
	CreateElevatorSpot((3762.87, -74.5945, 400.125), (3762.87, -74.5945, 1440.13));
}

HighriseEle()
{
	if (isDefined(level.players) && level.players.size > 0)
	CreateElevatorSpot((27.9499, 6903.13, 3048.13),  (27.9499, 6903.13, 3604.15));
}

SubbaseEle()
{
	if (isDefined(level.players) && level.players.size > 0)
	CreateElevatorSpot((522.874, -908.667, 308.125), (522.874, -908.667, 1902.13));
	CreateElevatorSpot((-298.876, 393.68, 282.015),  (-298.876, 393.68, 921.125));
}

TerminalEle()
{
	if (isDefined(level.players) && level.players.size > 0)
	// 8 elevators built from the Map Spots TP coords
	CreateElevatorSpot((550, 4625, 92),              (550, 4625, 250));      // 1 → 2
	CreateElevatorSpot((550, 4625, 250),             (550, 4625, 92));       // 2 → 1
	CreateElevatorSpot((1285, 4753, 96),             (1285, 4753, 300));     // 3 → 5
	CreateElevatorSpot((2223, 4233, 48),             (2223, 4233, 280));     // 4 → guess up
	CreateElevatorSpot((1285, 4753, 300),            (1285, 4753, 96));      // 5 → 3
	CreateElevatorSpot((1195.26, 4799, 233.167),     (1195.26, 4799, 450));  // 6 → guess up
	CreateElevatorSpot((-187.461, 5543, 224.125),    (-187.53, 5535, 369.163)); // 7 → 8
	CreateElevatorSpot((-187.53, 5535, 369.163),     (-187.461, 5543, 224.125)); // 8 → 7
}


// =====================================================================
// MAP SPOTS — TP locations per map
// =====================================================================
// Direct port of Akoya's elevatorbinds.gsc terminalele/highriseele/etc.
// functions. Each option teleports you to a known spot on the current
// map. The menu auto-shows only the spots for the map you're on.
//
// Coords copied verbatim from Akoya's reference.

TPSpot(coord)
{
	self setOrigin(coord);
	self iPrintln("^5Teleported");
}

// --- Terminal (8 spots) ---
TerminalSpot1() { self TPSpot((550, 4625, 92)); }
TerminalSpot2() { self TPSpot((550, 4625, 250)); }
TerminalSpot3() { self TPSpot((1285, 4753, 96)); }
TerminalSpot4() { self TPSpot((2223, 4233, 48)); }
TerminalSpot5() { self TPSpot((1285, 4753, 300)); }
TerminalSpot6() { self TPSpot((1195.26, 4799, 233.167)); }
TerminalSpot7() { self TPSpot((-187.461, 5543, 224.125)); }
TerminalSpot8() { self TPSpot((-187.53, 5535, 369.163)); }

// --- Highrise (1 spot) ---
HighriseSpot1() { self TPSpot((17, 6903, 3048)); }

// --- Derail (2 spots) ---
DerailSpot1() { self TPSpot((2112, 3812, 325)); }
DerailSpot2() { self TPSpot((-1963, -1538, 95)); }

// --- Karachi / Checkpoint (3 spots) ---
KarachiSpot1() { self TPSpot((242, 1871, 118)); }
KarachiSpot2() { self TPSpot((-1487, 587, 178)); }
KarachiSpot3() { self TPSpot((-1535, -557, 53)); }

// --- Quarry (1 spot) ---
QuarrySpot1() { self TPSpot((-4025, -167, -115)); }

// --- Storm (1 spot) ---
StormSpot1() { self TPSpot((1277, 1361, 56)); }

// --- Crash (1 spot) ---
CrashSpot1() { self TPSpot((1184.26, 1341, 203.011)); }

// --- Favela (1 spot) ---
FavelaSpot1() { self TPSpot((-1693.65, 727, 108.125)); }

// --- Afghan (1 spot) ---
AfghanSpot1() { self TPSpot((2391, -141.758, 180.207)); }

// --- Subbase (2 spots) ---
SubbaseSpot1() { self TPSpot((521, -909.306, 308.159)); }
SubbaseSpot2() { self TPSpot((-297, 434.506, 281.897)); }

// --- Invasion (2 spots) ---
InvasionSpot1() { self TPSpot((-3001, -1129.37, 336.812)); }
InvasionSpot2() { self TPSpot((-3359, -1202.66, 335.159)); }

// --- Trailer Park (1 spot) ---
TrailerparkSpot1() { self TPSpot((1441, 277.048, -0.608121)); }

// --- Salvage / Compact (2 spots) ---
SalvageSpot1() { self TPSpot((2403.55, 2273, 76.1124)); }
SalvageSpot2() { self TPSpot((1634.45, 1137, 44.1668)); }


// =====================================================================
// MAP SPOTS — submenu auto-builder
// =====================================================================
// Called when the user opens "Map Spots" — rebuilds the submenu
// dynamically with only the spots for the current map.

BuildMapSpotsMenu()
{
	mapname = getDvar("mapname");

	// Clear the existing submenu options so the auto-rebuild works
	// when the map changes between matches
	self.Mag["Map Spots"]  = [];
	self.Text["Map Spots"] = [];
	self.Func["Map Spots"] = [];
	self.Desc["Map Spots"] = [];
	self.Args["Map Spots"] = [];

	// Custom Bounce moved to Movement menu
	if (mapname == "mp_terminal")
	{
		self AddOption("Map Spots", 0, "Terminal Spot 1", ::TerminalSpot1, "(550, 4625, 92)");
		self AddOption("Map Spots", 1, "Terminal Spot 2", ::TerminalSpot2, "(550, 4625, 250)");
		self AddOption("Map Spots", 2, "Terminal Spot 3", ::TerminalSpot3, "(1285, 4753, 96)");
		self AddOption("Map Spots", 3, "Terminal Spot 4", ::TerminalSpot4, "(2223, 4233, 48)");
		self AddOption("Map Spots", 4, "Terminal Spot 5", ::TerminalSpot5, "(1285, 4753, 300)");
		self AddOption("Map Spots", 5, "Terminal Spot 6", ::TerminalSpot6, "(1195, 4799, 233)");
		self AddOption("Map Spots", 6, "Terminal Spot 7", ::TerminalSpot7, "(-187, 5543, 224)");
		self AddOption("Map Spots", 7, "Terminal Spot 8", ::TerminalSpot8, "(-187, 5535, 369)");
	}
	else if (mapname == "mp_highrise")
	{
		self AddOption("Map Spots", 0, "Highrise Spot 1", ::HighriseSpot1, "(17, 6903, 3048)");
	}
	else if (mapname == "mp_derail")
	{
		self AddOption("Map Spots", 0, "Derail Spot 1", ::DerailSpot1, "(2112, 3812, 325)");
		self AddOption("Map Spots", 1, "Derail Spot 2", ::DerailSpot2, "(-1963, -1538, 95)");
	}
	else if (mapname == "mp_checkpoint")
	{
		self AddOption("Map Spots", 0, "Karachi Spot 1", ::KarachiSpot1, "(242, 1871, 118)");
		self AddOption("Map Spots", 1, "Karachi Spot 2", ::KarachiSpot2, "(-1487, 587, 178)");
		self AddOption("Map Spots", 2, "Karachi Spot 3", ::KarachiSpot3, "(-1535, -557, 53)");
	}
	else if (mapname == "mp_quarry")
	{
		self AddOption("Map Spots", 0, "Quarry Spot 1", ::QuarrySpot1, "(-4025, -167, -115)");
	}
	else if (mapname == "mp_storm")
	{
		self AddOption("Map Spots", 0, "Storm Spot 1", ::StormSpot1, "(1277, 1361, 56)");
	}
	else if (mapname == "mp_crash")
	{
		self AddOption("Map Spots", 0, "Crash Spot 1", ::CrashSpot1, "(1184, 1341, 203)");
	}
	else if (mapname == "mp_favela")
	{
		self AddOption("Map Spots", 0, "Favela Spot 1", ::FavelaSpot1, "(-1694, 727, 108)");
	}
	else if (mapname == "mp_afghan")
	{
		self AddOption("Map Spots", 0, "Afghan Spot 1", ::AfghanSpot1, "(2391, -142, 180)");
	}
	else if (mapname == "mp_subbase")
	{
		self AddOption("Map Spots", 0, "Subbase Spot 1", ::SubbaseSpot1, "(521, -909, 308)");
		self AddOption("Map Spots", 1, "Subbase Spot 2", ::SubbaseSpot2, "(-297, 434, 282)");
	}
	else if (mapname == "mp_invasion")
	{
		self AddOption("Map Spots", 0, "Invasion Spot 1", ::InvasionSpot1, "(-3001, -1129, 337)");
		self AddOption("Map Spots", 1, "Invasion Spot 2", ::InvasionSpot2, "(-3359, -1203, 335)");
	}
	else if (mapname == "mp_trailerpark")
	{
		self AddOption("Map Spots", 0, "Trailer Park Spot 1", ::TrailerparkSpot1, "(1441, 277, 0)");
	}
	else if (mapname == "mp_compact")
	{
		self AddOption("Map Spots", 0, "Salvage Spot 1", ::SalvageSpot1, "(2404, 2273, 76)");
		self AddOption("Map Spots", 1, "Salvage Spot 2", ::SalvageSpot2, "(1634, 1137, 44)");
	}
	else
	{
		self AddOption("Map Spots", 0, "No spots saved for " + mapname, ::placeholder, "This map has no saved TP spots");
	}
}

// Custom submenu opener — rebuilds the menu options based on current
// map before calling the standard NewMenu function.
OpenMapSpotsMenu()
{
	self BuildMapSpotsMenu();
	self thread NewMenu("Map Spots");
}


// =====================================================================
// SMOOTH (anti-desync animation cleanup)
// =====================================================================
// Used during high sv_padPackets scripts — fires a brief packet
// spike + unlink/weapon-toggle to smooth out the animation desync
// that happens when running cool glitches at high padpackets.
// Direct port of Serpentine's cfgsmooth.

DoSmooth()
{
	self endon("disconnect");
	self endon("death");

	// Detect if we're currently in a bolt-style linked movement.
	// If so, skip the unlink calls (which would tear down the rail
	// link and pop the player off the bolt path). The weapon cycle
	// + padpackets reset still happens.
	boltActive = false;
	if (isDefined(self.boltPathRunning)  && self.boltPathRunning)  boltActive = true;
	if (isDefined(self.lungeBoltRunning) && self.lungeBoltRunning) boltActive = true;

	setDvar("sv_padPackets", 4000);
	waitframe();

	if (!boltActive)
		self Unlink();
	self disableWeapons();
	waitframe();
	self enableWeapons();
	waitframe();
	if (!boltActive)
		self Unlink();

	setDvar("sv_padPackets", 0);
}


// =====================================================================
// LAG PRESETS — instant padPackets change
// =====================================================================
// +lag5k, +lag11k, +lag15k — instantly set sv_padPackets to the
// preset value. No spike, no cycle, no waits. Use these in scripted
// shots when you need the padPackets state to change between frames
// without the smooth function's ~50ms delay.

DoLag(targetPadPackets)
{
	self endon("disconnect");
	self endon("death");

	setDvar("sv_padPackets", targetPadPackets);
	// Wait one server frame so the dvar is guaranteed applied
	// before this function returns. Without this, a rapid follow-up
	// cfg command (like +do_glitch) can fire BEFORE the engine
	// commits the new padPackets — causing intermittent failures
	// where the glitch reads the OLD padpackets value.
	waitframe();
}

DoLag5k()  { self DoLag(5000); }
DoLag11k() { self DoLag(11000); }
DoLag15k() { self DoLag(15000); }


// =====================================================================
// MODEL CHANGER
// =====================================================================
// Swaps the player's character model to one of the class archetypes.
// Uses the stock game[team + "_model"] map populated by every
// MW2 gametype, so it works on every map automatically (the
// model definition for each team comes from the map's mptype_ files).

_setPlayerModel(modelKey)
{
	if (!isDefined(self.team))
		return;
	if (!isDefined(game[self.team + "_model"]))
		return;
	if (!isDefined(game[self.team + "_model"][modelKey]))
	{
		self iPrintln("^1Model " + modelKey + " not available on this map");
		return;
	}
	self.pers["hands"] = modelKey;
	self detachAll();
	self [[game[self.team + "_model"][modelKey]]]();
	self iPrintln("^3Model: " + modelKey);
}

SetModelGhillie()  { self _setPlayerModel("GHILLIE"); }
SetModelSniper()   { self _setPlayerModel("SNIPER"); }
SetModelAssault()  { self _setPlayerModel("ASSAULT"); }
SetModelSMG()      { self _setPlayerModel("SMG"); }
SetModelLMG()      { self _setPlayerModel("LMG"); }
SetModelShotgun()  { self _setPlayerModel("SHOTGUN"); }
SetModelRiot()     { self _setPlayerModel("RIOT"); }
SetModelAirport()  { self _setPlayerModel("AIRPORT"); }


// =====================================================================
// GAME SPEED — Normal / Half, killcam-aware
// =====================================================================
// Half-speed mode sets timescale 0.5 but auto-restores to 1.0 when
// a killcam starts (so the killcam plays at normal speed).

GameSpeedNormal()
{
	level.yerrHalfSpeedActive = false;
	setDvar("timescale", 1.0);
	self notify("yerrHalfSpeedEnd");
	self iPrintln("Game Speed: ^2Normal");
}

GameSpeedHalf()
{
	level.yerrHalfSpeedActive = true;
	setDvar("timescale", 0.5);

	// Start the killcam watcher so timescale resets when a killcam
	// fires. The watcher endon's our notify so toggling off cleanly
	// kills it.
	self notify("yerrHalfSpeedEnd");
	wait 0.05;
	self thread halfSpeedKillcamWatcher();

	self iPrintln("Game Speed: ^3Half");
}

halfSpeedKillcamWatcher()
{
	self endon("disconnect");
	self endon("yerrHalfSpeedEnd");

	for (;;)
	{
		// begin_killcam fires when the killcam starts playing
		self waittill("begin_killcam");

		setDvar("timescale", 1.0);

		// Wait for the killcam to finish (player respawns / round end)
		self waittill_any("spawned_player", "death", "game_ended", "round_end_finished");

		// Restore half speed if user still has it enabled
		if (isDefined(level.yerrHalfSpeedActive) && level.yerrHalfSpeedActive)
			setDvar("timescale", 0.5);
	}
}


// =====================================================================
// GRAVITY TOGGLE — cycle 800 → 700 → 600 → 500 → 400 → 300 → 200 → 100
// =====================================================================
// No moon/0g — only useful trickshot gravity values.

GravityCycle()
{
	current = 800;
	if (isDefined(self.pers["gravity"])) current = self.pers["gravity"];

	if      (current == 800) next = 700;
	else if (current == 700) next = 600;
	else if (current == 600) next = 500;
	else if (current == 500) next = 400;
	else if (current == 400) next = 300;
	else if (current == 300) next = 200;
	else if (current == 200) next = 100;
	else                     next = 800; // wraps from 100 back to 800

	self.pers["gravity"] = next;
	setDvar("g_gravity", next);

	self iPrintln("Gravity: ^3" + next);
}


// =====================================================================
// VIEWHANDS — full set (28 variants from compiled mod.ff)
// =====================================================================
// Switch the first-person hand model independent of the body model.
// Pure setViewmodel call — no mesh/material chain to maintain.

_setViewhands(handsModel, displayName)
{
	self setViewmodel(handsModel);
	// Persist across rounds/class changes
	self.pers["viewhandsModel"]   = handsModel;
	self.pers["viewhandsDisplay"] = displayName;

	// Install the ghillie hook so future team-model calls apply our viewhands
	installGhillieHook();

	self iPrintln("^3Viewhands: " + displayName);
}

// Restore default viewhands (clears the override).
_clearViewhands()
{
	self.pers["viewhandsModel"]   = undefined;
	self.pers["viewhandsDisplay"] = undefined;
	uninstallGhillieHook();
	self iPrintln("^3Viewhands: ^7Default (Ghillie)");
}

// Wraps the original ghillie function pointer. When the game calls
// [[ game[team+"_model"]["GHILLIE"] ]]() we run the original (so perks,
// body model, precache all still fire), then apply the player's saved
// viewhands on top.
ghillieWrapper()
{
	// Call the original ghillie function to preserve all normal setup
	if (isDefined(game["allies_model"]["GHILLIE_original"]))
		self [[ game["allies_model"]["GHILLIE_original"] ]]();

	// Apply our saved viewhands on top
	if (isDefined(self.pers["viewhandsModel"]))
		self setViewmodel(self.pers["viewhandsModel"]);
}

ghillieWrapperAxis()
{
	if (isDefined(game["axis_model"]["GHILLIE_original"]))
		self [[ game["axis_model"]["GHILLIE_original"] ]]();

	if (isDefined(self.pers["viewhandsModel"]))
		self setViewmodel(self.pers["viewhandsModel"]);
}

// Store the original ghillie pointers and replace them with our wrappers.
// Idempotent — safe to call every viewhand pick.
installGhillieHook()
{
	if (!isDefined(game["allies_model"]) || !isDefined(game["allies_model"]["GHILLIE"]))
		return;
	// Re-check every call whether the GHILLIE slot currently points at
	// our wrapper. Round transitions wipe game[] and re-populate GHILLIE
	// with the vanilla function pointer, but our stale GHILLIE_original
	// entry can survive if it lives on a different sub-key. So we compare
	// pointers instead of trusting GHILLIE_original's existence.
	if (game["allies_model"]["GHILLIE"] != ::ghillieWrapper)
	{
		game["allies_model"]["GHILLIE_original"] = game["allies_model"]["GHILLIE"];
		game["allies_model"]["GHILLIE"]          = ::ghillieWrapper;
	}
	if (isDefined(game["axis_model"]) && isDefined(game["axis_model"]["GHILLIE"]))
	{
		if (game["axis_model"]["GHILLIE"] != ::ghillieWrapperAxis)
		{
			game["axis_model"]["GHILLIE_original"] = game["axis_model"]["GHILLIE"];
			game["axis_model"]["GHILLIE"]          = ::ghillieWrapperAxis;
		}
	}
}

// Restore original ghillie pointers.
uninstallGhillieHook()
{
	if (isDefined(game["allies_model"]) && isDefined(game["allies_model"]["GHILLIE_original"]))
	{
		game["allies_model"]["GHILLIE"] = game["allies_model"]["GHILLIE_original"];
		game["allies_model"]["GHILLIE_original"] = undefined;
	}
	if (isDefined(game["axis_model"]) && isDefined(game["axis_model"]["GHILLIE_original"]))
	{
		game["axis_model"]["GHILLIE"] = game["axis_model"]["GHILLIE_original"];
		game["axis_model"]["GHILLIE_original"] = undefined;
	}
}

// Restore saved viewhands on spawn (call from spawnfuncs)
// On spawn/round-start: reinstall the ghillie hook (game dict may have
// been reset by round transition) and apply viewhands directly as a
// fallback in case the hook didn't catch this spawn.
RestoreViewhands()
{
	self endon("disconnect");
	self endon("death");

	if (!isDefined(self.pers["viewhandsModel"]))
		return;

	// Make sure the hook is installed (survives level dict resets)
	installGhillieHook();

	// Small delay for class setup, then apply as a safety net
	wait 0.1;
	self setViewmodel(self.pers["viewhandsModel"]);
}

// Safety net watcher: with the ghillie hook installed the game's own
// team-model calls already re-apply our viewhands. This exists to
// catch class-change events AND round restarts (which wipe game[] and
// therefore our hook).
viewhandsWatcher()
{
	self endon("disconnect");

	self thread viewhandsWatch_classChange();
	self thread viewhandsWatch_spawn();
}

viewhandsWatch_classChange()
{
	self endon("disconnect");
	for (;;)
	{
		self waittill("menuresponse", menu, response);
		if (!isDefined(response) || !isSubStr(response, "class"))
			continue;
		if (!isDefined(self.pers["viewhandsModel"]))
			continue;

		wait 0.15;  // let class setup run
		self setViewmodel(self.pers["viewhandsModel"]);
	}
}

// Fires on every spawn — including round restart. Reinstalls the ghillie
// hook (game[] gets wiped on round transitions) and reapplies viewhands.
viewhandsWatch_spawn()
{
	self endon("disconnect");
	for (;;)
	{
		self waittill("spawned_player");
		if (!isDefined(self.pers["viewhandsModel"]))
			continue;

		installGhillieHook();
		wait 0.1;
		self setViewmodel(self.pers["viewhandsModel"]);
	}
}

// === Allies / Coalition ===
SetHandsUSMC()             { self _setViewhands("viewhands_usmc",                    "USMC"); }
SetHandsUSArmy()           { self _setViewhands("viewhands_us_army",                 "US Army"); }
SetHandsSniperUSArmy()     { self _setViewhands("viewhands_sniper_us_army",          "Sniper US Army"); }
SetHandsPlayerUSArmy()     { self _setViewhands("viewhands_player_us_army",          "Player US Army"); }
SetHandsMarineSniper()     { self _setViewhands("viewhands_marine_sniper",           "Marine Sniper"); }
SetHandsSasWoodland()      { self _setViewhands("viewhands_sas_woodland",            "SAS Woodland"); }
SetHandsTF141()            { self _setViewhands("viewhands_tf141",                   "TF141"); }
SetHandsPlayerTF141()      { self _setViewhands("viewhands_player_tf141",            "Player TF141"); }
SetHandsSniperTF141Des()   { self _setViewhands("viewhands_sniper_tf141_desert",     "TF141 Sniper Desert"); }
SetHandsSniperTF141For()   { self _setViewhands("viewhands_sniper_tf141_forest",     "TF141 Sniper Forest"); }
SetHandsSniperTF141Arc()   { self _setViewhands("viewhands_sniper_tf141_arctic",     "TF141 Sniper Arctic"); }
SetHandsUDT()              { self _setViewhands("viewhands_udt",                     "UDT (Navy SEALs)"); }
SetHandsSniperUDT()        { self _setViewhands("viewhands_sniper_udt",              "Sniper UDT"); }
SetHandsBlackKit()         { self _setViewhands("viewhands_black_kit",               "Black Kit"); }

// === OpFor ===
SetHandsOpForce()          { self _setViewhands("viewhands_op_force",                "OpForce"); }
SetHandsSniperOpArab()     { self _setViewhands("viewhands_sniper_op_arab",          "Sniper OpFor Arab"); }
SetHandsSniperOpAirborne() { self _setViewhands("viewhands_sniper_op_airborne",      "Sniper OpFor Airborne"); }
SetHandsSniperOpArc()      { self _setViewhands("viewhands_sniper_op_arctic",        "Sniper OpFor Arctic"); }
SetHandsArcticOp()         { self _setViewhands("viewhands_arctic_opforce",          "Arctic OpFor"); }
SetHandsDesertOp()         { self _setViewhands("viewhands_desert_opfor",            "Desert OpFor"); }
SetHandsRussianAirborne()  { self _setViewhands("viewhands_russian_airborne",        "Russian Airborne"); }
SetHandsMilitia()          { self _setViewhands("viewhands_militia",                 "Militia"); }

// === Ghillies / Arctic / Misc ===
SetHandsGhillieDesert()    { self _setViewhands("viewhands_ghillie_desert",          "Ghillie Desert"); }
SetHandsGhillieForest()    { self _setViewhands("viewhands_ghillie_forest",          "Ghillie Forest"); }
SetHandsGhillieUrb()       { self _setViewhands("viewhands_ghillie_urban",           "Ghillie Urban"); }
SetHandsGhillieArctic()    { self _setViewhands("viewhands_ghillie_arctic",          "Ghillie Arctic"); }
SetHandsArctic()           { self _setViewhands("viewhands_arctic",                  "Arctic"); }
SetHandsArcticWindCoop()   { self _setViewhands("viewhands_player_arctic_wind_coop", "Arctic Wind (Coop)"); }
SetHandsBaseViewhands()    { self _setViewhands("viewmodel_base_viewhands",          "Base Viewhands (default)"); }


// =====================================================================
// NAC MOD BIND
// =====================================================================
NacModBindToggle()
{
	current = "off";
	if (isDefined(self.nacModBind))
		current = self.nacModBind;

	self.nacModBind         = _cycleDpad(current);
	self.pers["nacModBind"] = self.nacModBind;

	self notify("nacModBindEnd");
	wait 0.05;

	if (self.nacModBind == "off")
		self iPrintln("NAC Mod Bind: ^1OFF");
	else
	{
		self thread nacModBindMonitor();
		self iPrintln("NAC Mod Bind: ^3DPad " + self.nacModBind);
	}
}

nacModBindMonitor()
{
	self endon("disconnect");
	self endon("nacModBindEnd");

	notifyName = _dpadDirectionNotify(self.nacModBind);

	for (;;)
	{
		self waittill(notifyName);
		if (isAlive(self))
			self thread doNacMod();
	}
}




// =====================================================================
// CUSTOM BOUNCE — two-point ballistic launch
// =====================================================================
// Save a start point (trigger) and an end point (destination). Walking
// onto the start point launches you with a natural ballistic arc that
// lands at the end point. Same math as the boltstall ladder return.

SetCustomBounceStart()
{
	self.customBounceStart = self.origin;
	// Persist across rounds
	self.pers["customBounceStart"] = self.origin;

	self notify("customBounceEnd");
	wait 0.05;
	if (isDefined(self.customBounceStart) && isDefined(self.customBounceEnd))
		self thread customBounceMonitor();

	self iPrintln("^2Custom Bounce START saved");
}

SetCustomBounceEnd()
{
	self.customBounceEnd = self.origin;
	// Persist across rounds
	self.pers["customBounceEnd"] = self.origin;

	self notify("customBounceEnd");
	wait 0.05;
	if (isDefined(self.customBounceStart) && isDefined(self.customBounceEnd))
		self thread customBounceMonitor();

	self iPrintln("^2Custom Bounce END saved");
}

ClearCustomBounce()
{
	self notify("customBounceEnd");
	self.customBounceStart = undefined;
	self.customBounceEnd   = undefined;
	self.pers["customBounceStart"] = undefined;
	self.pers["customBounceEnd"]   = undefined;
	self iPrintln("^1Custom Bounce cleared");
}

// Restore custom bounce points from persistent storage on spawn.
// Called from spawnfuncs().
RestoreCustomBounce()
{
	restored = false;
	if (isDefined(self.pers["customBounceStart"]))
	{
		self.customBounceStart = self.pers["customBounceStart"];
		restored = true;
	}
	if (isDefined(self.pers["customBounceEnd"]))
	{
		self.customBounceEnd = self.pers["customBounceEnd"];
		restored = true;
	}
	if (restored && isDefined(self.customBounceStart) && isDefined(self.customBounceEnd))
	{
		self notify("customBounceEnd");
		wait 0.05;
		self thread customBounceMonitor();
	}
}

_launchCustomBounce()
{
	if (!isDefined(self.customBounceEnd))
		return;

	target = self.customBounceEnd;
	start  = self.origin;

	dx = target[0] - start[0];
	dy = target[1] - start[1];
	dz = target[2] - start[2];

	horizDist = sqrt(dx*dx + dy*dy);
	if (horizDist < 1)
		return;

	flightTime = 0.5 + (horizDist / 2000);
	if (flightTime > 1.2) flightTime = 1.2;

	gravity = 800;
	if (isDefined(self.pers["gravity"]))
		gravity = self.pers["gravity"];

	vx = dx / flightTime;
	vy = dy / flightTime;
	vz = (dz + 0.5 * gravity * flightTime * flightTime) / flightTime;

	self setVelocity((vx, vy, vz));
}

customBounceMonitor()
{
	self endon("disconnect");
	self endon("customBounceEnd");

	if (!isDefined(self.customCanBounce))
		self.customCanBounce = true;

	for (;;)
	{
		waitframe();

		if (!isAlive(self))                       continue;
		if (!isDefined(self.customBounceStart))   continue;
		if (!isDefined(self.customBounceEnd))     continue;

		if (distance(self.origin, self.customBounceStart) < 60 && self.customCanBounce)
		{
			self _launchCustomBounce();
			self.customCanBounce = false;
			self thread _customBounceCooldown();
		}
	}
}

_customBounceCooldown()
{
	self endon("disconnect");
	self endon("customBounceEnd");
	wait 2.5;
	self.customCanBounce = true;
}


// =====================================================================
// DRAWFIRE — restored
// =====================================================================
// Triggers the visible first-draw animation. Engine still enforces the
// fire lockout during the raise — we can't bypass it from GSC.

// =====================================================================
// ILLUSION CANSWAP — port of foxis illusionCan1/illusion1
// =====================================================================
// Two rapid take/give cycles. The first starts a visible first-draw
// animation; the second completes a real canswap underneath, which
// means the engine doesn't keep the weapon in the draw-lockout state.
// You see the raise animation but can still fire normally during it.

DoDrawFire()
{
	self endon("disconnect");
	self endon("death");

	// First take/give — the "illusion" half. Starts the visible
	// first-draw animation but is interrupted before the engine
	// can fully commit to the draw-lockout state.
	weap1 = self getCurrentWeapon();
	if (!isDefined(weap1) || weap1 == "none")
		return;

	self takeWeapon(weap1);
	wait 0.01;
	self giveWeapon(weap1);
	wait 0.1;

	// Second take/give — the "real" half. Proper canswap that
	// preserves akimbo + ammo. This is what actually completes
	// underneath while the first-draw animation is still playing.
	akimbo = false;
	weap   = self getCurrentWeapon();
	if (!isDefined(weap) || weap == "none")
		return;

	if (isSubStr(weap, "akimbo"))
		akimbo = true;

	myClip  = self getWeaponAmmoClip(weap);
	myStock = self getWeaponAmmoStock(weap);

	camo = 0;
	if (isDefined(self.camo))
		camo = self.camo;

	self takeWeapon(weap);
	self giveWeapon(weap, 0, camo, akimbo);
	self switchToWeapon(weap);
	self setSpawnWeapon(weap);
	self setWeaponAmmoClip(weap, myClip);
	self setWeaponAmmoStock(weap, myStock);
}


// =====================================================================
// LUIGI LOCK — drawfire dpad bind
// =====================================================================

LuigiLockBindToggle()
{
	current = "off";
	if (isDefined(self.luigiLockBind))
		current = self.luigiLockBind;

	self.luigiLockBind         = _cycleDpad(current);
	self.pers["luigiLockBind"] = self.luigiLockBind;

	self notify("luigiLockBindEnd");
	wait 0.05;

	if (self.luigiLockBind == "off")
		self iPrintln("Luigi Lock: ^1OFF");
	else
	{
		self thread luigiLockBindMonitor();
		self iPrintln("Luigi Lock: ^3DPad " + self.luigiLockBind);
	}
}

luigiLockBindMonitor()
{
	self endon("disconnect");
	self endon("luigiLockBindEnd");

	notifyName = _dpadDirectionNotify(self.luigiLockBind);

	for (;;)
	{
		self waittill(notifyName);
		if (isAlive(self))
			self thread DoDrawFire();
	}
}


// =====================================================================
// CUSTOM WEAPON GIVES — bundled in mod.ff via Linker
// =====================================================================

_giveCustomWeapon(weap, akimbo, displayName)
{
	// Save the current weapon as a fallback
	original = self getCurrentWeapon();

	// Take whatever you're currently holding first
	if (isDefined(original) && original != "none")
		self takeWeapon(original);

	// Give the requested weapon
	if (akimbo)
		self giveWeapon(weap, 0, true);
	else
		self giveWeapon(weap);

	self switchToWeapon(weap);
	self setSpawnWeapon(weap);

	// Diagnostic — print what we actually ended up with
	after = self getCurrentWeapon();
	if (after == weap)
	{
		self iPrintln("^2Given: ^7" + displayName);
	}
	else
	{
		// Give failed — restore original so we're not stuck empty-handed
		if (isDefined(original) && original != "none")
		{
			self giveWeapon(original);
			self switchToWeapon(original);
			self setSpawnWeapon(original);
		}
		self iPrintln("^1Give failed ^7| ^3" + weap + "^7 not in mod.ff");
	}
}

SetIcePicker()
{
	self _giveCustomWeapon("ice_picker", false, "Ice Picker");
}

SetIcePickerAkimbo()
{
	self _giveCustomWeapon("ice_picker", true, "Ice Picker Akimbo");
}

SetIcePickerBigJump()
{
	self _giveCustomWeapon("ice_picker_bigjump", false, "Ice Picker (Big Jump)");
}

// Diagnostic — try every plausible variant and report which one (if any) works
TestIcePickerNames()
{
	original = self getCurrentWeapon();

	candidates = [];
	candidates[0] = "ice_picker";
	candidates[1] = "ice_picker_mp";
	candidates[2] = "ice_picker_sp";
	candidates[3] = "iw_icepicker_mp";
	candidates[4] = "iw_icepicker";
	candidates[5] = "weapon_ice_picker";
	candidates[6] = "icepicker_mp";
	candidates[7] = "icepicker";

	for (i = 0; i < candidates.size; i++)
	{
		name = candidates[i];

		if (isDefined(self getCurrentWeapon()) && self getCurrentWeapon() != "none")
			self takeWeapon(self getCurrentWeapon());

		self giveWeapon(name);
		self switchToWeapon(name);

		current = self getCurrentWeapon();
		if (current == name)
		{
			self iPrintln("^2FOUND: ^7" + name);
			self setSpawnWeapon(name);
			return;
		}
	}

	// Nothing worked — restore original
	self iPrintln("^1None of the variants loaded");
	if (isDefined(original) && original != "none")
	{
		self giveWeapon(original);
		self switchToWeapon(original);
		self setSpawnWeapon(original);
	}
}
