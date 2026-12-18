// Sliding doors (func_door) and two step secret doors (func_door_secret)
//
// Door states reuse the shared mover states:
//   STATE_LOWERED = closed (pos1), STATE_RAISED = open (pos2),
//   STATE_UP = opening, STATE_DOWN = closing.

float DOOR_START_OPEN	= 1;	// spawns open, closes when used (dark lights stay right)
float DOOR_DONT_LINK	= 4;	// never joins touching doors into one group
float DOOR_TOGGLE	= 32;	// stays where it is until used again

void() door_go_up;
void() door_go_down;
void() door_use;
void() door_touch;

// ---------------------------------------------------------------------------
// Movement

// Physics hook (self = door, other = the entity in the way). Hurt it and back off,
// unless the door never returns (wait -1): then it keeps crushing until the way is clear.
void() door_blocked =
{
	other.deathtype = "squish";
	T_Damage (other, self, self, self.dmg);

	if (self.wait >= 0)
	{
		if (self.state == STATE_DOWN)
			door_go_up ();
		else
			door_go_down ();
	}
};

void() door_hit_top =
{
	sound (self, CHAN_VOICE, self.noise1, 1, ATTN_NORM);
	self.state = STATE_RAISED;
	if (self.spawnflags & DOOR_TOGGLE)
		return;		// waits for another use
	if (self.wait == -1)
		return;		// stays open for good
	self.think = door_go_down;
	self.nextthink = self.ltime + self.wait;
};

void() door_hit_bottom =
{
	sound (self, CHAN_VOICE, self.noise1, 1, ATTN_NORM);
	self.state = STATE_LOWERED;
};

// Kept callable from other files with self = a door (the lightning event drives two doors directly).
void() door_go_down =
{
	sound (self, CHAN_VOICE, self.noise2, 1, ATTN_NORM);
	if (self.max_health)
	{
		// shootable again once it starts closing
		self.takedamage = DAMAGE_YES;
		self.health = self.max_health;
	}

	self.state = STATE_DOWN;
	SUB_CalcMove (self.pos1, self.speed, door_hit_bottom);
};

void() door_go_up =
{
	if (self.state == STATE_UP)
		return;		// already opening
	if (self.state == STATE_RAISED)
	{
		// used again while open: restart the open time
		self.nextthink = self.ltime + self.wait;
		return;
	}

	sound (self, CHAN_VOICE, self.noise2, 1, ATTN_NORM);
	self.state = STATE_UP;
	SUB_CalcMove (self.pos2, self.speed, door_hit_top);

	SUB_UseTargets ();
};

// ---------------------------------------------------------------------------
// Activation. A group of linked doors is a ring through .enemy, every member's
// .owner is the group master, and the master holds the group's key/message/health.

void() door_fire =
{
	local entity oself, starte;

	if (self.owner != self)
		objerror ("door_fire: self not the group master");

	// play the unlock sound once, the key is spent
	if (self.items)
		sound (self, CHAN_VOICE, self.noise4, 1, ATTN_NORM);

	self.message = string_null;	// the message is shown only until the door has been opened
	oself = self;

	if (self.spawnflags & DOOR_TOGGLE)
	{
		if (self.state == STATE_UP || self.state == STATE_RAISED)
		{
			starte = self;
			do
			{
				door_go_down ();
				self = self.enemy;
			} while ( (self != starte) && (self != world) );
			self = oself;
			return;
		}
	}

	starte = self;
	do
	{
		door_go_up ();
		self = self.enemy;
	} while ( (self != starte) && (self != world) );
	self = oself;
};

void() door_use =
{
	local entity oself;

	self.message = "";
	self.owner.message = "";
	self.enemy.message = "";

	oself = self;
	self = self.owner;
	door_fire ();
	self = oself;
};

// Touch volume spawned around a linked group that has no other way to open.
void() door_trigger_touch =
{
	if (other.health <= 0)
		return;
	if (time < self.attack_finished)
		return;
	self.attack_finished = time + 1;

	activator = other;

	self = self.owner;
	door_use ();
};

// th_die of a shootable door: open the whole group and refill the health.
void() door_killed =
{
	local entity oself;

	self.touch = door_touch;	// Killed() clears touch, the message/key touch must stay
	activator = damage_attacker;	// whoever shot it fires the door's targets
	oself = self;
	self = self.owner;
	self.health = self.max_health;
	self.takedamage = DAMAGE_NO;	// shootable again once it closes
	door_use ();
	self = oself;
};

// Players touching a door: show its message, and open key doors when they carry the key.
void() door_touch =
{
	if (other.classname != "player")
		return;
	if (self.owner.attack_finished > time)
		return;
	self.owner.attack_finished = time + 2;

	if (self.owner.message != "")
	{
		centerprint (other, self.owner.message);
		sound (other, CHAN_VOICE, "misc/talk.wav", 1, ATTN_NORM);
	}

	if (!self.owner.items)
		return;

	if ( (self.owner.items & other.items) != self.owner.items )
	{
		if (self.owner.items == IT_KEY1)
		{
			if (world.worldtype == WORLDTYPE_BASE)
				centerprint (other, "You need the silver keycard");
			else if (world.worldtype == WORLDTYPE_METAL)
				centerprint (other, "You need the silver runekey");
			else
				centerprint (other, "You need the silver key");
		}
		else
		{
			if (world.worldtype == WORLDTYPE_BASE)
				centerprint (other, "You need the gold keycard");
			else if (world.worldtype == WORLDTYPE_METAL)
				centerprint (other, "You need the gold runekey");
			else
				centerprint (other, "You need the gold key");
		}
		sound (self, CHAN_VOICE, self.owner.noise3, 1, ATTN_NORM);
		return;
	}

	// The key is used up. In coop the other players may still need it, so it stays.
	if (!coop)
		other.items = other.items - (other.items & self.owner.items);

	self.touch = SUB_Null;
	if (self.enemy)
		self.enemy.touch = SUB_Null;	// the partner would only repeat the message

	activator = other;
	door_use ();
};

// ---------------------------------------------------------------------------
// Linking

// Closed position bounds of a door: START_OPEN doors have already been moved away.
vector(entity d) door_closed_mins =
{
	if (d.spawnflags & DOOR_START_OPEN)
		return d.pos2 + d.mins;
	return d.pos1 + d.mins;
};

vector(entity d) door_closed_maxs =
{
	if (d.spawnflags & DOOR_START_OPEN)
		return d.pos2 + d.maxs;
	return d.pos1 + d.maxs;
};

// Bounds overlap test, touching faces count.
float(entity a, entity b) door_touching =
{
	local vector amin, amax, bmin, bmax;

	amin = door_closed_mins (a);
	amax = door_closed_maxs (a);
	bmin = door_closed_mins (b);
	bmax = door_closed_maxs (b);

	if (amin_x > bmax_x || amin_y > bmax_y || amin_z > bmax_z)
		return FALSE;
	if (amax_x < bmin_x || amax_y < bmin_y || amax_z < bmin_z)
		return FALSE;
	return TRUE;
};

void(vector fmins, vector fmaxs) door_spawn_field =
{
	local entity trigger;

	trigger = spawn ();
	trigger.classname = "door_trigger";
	trigger.movetype = MOVETYPE_NONE;
	trigger.solid = SOLID_TRIGGER;
	trigger.owner = self;
	trigger.touch = door_trigger_touch;
	// reach 60 units out on each side and 8 above/below, so the door opens before it is touched
	setsize (trigger, fmins - '60 60 8', fmaxs + '60 60 8');
	setorigin (trigger, '0 0 0');
	self.trigger_field = trigger;
};

// Runs once per door, 0.1s after spawning so every door exists. The first door of a group
// to run gathers every unlinked door touching the group (flood fill) and becomes the master.
void() door_link =
{
	local entity t, last, member, oself;
	local vector cmins, cmaxs, tmin, tmax;
	local float added;

	if (self.enemy)
		return;		// already linked by an earlier door

	if (self.spawnflags & DOOR_DONT_LINK)
	{
		self.owner = self.enemy = self;
	}
	else
	{
		self.owner = self;
		last = self;
		cmins = door_closed_mins (self);
		cmaxs = door_closed_maxs (self);

		// repeat until a full pass adds nothing, so chains of touching doors join too
		added = TRUE;
		while (added)
		{
			added = FALSE;
			t = find (world, classname, "door");
			while (t)
			{
				// secret doors share the classname, only plain doors (use = door_use) link
				if (!t.enemy && t != self && t.use == door_use && !(t.spawnflags & DOOR_DONT_LINK))
				{
					member = self;
					do
					{
						if (door_touching (member, t))
						{
							// append t to the chain
							t.owner = self;
							last.enemy = t;
							last = t;
							t.enemy = self;	// closes the ring for now, marks t as linked
							tmin = door_closed_mins (t);
							tmax = door_closed_maxs (t);
							if (tmin_x < cmins_x) cmins_x = tmin_x;
							if (tmin_y < cmins_y) cmins_y = tmin_y;
							if (tmin_z < cmins_z) cmins_z = tmin_z;
							if (tmax_x > cmaxs_x) cmaxs_x = tmax_x;
							if (tmax_y > cmaxs_y) cmaxs_y = tmax_y;
							if (tmax_z > cmaxs_z) cmaxs_z = tmax_z;
							added = TRUE;
							member = self;	// stop scanning members for this door
						}
						else
							member = member.enemy;
					} while (member && member != self && member != t);
				}
				t = find (t, classname, "door");
			}
		}
		last.enemy = self;

		// the master carries what any member of the group was given
		member = self.enemy;
		while (member != self)
		{
			if (member.health)
				self.health = member.health;
			if (member.targetname)
				self.targetname = member.targetname;
			if (member.message != "")
				self.message = member.message;
			if (member.items)
				self.items = member.items;
			member = member.enemy;
		}

		// a locked group stays open once unlocked, whichever half carried the key flag
		if (self.items)
		{
			member = self;
			do
			{
				member.wait = -1;
				member = member.enemy;
			} while (member != self);
		}

		// key doors, shootable doors and targeted doors open their own way
		if (!self.health && !self.targetname && !self.items)
		{
			oself = self;
			door_spawn_field (cmins, cmaxs);
			self = oself;
		}
		return;
	}

	// a single door that opens by proximity
	if (!self.health && !self.targetname && !self.items)
		door_spawn_field (door_closed_mins (self), door_closed_maxs (self));
};

/*
func_door: a brush that slides along its angle (up: -1, down: -2) by its size minus "lip".
"speed" 100, "wait" 3 (-1 = stays open), "lip" 8, "dmg" 2 when crushing, "health" makes it
shootable, "message" is shown on touch, "sounds" 0 silent, 1 stone, 2 base, 3 stone chain,
4 screechy metal. Spawnflags: START_OPEN 1, DONT_LINK 4, GOLD_KEY 8, SILVER_KEY 16, TOGGLE 32.
*/
void() func_door =
{
	// locked/unlock sounds follow the look of the level
	if (world.worldtype == WORLDTYPE_METAL)
	{
		precache_sound ("doors/runetry.wav");
		precache_sound ("doors/runeuse.wav");
		self.noise3 = "doors/runetry.wav";
		self.noise4 = "doors/runeuse.wav";
	}
	else if (world.worldtype == WORLDTYPE_BASE)
	{
		precache_sound ("doors/basetry.wav");
		precache_sound ("doors/baseuse.wav");
		self.noise3 = "doors/basetry.wav";
		self.noise4 = "doors/baseuse.wav";
	}
	else
	{
		precache_sound ("doors/medtry.wav");
		precache_sound ("doors/meduse.wav");
		self.noise3 = "doors/medtry.wav";
		self.noise4 = "doors/meduse.wav";
	}

	// noise1 = stop, noise2 = moving
	if (self.sounds == 1)
	{
		precache_sound ("doors/drclos4.wav");
		precache_sound ("doors/doormv1.wav");
		self.noise1 = "doors/drclos4.wav";
		self.noise2 = "doors/doormv1.wav";
	}
	else if (self.sounds == 2)
	{
		precache_sound ("doors/hydro1.wav");
		precache_sound ("doors/hydro2.wav");
		self.noise1 = "doors/hydro2.wav";
		self.noise2 = "doors/hydro1.wav";
	}
	else if (self.sounds == 3)
	{
		precache_sound ("doors/stndr1.wav");
		precache_sound ("doors/stndr2.wav");
		self.noise1 = "doors/stndr2.wav";
		self.noise2 = "doors/stndr1.wav";
	}
	else if (self.sounds == 4)
	{
		precache_sound ("doors/ddoor1.wav");
		precache_sound ("doors/ddoor2.wav");
		self.noise1 = "doors/ddoor2.wav";
		self.noise2 = "doors/ddoor1.wav";
	}
	else
	{
		precache_sound ("misc/null.wav");
		self.noise1 = "misc/null.wav";
		self.noise2 = "misc/null.wav";
	}
	precache_sound ("misc/talk.wav");

	SetMovedir ();

	self.max_health = self.health;
	self.solid = SOLID_BSP;
	self.movetype = MOVETYPE_PUSH;
	setorigin (self, self.origin);
	setmodel (self, self.model);
	self.classname = "door";

	self.blocked = door_blocked;
	self.use = door_use;

	if (self.spawnflags & DOOR_SILVER_KEY)
		self.items = IT_KEY1;
	if (self.spawnflags & DOOR_GOLD_KEY)
		self.items = IT_KEY2;

	if (!self.speed)
		self.speed = 100;
	if (!self.wait)
		self.wait = 3;
	if (!self.lip)
		self.lip = 8;
	if (!self.dmg)
		self.dmg = 2;

	self.pos1 = self.origin;
	self.pos2 = self.pos1 + self.movedir * (fabs (self.movedir * self.size) - self.lip);

	// START_OPEN swaps the two ends, so "open" means moving back into the brush position
	if (self.spawnflags & DOOR_START_OPEN)
	{
		setorigin (self, self.pos2);
		self.pos2 = self.pos1;
		self.pos1 = self.origin;
	}

	self.state = STATE_LOWERED;

	if (self.health)
	{
		self.takedamage = DAMAGE_YES;
		self.th_die = door_killed;
	}

	if (self.items)
		self.wait = -1;		// unlocked doors stay open

	self.touch = door_touch;

	// link after every door has spawned
	self.think = door_link;
	self.nextthink = self.ltime + 0.1;
};

// ---------------------------------------------------------------------------
// Secret doors: first slide sideways (or down), then back along the angle,
// wait, and return the same way.

float SECRET_OPEN_ONCE	= 1;	// stays open
float SECRET_1ST_LEFT	= 2;	// first move to the left of the angle
float SECRET_1ST_DOWN	= 4;	// first move down
float SECRET_NO_SHOOT	= 8;	// only opened by trigger
float SECRET_YES_SHOOT	= 16;	// shootable even if targeted

void() fd_secret_move1;
void() fd_secret_move2;
void() fd_secret_move3;
void() fd_secret_move4;
void() fd_secret_move5;
void() fd_secret_move6;
void() fd_secret_done;
void(entity attacker, float damage) fd_secret_pain;
void(entity attacker, float damage) SUB_PainNull;

void() fd_secret_use =
{
	local float side;

	self.health = 10000;	// never really dies, every hit just opens it

	if (self.origin != self.oldorigin)
		return;		// already moving or open

	self.message = string_null;	// no more message

	SUB_UseTargets ();

	if (!(self.spawnflags & SECRET_NO_SHOOT))
	{
		self.th_pain = SUB_PainNull;
		self.takedamage = DAMAGE_NO;
	}
	self.velocity = '0 0 0';

	// the first move goes sideways (right unless 1ST_LEFT) or down
	sound (self, CHAN_VOICE, self.noise1, 1, ATTN_NORM);
	self.nextthink = self.ltime + 0.1;

	side = 1 - (self.spawnflags & SECRET_1ST_LEFT);	// 1 right, -1 left
	makevectors (self.mangle);

	if (!self.t_width)
	{
		if (self.spawnflags & SECRET_1ST_DOWN)
			self.t_width = fabs (v_up * self.size);
		else
			self.t_width = fabs (v_right * self.size);
	}
	if (!self.t_length)
		self.t_length = fabs (v_forward * self.size);

	if (self.spawnflags & SECRET_1ST_DOWN)
		self.pos1 = self.origin - v_up * self.t_width;
	else
		self.pos1 = self.origin + v_right * (self.t_width * side);

	self.pos2 = self.pos1 + v_forward * self.t_length;
	SUB_CalcMove (self.pos1, self.speed, fd_secret_move1);
	sound (self, CHAN_VOICE, self.noise2, 1, ATTN_NORM);
};

void(entity attacker, float damage) fd_secret_pain = { fd_secret_use (); };
void(entity attacker, float damage) SUB_PainNull = {};

// first move done: pause one second
void() fd_secret_move1 =
{
	self.nextthink = self.ltime + 1.0;
	self.think = fd_secret_move2;
	sound (self, CHAN_VOICE, self.noise3, 1, ATTN_NORM);
};

// second move, along the angle
void() fd_secret_move2 =
{
	sound (self, CHAN_VOICE, self.noise2, 1, ATTN_NORM);
	SUB_CalcMove (self.pos2, self.speed, fd_secret_move3);
};

// fully open: wait, unless it opens only once
void() fd_secret_move3 =
{
	sound (self, CHAN_VOICE, self.noise3, 1, ATTN_NORM);
	if (!(self.spawnflags & SECRET_OPEN_ONCE))
	{
		self.nextthink = self.ltime + self.wait;
		self.think = fd_secret_move4;
	}
};

// back to the end of the first move
void() fd_secret_move4 =
{
	sound (self, CHAN_VOICE, self.noise2, 1, ATTN_NORM);
	SUB_CalcMove (self.pos1, self.speed, fd_secret_move5);
};

void() fd_secret_move5 =
{
	self.nextthink = self.ltime + 1.0;
	self.think = fd_secret_move6;
	sound (self, CHAN_VOICE, self.noise3, 1, ATTN_NORM);
};

// and home
void() fd_secret_move6 =
{
	sound (self, CHAN_VOICE, self.noise2, 1, ATTN_NORM);
	SUB_CalcMove (self.oldorigin, self.speed, fd_secret_done);
};

void() fd_secret_done =
{
	if (!self.targetname || (self.spawnflags & SECRET_YES_SHOOT))
	{
		self.health = 10000;
		self.takedamage = DAMAGE_YES;
		self.th_pain = fd_secret_pain;
	}
	sound (self, CHAN_VOICE, self.noise3, 1, ATTN_NORM);
};

void() secret_blocked =
{
	if (time < self.attack_finished)
		return;
	self.attack_finished = time + 0.5;
	other.deathtype = "squish";
	T_Damage (other, self, self, self.dmg);
};

// players touching it read its message (at most every 2 seconds)
void() secret_touch =
{
	if (other.classname != "player")
		return;
	if (self.attack_finished > time)
		return;
	self.attack_finished = time + 2;

	if (self.message)
	{
		centerprint (other, self.message);
		sound (other, CHAN_BODY, "misc/talk.wav", 1, ATTN_NORM);
	}
};

/*
func_door_secret: opened by touch-damage (shooting) or by trigger. "angle" is the second move,
"t_width"/"t_length" override the move distances, "wait" 5, "dmg" 2, "sounds" 1 medieval,
2 metal, 3 base (default). Spawnflags: OPEN_ONCE 1, 1ST_LEFT 2, 1ST_DOWN 4, NO_SHOOT 8,
ALWAYS_SHOOT 16.
*/
void() func_door_secret =
{
	if (!self.sounds)
		self.sounds = 3;
	if (self.sounds == 1)
	{
		precache_sound ("doors/latch2.wav");
		precache_sound ("doors/winch2.wav");
		precache_sound ("doors/drclos4.wav");
		self.noise1 = "doors/latch2.wav";
		self.noise2 = "doors/winch2.wav";
		self.noise3 = "doors/drclos4.wav";
	}
	else if (self.sounds == 2)
	{
		precache_sound ("doors/airdoor1.wav");
		precache_sound ("doors/airdoor2.wav");
		self.noise2 = "doors/airdoor1.wav";
		self.noise1 = "doors/airdoor2.wav";
		self.noise3 = "doors/airdoor2.wav";
	}
	else
	{
		precache_sound ("doors/basesec1.wav");
		precache_sound ("doors/basesec2.wav");
		self.noise2 = "doors/basesec1.wav";
		self.noise1 = "doors/basesec2.wav";
		self.noise3 = "doors/basesec2.wav";
	}
	precache_sound ("misc/talk.wav");

	if (!self.dmg)
		self.dmg = 2;

	// the angle is a move direction, not a rotation of the brush
	self.mangle = self.angles;
	self.angles = '0 0 0';
	self.solid = SOLID_BSP;
	self.movetype = MOVETYPE_PUSH;
	self.classname = "door";
	setmodel (self, self.model);
	setorigin (self, self.origin);

	self.touch = secret_touch;
	self.blocked = secret_blocked;
	self.speed = 50;
	self.use = fd_secret_use;
	if (!self.targetname || (self.spawnflags & SECRET_YES_SHOOT))
	{
		self.health = 10000;
		self.takedamage = DAMAGE_YES;
		self.th_pain = fd_secret_pain;
		self.th_die = fd_secret_use;
	}
	self.oldorigin = self.origin;	// home position, also tells "closed" from "moving"
	if (!self.wait)
		self.wait = 5;
};
