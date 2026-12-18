// Game rules: spawn points, inventory carried between levels, death messages,
// deathmatch limits, level exits and the intermission screen.

entity lastspawn; // last coop/deathmatch spot handed out, so spawns rotate

void() ExitIntermission;
float() Finale_EpisodeOfMap; // finale.qc
void(float episode) Finale_ShowEpisodeText; // finale.qc

/*
==============================================================================

PLAYER STARTS

==============================================================================
*/

// Spawn spots only mark a position and an angle, SelectSpawnPoint finds them by classname
void() info_player_start = {};
void() info_player_start2 = {}; // used on the start map once an episode has been finished
void() info_player_deathmatch = {};
void() info_player_coop = {};

/*QUAKED info_intermission (1 0.5 0.5) (-16 -16 -16) (16 16 16)
Camera for the level-end screen. "mangle" is pitch yaw roll.
*/
void() info_intermission =
{
	self.angles = self.mangle; // only the editor arrow, the view uses mangle
};

// True when a player (other than "ignore") stands close enough to be telefragged on this spot
float(entity spot, entity ignore) SpawnSpotOccupied =
{
	local entity head;

	head = findradius (spot.origin, 84);
	while (head)
	{
		if (head.classname == "player" && head != ignore && head.health > 0)
			return TRUE;
		head = head.chain;
	}
	return FALSE;
};

entity() SelectSpawnPoint =
{
	local entity spot, first;
	local float tries;

	if (coop)
	{
		// Coop players take the coop spots in turn, then fall back to the normal start
		spot = find (lastspawn, classname, "info_player_coop");
		if (!spot)
			spot = find (world, classname, "info_player_coop");
		if (spot)
		{
			lastspawn = spot;
			return spot;
		}
	}
	else if (deathmatch)
	{
		// Rotate through the deathmatch spots, skipping the ones somebody stands on
		first = find (lastspawn, classname, "info_player_deathmatch");
		if (!first)
			first = find (world, classname, "info_player_deathmatch");
		spot = first;
		tries = 0;
		while (spot && tries < 64)
		{
			if (!SpawnSpotOccupied (spot, self))
			{
				lastspawn = spot;
				return spot;
			}
			spot = find (spot, classname, "info_player_deathmatch");
			if (!spot)
				spot = find (world, classname, "info_player_deathmatch");
			if (spot == first)
				spot = world; // all spots are taken
			tries = tries + 1;
		}
		// Every spot is taken: use the next one anyway, the arrival telefrags the camper
		if (first)
		{
			lastspawn = first;
			return first;
		}
	}

	// Coming back to the start map with an episode done puts the player at the second start
	if (serverflags && mapname == "start")
	{
		spot = find (world, classname, "info_player_start2");
		if (spot)
			return spot;
	}

	spot = find (world, classname, "info_player_start");
	if (!spot)
		error ("PutClientInServer: no info_player_start on level");
	return spot;
};

/*
==============================================================================

LEVEL PARMS

parm1 items, parm2 health, parm3 armorvalue, parm4..parm7 shells/nails/rockets/cells,
parm8 weapon, parm9 armortype * 100. The engine stores them per client between levels.

==============================================================================
*/

// Inventory of a brand new player
void() SetNewParms =
{
	parm1 = IT_SHOTGUN | IT_AXE;
	parm2 = 100;
	parm3 = 0;
	parm4 = 25;
	parm5 = 0;
	parm6 = 0;
	parm7 = 0;
	parm8 = IT_SHOTGUN;
	parm9 = 0;
};

// Called by the engine for every client right before a level change
void() SetChangeParms =
{
	// A dead player starts the next level fresh
	if (self.health <= 0)
	{
		SetNewParms ();
		return;
	}

	// Keys open doors of one level only, powerups do not carry over
	self.items = self.items - (self.items & (IT_KEY1 | IT_KEY2 | IT_INVISIBILITY | IT_INVULNERABILITY | IT_SUIT | IT_QUAD));

	// Megahealth does not carry over, and a badly hurt player gets a fair start
	if (self.health > 100)
		self.health = 100;
	if (self.health < 50)
		self.health = 50;

	parm1 = self.items;
	parm2 = self.health;
	parm3 = self.armorvalue;
	parm4 = self.ammo_shells;
	parm5 = self.ammo_nails;
	parm6 = self.ammo_rockets;
	parm7 = self.ammo_cells;
	parm8 = self.weapon;
	parm9 = self.armortype * 100;
};

// Called from PutClientInServer to apply the parms the engine handed over
void() DecodeLevelParms =
{
	// The start map begins a new episode with the default inventory
	if (serverflags)
	{
		if (mapname == "start")
			SetNewParms ();
	}

	self.items = parm1;
	self.health = parm2;
	self.armorvalue = parm3;
	self.ammo_shells = parm4;
	self.ammo_nails = parm5;
	self.ammo_rockets = parm6;
	self.ammo_cells = parm7;
	self.weapon = parm8;
	self.armortype = parm9 * 0.01;
};

/*
==============================================================================

OBITUARIES

==============================================================================
*/

// Readable name of a monster for the death message, taken from its classname
string(entity m) Obituary_MonsterName =
{
	if (m.classname == "monster_army")
		return "a grunt";
	if (m.classname == "monster_dog")
		return "a dog";
	if (m.classname == "monster_ogre")
		return "an ogre";
	if (m.classname == "monster_knight")
		return "a knight";
	if (m.classname == "monster_hell_knight")
		return "a hell knight";
	if (m.classname == "monster_wizard")
		return "a wizard";
	if (m.classname == "monster_zombie")
		return "a zombie";
	if (m.classname == "monster_demon1")
		return "a demon";
	if (m.classname == "monster_shambler")
		return "a shambler";
	if (m.classname == "monster_enforcer")
		return "an enforcer";
	if (m.classname == "monster_fish")
		return "a fish";
	if (m.classname == "monster_shalrath")
		return "a shalrath";
	if (m.classname == "monster_tarbaby")
		return "a spawn";
	if (m.classname == "monster_boss")
		return "the lava boss";
	if (m.classname == "monster_oldone")
		return "the old one";
	return "a monster";
};

// Message tail for a frag, picked by the weapon the killer is holding
void(entity targ, entity attacker) Obituary_PlayerKill =
{
	local float w;

	w = attacker.weapon;
	bprint (targ.netname);
	if (w == IT_AXE)
		bprint (" was hacked apart by ");
	else if (w == IT_SHOTGUN)
		bprint (" caught buckshot from ");
	else if (w == IT_SUPER_SHOTGUN)
		bprint (" was blasted at close range by ");
	else if (w == IT_NAILGUN)
		bprint (" was pinned to the wall by ");
	else if (w == IT_SUPER_NAILGUN)
		bprint (" was shredded by ");
	else if (w == IT_GRENADE_LAUNCHER)
	{
		if (targ.health < -40)
			bprint (" was blown to pieces by ");
		else
			bprint (" stepped on a grenade from ");
	}
	else if (w == IT_ROCKET_LAUNCHER)
	{
		if (targ.health < -40)
			bprint (" was splattered by ");
		else
			bprint (" took a rocket from ");
	}
	else if (w == IT_LIGHTNING)
		bprint (" was electrocuted by ");
	else
		bprint (" was killed by ");
	bprint (attacker.netname);
	bprint ("\n");
};

// Death message and frag bookkeeping, called from Killed for every dying player
void(entity targ, entity attacker) ClientObituary =
{
	if (targ.classname != "player")
		return;

	// Telefrag: the frag goes to whoever teleported in
	if (attacker.classname == "teledeath")
	{
		bprint (targ.netname);
		bprint (" was telefragged by ");
		bprint (attacker.owner.netname);
		bprint ("\n");
		if (attacker.owner.classname == "player")
			attacker.owner.frags = attacker.owner.frags + 1;
		sound (targ, CHAN_AUTO, "player/teledth1.wav", 1, ATTN_NORM);
		return;
	}

	// Telefrag turned back by a pentagram: the one who arrived dies and pays for it
	if (attacker.classname == "teledeath2")
	{
		targ.frags = targ.frags - 1;
		bprint (targ.netname);
		bprint (" bounced off ");
		bprint (attacker.enemy.netname);
		bprint ("'s pentagram\n");
		return;
	}

	if (attacker.classname == "player")
	{
		if (targ == attacker)
		{
			// Killed by an own weapon
			attacker.frags = attacker.frags - 1;
			bprint (targ.netname);
			if (targ.weapon == IT_LIGHTNING && targ.waterlevel > 1)
				bprint (" short-circuited the water\n");
			else if (targ.weapon == IT_GRENADE_LAUNCHER)
				bprint (" forgot where the grenade landed\n");
			else
				bprint (" blew himself up\n");
			return;
		}

		if (teamplay == 2 && targ.team > 0 && targ.team == attacker.team)
		{
			// Teamplay 2 allows friendly fire but punishes the team kill
			attacker.frags = attacker.frags - 1;
			bprint (targ.netname);
			bprint (" was gunned down by teammate ");
			bprint (attacker.netname);
			bprint ("\n");
			return;
		}

		attacker.frags = attacker.frags + 1;
		Obituary_PlayerKill (targ, attacker);
		return;
	}

	// Anything else (monsters, the world, traps) costs the victim a frag
	targ.frags = targ.frags - 1;
	bprint (targ.netname);

	if (attacker.flags & FL_MONSTER)
	{
		bprint (" was slain by ");
		bprint (Obituary_MonsterName (attacker));
		bprint ("\n");
		return;
	}

	if (targ.deathtype == "falling")
		bprint (" hit the ground too hard\n");
	else if (targ.deathtype == "water")
		bprint (" ran out of air\n");
	else if (targ.deathtype == "slime")
		bprint (" dissolved in slime\n");
	else if (targ.deathtype == "lava")
		bprint (" was cooked in lava\n");
	else if (targ.deathtype == "exit")
		bprint (" was not allowed to leave\n");
	else if (attacker.classname == "explo_box" || attacker.classname == "misc_explobox" || attacker.classname == "misc_explobox2")
		bprint (" stood too close to a barrel\n");
	else if (attacker.solid == SOLID_BSP && attacker != world)
		bprint (" was crushed\n"); // doors, plats and trains
	else if (attacker.classname == "trap_shooter" || attacker.classname == "trap_spikeshooter")
		bprint (" walked into a trap\n");
	else if (attacker.classname == "fireball")
		bprint (" was hit by a fireball\n");
	else if (attacker.classname == "trigger_hurt")
		bprint (" was in the wrong place\n");
	else
		bprint (" died\n");
};

/*
==============================================================================

INTERMISSION AND LEVEL CHANGES

==============================================================================
*/

// A random info_intermission, or the player start when the map has none
entity() FindIntermission =
{
	local entity spot;
	local float count, pick;

	count = 0;
	spot = find (world, classname, "info_intermission");
	while (spot)
	{
		count = count + 1;
		spot = find (spot, classname, "info_intermission");
	}

	if (count)
	{
		pick = floor (random() * count);
		if (pick >= count)
			pick = count - 1;
		spot = find (world, classname, "info_intermission");
		while (pick > 0)
		{
			spot = find (spot, classname, "info_intermission");
			pick = pick - 1;
		}
		return spot;
	}

	spot = find (world, classname, "info_player_start");
	if (spot)
	{
		spot.mangle = spot.angles;
		return spot;
	}
	return world;
};

// Freezes one client at the intermission camera
void(entity client, entity spot) Intermission_PlaceClient =
{
	local entity oself;

	// The chase camera would keep overriding the view
	if (client.camera)
	{
		oself = self;
		self = client;
		Chasecam_Off ();
		self.camera = world;
		self = oself;
	}

	client.takedamage = DAMAGE_NO;
	client.solid = SOLID_NOT;
	client.movetype = MOVETYPE_NONE;
	client.modelindex = 0; // hide the body, the camera sits inside it
	client.velocity = '0 0 0';
	client.view_ofs = '0 0 0';
	client.angles = client.v_angle = spot.mangle;
	client.fixangle = TRUE; // turn the view now
	setorigin (client, spot.origin);
};

// Ends the level: every client goes to the intermission camera and the stats screen shows
void() execute_changelevel =
{
	local entity spot, pl;

	intermission_running = 1;

	// Give people a moment to read the stats before a button press counts
	if (deathmatch)
		intermission_exittime = time + 5;
	else
		intermission_exittime = time + 2;

	WriteByte (MSG_ALL, SVC_CDTRACK);
	WriteByte (MSG_ALL, 3);
	WriteByte (MSG_ALL, 3);

	spot = FindIntermission ();

	pl = find (world, classname, "player");
	while (pl)
	{
		Intermission_PlaceClient (pl, spot);
		pl = find (pl, classname, "player");
	}

	WriteByte (MSG_ALL, SVC_INTERMISSION);
};

void() GotoNextMap =
{
	// Deathmatch servers can be told to replay the same map forever
	if (deathmatch && cvar ("samelevel"))
		changelevel (mapname);
	else
		changelevel (nextmap);
};

void() ExitIntermission =
{
	local float episode;

	if (deathmatch)
	{
		GotoNextMap ();
		return;
	}

	intermission_exittime = time + 1;

	if (intermission_running == 1)
	{
		// The last map of an episode shows the episode ending before going back to start
		episode = Finale_EpisodeOfMap ();
		if (episode)
		{
			intermission_running = 2;
			WriteByte (MSG_ALL, SVC_CDTRACK);
			WriteByte (MSG_ALL, 2);
			WriteByte (MSG_ALL, 3);
			Finale_ShowEpisodeText (episode);
			return;
		}
	}

	GotoNextMap ();
};

// Runs from PlayerPreThink while the intermission is up
void() IntermissionThink =
{
	if (time < intermission_exittime)
		return;
	if (!self.button0 && !self.button1 && !self.button2)
		return;
	ExitIntermission ();
};

void() changelevel_touch =
{
	if (other.classname != "player")
		return;
	if (other.health <= 0)
		return;

	// noexit 1 blocks every exit in deathmatch, noexit 2 every exit but the ones on the start map
	if (deathmatch && (cvar ("noexit") == 1 || (cvar ("noexit") == 2 && mapname != "start")))
	{
		other.deathtype = "exit";
		T_Damage (other, self, self, 50000);
		other.deathtype = string_null;
		return;
	}

	if (coop || deathmatch)
	{
		bprint (other.netname);
		bprint (" exited the level\n");
	}

	nextmap = self.map;

	activator = other;
	SUB_UseTargets ();

	// Spawnflag 1 skips the stats screen in single player, an episode end always shows it
	if ((self.spawnflags & 1) && deathmatch == 0 && !Finale_EpisodeOfMap ())
	{
		GotoNextMap ();
		return;
	}

	self.touch = SUB_Null;

	// Wait a frame so the use targets and the touching client finish first
	self.think = execute_changelevel;
	self.nextthink = time + 0.1;
};

/*QUAKED trigger_changelevel (0.5 0.5 0.5) ? NO_INTERMISSION
Goes to the map in "map" when a player touches it.
NO_INTERMISSION: no stats screen in single player.
*/
void() trigger_changelevel =
{
	if (!self.map)
		objerror ("changelevel trigger without a map");
	InitTrigger ();
	self.touch = changelevel_touch;
};

// Deathmatch limit reached: leave through the map's own exit, or replay this map
void() NextLevel =
{
	local entity o;

	if (nextmap != "")
		return; // already on the way out
	gameover = TRUE;

	o = find (world, classname, "trigger_changelevel");
	if (!o || mapname == "start")
	{
		// The start map exits lead into episodes, a deathmatch on it just restarts
		o = spawn ();
		o.map = mapname;
		o.classname = "trigger_changelevel";
	}

	nextmap = o.map;
	o.touch = SUB_Null;
	if (o.nextthink < time)
	{
		o.think = execute_changelevel;
		o.nextthink = time + 0.1;
	}
};

// Deathmatch time and frag limits, checked once per frame from StartFrame
void() CheckRules =
{
	local float timelimit, fraglimit;
	local entity pl;

	if (!deathmatch)
		return;
	if (intermission_running || nextmap != "")
		return;

	timelimit = cvar ("timelimit") * 60;
	if (timelimit && time >= timelimit)
	{
		NextLevel ();
		return;
	}

	fraglimit = cvar ("fraglimit");
	if (!fraglimit)
		return;

	pl = find (world, classname, "player");
	while (pl)
	{
		if (pl.frags >= fraglimit)
		{
			NextLevel ();
			return;
		}
		pl = find (pl, classname, "player");
	}
};
