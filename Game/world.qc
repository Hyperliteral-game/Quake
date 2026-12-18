// Map markers, hazards and props that are not doors, lifts or triggers.

// ---------------------------------------------------------------------------
// Markers

// Waypoint for patrolling monsters and trains; monsters reaching it pick the next one.
void() path_corner =
{
	if (!self.targetname)
		objerror ("path_corner without a targetname");
	self.solid = SOLID_TRIGGER;
	self.touch = t_movetarget;
	setsize (self, '-8 -8 -8', '8 8 8');
};

// Pure editor helper (spotlight targets), nothing uses it in game.
void() info_null = {remove(self);};

// Same as info_null but kept, because other entities aim at it by targetname.
void() info_notnull = {};

// ---------------------------------------------------------------------------
// Bubbles

void() bubble_bob;

// The bubble splits into two smaller ones once on its way up.
void() bubble_split =
{
	local entity bubble;

	bubble = spawn ();
	setmodel (bubble, "progs/s_bubble.spr");
	setorigin (bubble, self.origin);
	bubble.movetype = MOVETYPE_NOCLIP;
	bubble.solid = SOLID_NOT;
	bubble.velocity = self.velocity;
	bubble.nextthink = time + 0.5;
	bubble.think = bubble_bob;
	bubble.classname = "bubble";
	bubble.frame = 1;
	bubble.cnt = 10;
	setsize (bubble, '-8 -8 -8', '8 8 8');
	self.frame = 1;
	self.cnt = 10;
};

// Wobble while rising: random sideways drift kept within 10 units/s, rise 15 to 25 units/s.
void() bubble_bob =
{
	local float vx, vy, vz;

	self.cnt = self.cnt + 1;
	if (self.cnt == 4)
		bubble_split ();
	// gone after about two seconds or as soon as it leaves the liquid
	if (self.cnt >= 20 || pointcontents (self.origin) == CONTENT_EMPTY || pointcontents (self.origin) == CONTENT_SOLID)
	{
		remove (self);
		return;
	}

	vx = self.velocity_x + (random () * 20) - 10;
	vy = self.velocity_y + (random () * 20) - 10;
	vz = self.velocity_z + 10 + random () * 10;

	if (vx > 10)
		vx = 5;
	if (vx < -10)
		vx = -5;
	if (vy > 10)
		vy = 5;
	if (vy < -10)
		vy = -5;
	if (vz < 10)
		vz = 15;
	if (vz > 25)
		vz = 25;

	self.velocity_x = vx;
	self.velocity_y = vy;
	self.velocity_z = vz;

	self.nextthink = time + 0.1;
	self.think = bubble_bob;
};

void() make_bubbles =
{
	local entity bubble;

	bubble = spawn ();
	setmodel (bubble, "progs/s_bubble.spr");
	setorigin (bubble, self.origin);
	bubble.movetype = MOVETYPE_NOCLIP;
	bubble.solid = SOLID_NOT;
	bubble.velocity = '0 0 15';
	bubble.nextthink = time + 0.5;
	bubble.think = bubble_bob;
	bubble.classname = "bubble";
	bubble.frame = 0;
	bubble.cnt = 0;
	setsize (bubble, '-8 -8 -8', '8 8 8');

	self.nextthink = time + random () + 0.5;
	self.think = make_bubbles;
};

// Underwater bubble source (cosmetic, so not in deathmatch).
void() air_bubbles =
{
	if (deathmatch)
	{
		remove (self);
		return;
	}
	precache_model ("progs/s_bubble.spr");
	self.nextthink = time + 1;
	self.think = make_bubbles;
};

// ---------------------------------------------------------------------------
// Exploding boxes

void() barrel_explode =
{
	self.takedamage = DAMAGE_NO;	// a neighbour blast must not set this one off twice
	self.classname = "explo_box";	// obituaries name the box as the killer
	Damage_Radius (self, self, 160, world);
	sound (self, CHAN_VOICE, "weapons/r_exp3.wav", 1, ATTN_NORM);
	particle (self.origin, '0 0 0', 75, 255);
	self.origin_z = self.origin_z + 32;
	BecomeExplosion ();
};

void(string boxmodel) explobox_setup =
{
	local float oldz;

	self.solid = SOLID_BBOX;
	self.movetype = MOVETYPE_NONE;
	precache_model (boxmodel);
	setmodel (self, boxmodel);
	precache_sound ("weapons/r_exp3.wav");
	self.health = 20;
	self.th_die = barrel_explode;
	self.takedamage = DAMAGE_AIM;

	// settle on the floor; a box that falls too far was placed outside the level
	self.origin_z = self.origin_z + 2;
	oldz = self.origin_z;
	droptofloor ();
	if (oldz - self.origin_z > 250)
	{
		dprint ("explobox fell out of level at ");
		dprint (vtos (self.origin));
		dprint ("\n");
		remove (self);
	}
};

// Large exploding box: 20 health, 160 radius damage.
void() misc_explobox = {explobox_setup ("maps/b_explob.bsp");};

// Small exploding box, same blast.
void() misc_explobox2 = {explobox_setup ("maps/b_exbox2.bsp");};

// ---------------------------------------------------------------------------
// Traps

float SPAWNFLAG_SUPERSPIKE	= 1;
float SPAWNFLAG_LASER		= 2;

// Fires one shot along the trap's angle, at half the normal projectile speed.
void() spikeshooter_use =
{
	if (self.spawnflags & SPAWNFLAG_LASER)
	{
		sound (self, CHAN_VOICE, "enforcer/enfire.wav", 1, ATTN_NORM);
		LaunchLaser (self.origin, self.movedir);
	}
	else
	{
		sound (self, CHAN_VOICE, "weapons/spike2.wav", 1, ATTN_NORM);
		launch_spike (self.origin, self.movedir);
		newmis.velocity = self.movedir * 500;
		if (self.spawnflags & SPAWNFLAG_SUPERSPIKE)
			newmis.touch = superspike_touch;
	}
};

void() shooter_think =
{
	spikeshooter_use ();
	self.nextthink = time + self.wait;
	newmis.velocity = self.movedir * 500;
};

// Shoots when triggered. Spawnflags: SUPERSPIKE 1, LASER 2.
void() trap_spikeshooter =
{
	SetMovedir ();
	self.use = spikeshooter_use;
	if (self.spawnflags & SPAWNFLAG_LASER)
	{
		precache_model ("progs/laser.mdl");
		precache_sound ("enforcer/enfire.wav");
		precache_sound ("enforcer/enfstop.wav");
	}
	else
	{
		precache_model ("progs/spike.mdl");
		precache_sound ("weapons/spike2.wav");
	}
};

// Shoots on its own every "wait" seconds (1 by default); the map's "nextthink" key
// offsets the first shot so several shooters can alternate.
void() trap_shooter =
{
	trap_spikeshooter ();

	if (self.wait == 0)
		self.wait = 1;
	self.nextthink = self.nextthink + self.wait;	// the map key is an offset from the level start
	self.think = shooter_think;
};

// ---------------------------------------------------------------------------
// Props and gates

// Model viewer marker: shows the player model.
void() viewthing =
{
	self.movetype = MOVETYPE_NONE;
	self.solid = SOLID_NOT;
	precache_model ("progs/player.mdl");
	setmodel (self, "progs/player.mdl");
};

// Blocks the way to the final episode until all four episode runes are collected.
void() func_bossgate =
{
	if ( (serverflags & (SFL_EPISODE_1 | SFL_EPISODE_2 | SFL_EPISODE_3 | SFL_EPISODE_4)) ==
		(SFL_EPISODE_1 | SFL_EPISODE_2 | SFL_EPISODE_3 | SFL_EPISODE_4) )
		return;		// all runes: the gate is not created
	self.angles = '0 0 0';
	self.movetype = MOVETYPE_PUSH;
	self.solid = SOLID_BSP;
	self.use = func_wall_use;
	setmodel (self, self.model);
};

// The spinning teleporter that rides a path in the final level; it only follows
// path_corners like a func_train, without blocking anything.
void() misc_teleporttrain =
{
	if (!self.speed)
		self.lift_speed = 100;
	else
		self.lift_speed = self.speed;

	if (!self.target)
		objerror ("misc_teleporttrain without a target");

	self.cnt = 1;
	self.solid = SOLID_NOT;
	self.movetype = MOVETYPE_PUSH;
	self.blocked = Track_Blocked;
	self.use = Track_Use;
	self.avelocity = '100 200 300';

	self.noise = "";
	self.noise1 = "";

	precache_model ("progs/teleport.mdl");
	setmodel (self, "progs/teleport.mdl");
	setsize (self, self.mins, self.maxs);
	setorigin (self, self.origin);

	// start moving after all entities spawned
	self.nextthink = self.ltime + 0.1;
	self.think = Track_Init;
};
