#include common_scripts\utility;
#include maps\mp\_utility;
#include maps\mp\gametypes\dd;
#include maps\mp\gametypes\_hud_util;
#include maps\mp\menu\menu_struct;
#include maps\mp\menu\menu_util;
#include maps\mp\menu\functions;

init()
{
	level thread createPerkMap();
	level thread onPlayerConnect();
	level thread maps\mp\gametypes\_clantag::init();
	precacheString(&"MP_CHALLENGE_COMPLETED");
   	precacheString(&"MPUI_SEARCH_AND_DESTROY_CLASSIC");
   	precacheShader("decode_characters");

	// Muzzle flash FX for Luigi Lock / DoDrawFire visual
	level._effect["yerr_muzzle_flash"] = loadFx("muzzleflashes/mp5_flash_view");
}

createPerkMap()
{
	level.perkMap = [];
	level.perkMap["specialty_bulletdamage"] = "specialty_stoppingpower";
	level.perkMap["specialty_quieter"] = "specialty_deadsilence";
	level.perkMap["specialty_localjammer"] = "specialty_scrambler";
	level.perkMap["specialty_fastreload"] = "specialty_sleightofhand";
	level.perkMap["specialty_pistoldeath"] = "specialty_laststand";
}

ch_getProgress( refString )
{
	return self getPlayerData( "challengeProgress", refString );
}

ch_getState( refString )
{
	return self getPlayerData( "challengeState", refString );
}

ch_setProgress( refString, value )
{
	self setPlayerData( "challengeProgress", refString, value );
}

ch_setState( refString, value )
{
	self setPlayerData( "challengeState", refString, value );
}

onPlayerConnect()
{
	for(;;)
	{
		level waittill( "connected", player );

		if ( !isDefined( player.pers["postGameChallenges"] ) )
		player.pers["postGameChallenges"] = 0;
		player thread onPlayerSpawned();
		player thread initMissionData();
		setDvarIfUninitialized("loadnorm", 1);
		setDvarIfUninitialized( "g_softlands", 0 );
		level.prematchPeriod = 15;
	}
}

onPlayerSpawned()
{
	self endon( "disconnect" );	
	for(;;)
	{
		self waittill("spawned_player");
		self thread initButtons();
		self thread tweakIconsSpeed();
		self thread ButtonMonitoring();
		self freezeControls(false);
		self.matchbonus = 567;
		self thread freezer();
		//self thread loaddatspotkneega();
		self thread domainstealth();
		level.gracePeriod = 15;
		self.MenuOpen = false;
		self thread _CloseMenu();
		self.InfoText Destroy();
		self.Toggle1 = false;
		self.Toggle2 = false;
		self.Softland = false;
		self.SoftlandKC = false;
		self.ThirdPerson = false;
		self.Godmode = false;
		self.FakeLag = "4 Bar";
		self.AimbotRange = "Strong";
		self.Aimbot = false;
		setDvar("gpad_use_hold_time", 0);
		setDvar ("g_gravity", "800");
		setDvar("jump_slowdownenable", 0);
		setDvar("ui_allow_teamchange", 0);
		setDvar("sv_enableBounces", 0);
		self.jkkycount = 1;
		self.MenuColorS = "Grey";
		self.MenuColor = (0.5, 0.5, 0.5);
		self thread BuildMenus();	
		self.MenuSize = 55 + 15*self.Mag["Main Menu"].size;
		self.PreviousFwd[self.CurrentMenu] = 0;
		self.OldOpt = 0;
		self thread softKillcam();
		self.SlideDirection = "North";
		self thread spawnfuncs();
		self thread SetHitmarkerWeapon();
		level.primaryProgressBarFontSize = 0.7;
		if(!isDefined(self.pers["infiniteSprintOma"]))
        self.pers["infiniteSprintOma"] = false; // On Spawn
	}
}

softland()
{
	setDvar( "bg_falldamagemaxheight", "300" );
	setDvar( "bg_falldamageminheight", "128" );
	if (getdvarint("g_softlands") == 1)
	{
		self.softlands = "ON";
	}
	else
	{	
		self.softlands = "OFF";
	}
}

resetFakeLag()
{
	self waittill("begin_killcam");
	setdvar ("sv_padPackets", "0" );
}

softKillcam()
{
	setDvar ("bg_fallDamageMaxHeight", "300");
	setDvar ("bg_fallDamageMinHeight", "128");
	self waittill("begin_killcam");
	if (getdvarint("g_softlands") == 1)
	{
	setDvar ("bg_fallDamageMaxHeight", "1");
	setDvar ("bg_fallDamageMinHeight", "1");
	}
}

initMissionData()
{
	keys = getArrayKeys( level.killstreakFuncs );	
	foreach ( key in keys )
	self.pers[key] = 0;
	self.pers["lastBulletKillTime"] = 0;
	self.pers["bulletStreak"] = 0;
	self.explosiveInfo = [];
}
playerDamaged( eInflictor, attacker, iDamage, sMeansOfDeath, sWeapon, sHitLoc )
{
}
playerKilled( eInflictor, attacker, iDamage, sMeansOfDeath, sWeapon, sPrimaryWeapon, sHitLoc, modifiers )
{
}
vehicleKilled( owner, vehicle, eInflictor, attacker, iDamage, sMeansOfDeath, sWeapon )
{
}
waitAndProcessPlayerKilledCallback( data )
{
}
playerAssist()
{
}
useHardpoint( hardpointType )
{
}
roundBegin()
{
}
roundEnd( winner )
{
}
lastManSD()
{
}
healthRegenerated()
{
	self.brinkOfDeathKillStreak = 0;
}
resetBrinkOfDeathKillStreakShortly()
{
}
playerSpawned()
{
	playerDied();
}
playerDied()
{
	self.brinkOfDeathKillStreak = 0;
	self.healthRegenerationStreak = 0;
	self.pers["MGStreak"] = 0;
}
processChallenge( baseName, progressInc, forceSetProgress )
{
}
giveRankXpAfterWait( baseName,missionStatus )
{
}
getMarksmanUnlockAttachment( baseName, index )
{
	return ( tableLookup( "mp/unlockTable.csv", 0, baseName, 4 + index ) );
}
getWeaponAttachment( weaponName, index )
{
	return ( tableLookup( "mp/statsTable.csv", 4, weaponName, 11 + index ) );
}
masteryChallengeProcess( baseName, progressInc )
{
}
updateChallenges()
{
}
challenge_targetVal( refString, tierId )
{
	value = tableLookup( "mp/allChallengesTable.csv", 0, refString, 6 + ((tierId-1)*2) );
	return int( value );
}
challenge_rewardVal( refString, tierId )
{
	value = tableLookup( "mp/allChallengesTable.csv", 0, refString, 7 + ((tierId-1)*2) );
	return int( value );
}
buildChallegeInfo()
{
	level.challengeInfo = [];
	tableName = "mp/allchallengesTable.csv";
	totalRewardXP = 0;
	refString = tableLookupByRow( tableName, 0, 0 );
	assertEx( isSubStr( refString, "ch_" ) || isSubStr( refString, "pr_" ), "Invalid challenge name: " + refString + " found in " + tableName );
	for ( index = 1; refString != ""; index++ )
	{
		assertEx( isSubStr( refString, "ch_" ) || isSubStr( refString, "pr_" ), "Invalid challenge name: " + refString + " found in " + tableName );
		level.challengeInfo[refString] = [];
		level.challengeInfo[refString]["targetval"] = [];
		level.challengeInfo[refString]["reward"] = [];
		for ( tierId = 1; tierId < 11; tierId++ )
		{
			targetVal = challenge_targetVal( refString, tierId );
			rewardVal = challenge_rewardVal( refString, tierId );
			if ( targetVal == 0 )
				break;
			level.challengeInfo[refString]["targetval"][tierId] = targetVal;
			level.challengeInfo[refString]["reward"][tierId] = rewardVal;
			totalRewardXP += rewardVal;
		}
		
		assert( isDefined( level.challengeInfo[refString]["targetval"][1] ) );
		refString = tableLookupByRow( tableName, index, 0 );
	}
	tierTable = tableLookupByRow( "mp/challengeTable.csv", 0, 4 );	
	for ( tierId = 1; tierTable != ""; tierId++ )
	{
		challengeRef = tableLookupByRow( tierTable, 0, 0 );
		for ( challengeId = 1; challengeRef != ""; challengeId++ )
		{
			requirement = tableLookup( tierTable, 0, challengeRef, 1 );
			if ( requirement != "" )
				level.challengeInfo[challengeRef]["requirement"] = requirement;
			challengeRef = tableLookupByRow( tierTable, challengeId, 0 );
		}
		tierTable = tableLookupByRow( "mp/challengeTable.csv", tierId, 4 );	
	}
}
genericChallenge( challengeType, value )
{
}
playerHasAmmo()
{
	primaryWeapons = self getWeaponsListPrimaries();
	foreach ( primary in primaryWeapons )
	{
		if ( self GetWeaponAmmoClip( primary ) )
			return true;
		altWeapon = weaponAltWeaponName( primary );
		if ( !isDefined( altWeapon ) || (altWeapon == "none") )
			continue;
		if ( self GetWeaponAmmoClip( altWeapon ) )
			return true;
	}
	return false;
}
