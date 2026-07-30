//		HOW DOES THIS WORK
//
// 1. Use "+saveBolt" to save a new position
// 2. Use "+delBolt" to delete the last saved position
// 3. Use "+startBolt" to start (who would've thought)
// 4. If you jump, you'll be detached from the bolt movement
// 5. Use the "boltTime" dvar to change the travel time. This is the TOTAL time to travel between every point. The lower the time, the faster you go. You can only use integer numbers.

#include common_scripts\utility;
#include maps\mp\_utility;

bolt()
{
	level thread onPlayerConnect();
}

onPlayerConnect()
{
	for(;;)
	{
		level waittill( "connected", player );

		player.bolt["poscount"] = 0;
		setDvarIfUninitialized( "boltTime", "Bolt movement travel time (in seconds)" );
		// ^ That makes the game show this desc as "default" value if you're wondering
		setDvar( "boltTime", 3 );

		player thread SaveBoltPos();
		player thread DeleteBoltPos();
		player thread BoltStart();
	}
}

SaveBoltPos()
{
	self endon("disconnect");
	self notifyOnPlayerCommand("boltSave", "+saveBolt");

	for (;;)
	{
		self waittill("boltSave");

		self.bolt["poscount"] += 1;
		self.bolt["origin"][self.bolt["poscount"]] = self GetOrigin();
		self.bolt["angles"][self.bolt["poscount"]] = self GetPlayerAngles();
		self IPrintLn("Position ^3#" + self.bolt["poscount"] + " ^7saved : " + self.origin );
	}
}

DeleteBoltPos()
{
	self endon("disconnect");
	self notifyOnPlayerCommand( "boltDel", "+delBolt" );

	for (;;)
	{
		self waittill("boltDel");

		if( self.bolt["poscount"] == 0 ) self IPrintLn("There's nothing to delete");
		else
		{
			self.bolt["origin"][self.bolt["poscount"]] = undefined;
			self.bolt["angles"][self.bolt["poscount"]] = undefined;
			self IPrintLn( "Position ^3#" + self.bolt["poscount"] + " ^7deleted" );
			self.bolt["poscount"] -= 1;
		}
	}
}

BoltStart()
{

}

WatchJumping(model)
{
	self endon("disconnect");
	self notifyOnplayerCommand( "detachBolt", "+gostand" );

	for(;;)
	{
		self waittill("detachBolt");
		self Unlink();
		self thread BoltStart();
		model delete();
	}
}