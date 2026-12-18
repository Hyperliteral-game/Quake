// Episode bosses and endings: the lava boss (monster_boss) with its lightning trap
// (event_lightning), the old one (monster_oldone) and the end-of-episode texts.
//
// boss.mdl frame layout (106 frames): rise 0-16, walk 17-47, death 48-56,
// attack 57-79, shock 80-89, 90-95, 96-105.
// oldone.mdl frame layout (67 frames): idle 0-45, shake 46-65.

entity() FindIntermission; // rules.qc
void(entity client, entity spot) Intermission_PlaceClient; // rules.qc

/*
==============================================================================

EPISODE ENDINGS

==============================================================================
*/

// Episode number of the current map when it is the last map of an episode, else 0
float() Finale_EpisodeOfMap =
{
	if (mapname == "lq_e1m7")
		return 1;
	if (mapname == "lq_e2m6")
		return 2;
	if (mapname == "lq_e3m6")
		return 3;
	if (mapname == "lq_e4m7")
		return 4;
	return 0;
};

// Marks the episode as done (the start map opens its gates from serverflags) and shows its ending
void(float episode) Finale_ShowEpisodeText =
{
	WriteByte (MSG_ALL, SVC_FINALE);
	if (episode == 1)
	{
		serverflags = serverflags | SFL_EPISODE_1;
		WriteString (MSG_ALL, "The beast of fire sinks back into\nthe molten rock and its howl dies\naway in the dark.\n\nThe first rune burns in your hand.\nBehind you the gate wakes again,\nand three more realms are waiting.");
	}
	else if (episode == 2)
	{
		serverflags = serverflags | SFL_EPISODE_2;
		WriteString (MSG_ALL, "The castle falls silent. Whatever\nruled these halls has fled or died,\nand its rune is now yours.\n\nThe road home is open, but the\nthing that sent these armies has\nnot finished with you.");
	}
	else if (episode == 3)
	{
		serverflags = serverflags | SFL_EPISODE_3;
		WriteString (MSG_ALL, "Deep under the earth the last\nguardian lies still, and the third\nrune pulses with a cold light.\n\nOnly one realm remains closed\nto you. Something on the other\nside is already listening.");
	}
	else
	{
		serverflags = serverflags | SFL_EPISODE_4;
		WriteString (MSG_ALL, "The fourth rune is yours. Far\naway, sealed doors grind open\none by one.\n\nThe gathered runes point to a\nsingle place: the pit where the\nold one waits. Go and end it.");
	}
};

/*
==============================================================================

LAVA BOSS

Rises from the lava when triggered and throws lava balls at the player.
Only the lightning trap (event_lightning) can hurt it, three strikes kill it.

==============================================================================
*/

void() boss_idle;
void() boss_attack;

// Keeps the boss turned towards its enemy
void() boss_face =
{
	self.ideal_yaw = vectoyaw (self.enemy.origin - self.origin);
	ChangeYaw ();
};

// True when the current enemy is still a live player; otherwise looks for another one
float() boss_find_enemy =
{
	if (self.enemy.classname == "player" && self.enemy.health > 0)
		return TRUE;
	self.enemy = checkclient ();
	if (self.enemy.classname == "player" && self.enemy.health > 0)
		return TRUE;
	self.enemy = world;
	return FALSE;
};

void() boss_lavaball_touch =
{
	local float damg;

	if (other == self.owner)
		return;

	if (pointcontents (self.origin) == CONTENT_SKY)
	{
		remove (self);
		return;
	}

	// The same hit as a rocket: a direct hit plus the blast for everything around
	damg = 100 + random() * 20;
	if (other.takedamage)
		T_Damage (other, self, self.owner, damg);
	Damage_Radius (self, self.owner, 120, other);

	self.origin = self.origin - 8 * normalize (self.velocity);
	sound (self, CHAN_WEAPON, "weapons/r_exp3.wav", 1, ATTN_NORM);
	WriteByte (MSG_BROADCAST, SVC_TEMPENTITY);
	WriteByte (MSG_BROADCAST, TE_EXPLOSION);
	WriteCoord (MSG_BROADCAST, self.origin_x);
	WriteCoord (MSG_BROADCAST, self.origin_y);
	WriteCoord (MSG_BROADCAST, self.origin_z);
	remove (self);
};

// side: 1 throws from the right hand, -1 from the left
void(float side) boss_throw =
{
	local entity ball;
	local vector org, dest;

	if (!boss_find_enemy ())
		return;

	makevectors (self.angles);
	org = self.origin + v_forward * 100 + v_right * 100 * side + '0 0 200';

	// From hard skill up the boss aims where the player will be, not where he is
	dest = self.enemy.origin + '0 0 16';
	if (skill >= 2)
		dest = dest + self.enemy.velocity * (vlen (dest - org) / 300);

	sound (self, CHAN_WEAPON, "boss1/throw.wav", 1, ATTN_NORM);

	ball = spawn ();
	ball.classname = "lavaball";
	ball.owner = self;
	ball.movetype = MOVETYPE_FLYMISSILE;
	ball.solid = SOLID_BBOX;
	setmodel (ball, "progs/lavaball.mdl");
	setsize (ball, '0 0 0', '0 0 0');
	setorigin (ball, org);
	ball.velocity = normalize (dest - org) * 300;
	ball.angles = vectoangles (ball.velocity);
	ball.avelocity = '200 100 300';
	ball.touch = boss_lavaball_touch;
	ball.think = SUB_Remove;
	ball.nextthink = time + 6;
	newmis = ball;
};

// Walk-in-place loop between attacks; the pause gets shorter on higher skills
void() boss_idle =
{
	self.frame = self.frame + 1;
	if (self.frame < 17 || self.frame > 47)
		self.frame = 17;
	self.think = boss_idle;
	self.nextthink = time + 0.1;

	if (boss_find_enemy ())
	{
		boss_face ();
		if (time >= self.attack_finished)
			boss_attack ();
	}
};

// One throwing cycle (attack frames 57-79), a lava ball from each hand
void() boss_attack =
{
	if (self.frame < 57 || self.frame >= 79)
		self.frame = 57;
	else
		self.frame = self.frame + 1;

	self.think = boss_attack;
	self.nextthink = time + 0.1;

	if (!boss_find_enemy ())
	{
		boss_idle ();
		return;
	}
	boss_face ();

	if (self.frame == 65)
		boss_throw (-1);
	else if (self.frame == 76)
		boss_throw (1);
	else if (self.frame == 79)
	{
		// Easy waits two seconds between cycles, normal one, hard throws without pause
		if (skill < 1)
			self.attack_finished = time + 2;
		else if (skill < 2)
			self.attack_finished = time + 1;
		else
			self.attack_finished = time;
		if (time < self.attack_finished)
			self.think = boss_idle;
	}
};

void() boss_rise =
{
	self.frame = self.frame + 1;
	if (self.frame == 1)
		sound (self, CHAN_VOICE, "boss1/sight1.wav", 1, ATTN_NORM);
	if (self.frame >= 16)
	{
		self.frame = 16;
		self.think = boss_attack;
	}
	else
		self.think = boss_rise;
	self.nextthink = time + 0.1;
};

// Last frame of the death: the body sinks back into the lava and the map scripts continue
void() boss_death_end =
{
	WriteByte (MSG_BROADCAST, SVC_TEMPENTITY);
	WriteByte (MSG_BROADCAST, TE_LAVASPLASH);
	WriteCoord (MSG_BROADCAST, self.origin_x);
	WriteCoord (MSG_BROADCAST, self.origin_y);
	WriteCoord (MSG_BROADCAST, self.origin_z);

	killed_monsters = killed_monsters + 1;
	WriteByte (MSG_ALL, SVC_KILLEDMONSTER);

	activator = self.enemy;
	SUB_UseTargets ();
	remove (self);
};

void() boss_death =
{
	if (self.frame < 48 || self.frame >= 56)
	{
		self.frame = 48;
		sound (self, CHAN_VOICE, "boss1/death.wav", 1, ATTN_NORM);
	}
	else
		self.frame = self.frame + 1;

	if (self.frame >= 56)
		self.think = boss_death_end;
	else
		self.think = boss_death;
	self.nextthink = time + 0.1;
};

// Shock animation after a lightning strike, back to throwing (or dying) at its end
void() boss_shock =
{
	self.frame = self.frame + 1;
	self.think = boss_shock;
	self.nextthink = time + 0.1;
	if (self.frame >= self.cnt)
	{
		if (self.health <= 0)
			self.think = boss_death;
		else
			self.think = boss_attack;
	}
};

// Lightning hit, self is the boss
void() boss_struck =
{
	self.health = self.health - 1;
	sound (self, CHAN_VOICE, "boss1/pain.wav", 1, ATTN_NORM);

	// A different shock animation for each strike, the last one leads into the death
	if (self.health >= 2)
	{
		self.frame = 80;
		self.cnt = 89;
	}
	else if (self.health == 1)
	{
		self.frame = 90;
		self.cnt = 95;
	}
	else
	{
		self.frame = 96;
		self.cnt = 105;
		self.solid = SOLID_NOT; // the player can no longer bump into a dying boss
	}
	self.think = boss_shock;
	self.nextthink = time + 0.1;
};

// Used by the map (the rune pickup): the boss comes out of the lava
void() boss_awake =
{
	self.solid = SOLID_SLIDEBOX;
	self.movetype = MOVETYPE_STEP;
	self.takedamage = DAMAGE_NO; // weapons do nothing, only the lightning trap hurts it
	self.flags = self.flags | FL_MONSTER;

	setmodel (self, "progs/boss.mdl");
	setsize (self, '-128 -128 -24', '128 128 256');

	self.health = 3; // three lightning strikes
	self.yaw_speed = 20;
	self.use = SUB_Null; // rising twice makes no sense

	self.enemy = activator;
	boss_find_enemy ();

	WriteByte (MSG_BROADCAST, SVC_TEMPENTITY);
	WriteByte (MSG_BROADCAST, TE_LAVASPLASH);
	WriteCoord (MSG_BROADCAST, self.origin_x);
	WriteCoord (MSG_BROADCAST, self.origin_y);
	WriteCoord (MSG_BROADCAST, self.origin_z);
	sound (self, CHAN_WEAPON, "boss1/out1.wav", 1, ATTN_NORM);

	self.frame = 0;
	self.attack_finished = 0;
	self.think = boss_rise;
	self.nextthink = time + 0.1;
};

/*QUAKED monster_boss (1 0 0) (-128 -128 -24) (128 128 256)
Hidden until triggered.
*/
void() monster_boss =
{
	if (deathmatch)
	{
		remove (self);
		return;
	}
	precache_model ("progs/boss.mdl");
	precache_model ("progs/lavaball.mdl");
	precache_sound ("weapons/r_exp3.wav");
	precache_sound ("boss1/out1.wav");
	precache_sound ("boss1/sight1.wav");
	precache_sound ("boss1/throw.wav");
	precache_sound ("boss1/pain.wav");
	precache_sound ("boss1/death.wav");

	// Counted from the start, so the stats show it before it appears
	total_monsters = total_monsters + 1;

	self.solid = SOLID_NOT;
	self.movetype = MOVETYPE_NONE;
	self.use = boss_awake;
};

/*
==============================================================================

LIGHTNING TRAP

The two func_door pillars with target "lightning" must both be raised (at pos2).
Using event_lightning then fires a bolt between them for one second, sends the
pillars back down and strikes the lava boss once.

==============================================================================
*/

// Pillar finished its way down, self is the pillar
void() lightning_pillar_lowered =
{
	self.state = STATE_LOWERED;
};

void(entity pillar) lightning_lower_pillar =
{
	pillar.state = STATE_DOWN;
	if (pillar.noise2 != "")
		sound (pillar, CHAN_VOICE, pillar.noise2, 1, ATTN_NORM);
	SUB_CalcMoveEnt (pillar, pillar.pos1, pillar.speed, lightning_pillar_lowered);
};

// One beam segment every frame until the bolt is over
void() lightning_fire =
{
	local vector p1, p2;

	if (time >= self.attack_finished)
		return;

	p1 = (self.enemy.absmin + self.enemy.absmax) * 0.5;
	p2 = (self.goalentity.absmin + self.goalentity.absmax) * 0.5;

	WriteByte (MSG_ALL, SVC_TEMPENTITY);
	WriteByte (MSG_ALL, TE_LIGHTNING3);
	WriteEntity (MSG_ALL, world);
	WriteCoord (MSG_ALL, p1_x);
	WriteCoord (MSG_ALL, p1_y);
	WriteCoord (MSG_ALL, p1_z);
	WriteCoord (MSG_ALL, p2_x);
	WriteCoord (MSG_ALL, p2_y);
	WriteCoord (MSG_ALL, p2_z);

	self.think = lightning_fire;
	self.nextthink = time + 0.1;
};

void() lightning_use =
{
	local entity le1, le2, boss, oself;

	if (time < self.attack_finished)
		return; // still firing

	le1 = find (world, target, "lightning");
	le2 = find (le1, target, "lightning");
	if (!le1 || !le2)
	{
		dprint ("event_lightning: needs two pillars with target lightning\n");
		return;
	}

	// Both pillars must have stopped at their raised end, otherwise the circuit is open
	if (le1.velocity != '0 0 0' || le2.velocity != '0 0 0')
		return;
	if (le1.origin != le1.pos2 || le2.origin != le2.pos2)
		return;

	lightning_lower_pillar (le1);
	lightning_lower_pillar (le2);

	self.enemy = le1;
	self.goalentity = le2;
	self.attack_finished = time + 1;
	sound (self, CHAN_VOICE, "misc/power.wav", 1, ATTN_NORM);
	lightning_fire ();

	boss = find (world, classname, "monster_boss");
	if (boss && boss.health > 0 && boss.modelindex)
	{
		if (activator.classname == "player")
			boss.enemy = activator;
		oself = self;
		self = boss;
		boss_struck ();
		self = oself;
	}
};

/*QUAKED event_lightning (0 1 1) (-16 -16 -16) (16 16 16)
Fires the lightning trap when used.
*/
void() event_lightning =
{
	precache_sound ("misc/power.wav");
	self.use = lightning_use;
};

/*
==============================================================================

THE OLD ONE

Cannot be hurt by weapons; only a telefrag (50000 damage) kills it.
Its death plays the game ending.

==============================================================================
*/

void() oldone_idle =
{
	self.frame = self.frame + 1;
	if (self.frame > 45)
		self.frame = 0;
	self.think = oldone_idle;
	self.nextthink = time + 0.1;
};

// Weapon damage never sticks, the telefrag is the only way
void(entity attacker, float damage) oldone_pain =
{
	self.health = 40000;
};

// Last step: the ending text, then a button press goes back to the start map
void() oldone_finale_text =
{
	WriteByte (MSG_ALL, SVC_CDTRACK);
	WriteByte (MSG_ALL, 2);
	WriteByte (MSG_ALL, 3);
	WriteByte (MSG_ALL, SVC_FINALE);
	WriteString (MSG_ALL, "The old one comes apart in a storm\nof flesh and the pit falls quiet.\n\nThe gates it held open collapse\none after another, and the world\nyou came from is safe again.\n\nIt is over. For now.");

	intermission_running = 2; // ExitIntermission goes straight to nextmap
	intermission_exittime = time + 2;
	remove (self);
};

// The body bursts
void() oldone_burst =
{
	local float i;

	WriteByte (MSG_BROADCAST, SVC_TEMPENTITY);
	WriteByte (MSG_BROADCAST, TE_LAVASPLASH);
	WriteCoord (MSG_BROADCAST, self.origin_x);
	WriteCoord (MSG_BROADCAST, self.origin_y);
	WriteCoord (MSG_BROADCAST, self.origin_z);
	sound (self, CHAN_VOICE, "player/udeath.wav", 1, ATTN_NONE);

	self.origin_z = self.origin_z + 128; // gibs fly from the middle of the body
	i = 0;
	while (i < 6)
	{
		Gib_Throw ("progs/gib1.mdl", -300);
		Gib_Throw ("progs/gib2.mdl", -300);
		Gib_Throw ("progs/gib3.mdl", -300);
		i = i + 1;
	}

	self.model = string_null;
	self.modelindex = 0;
	self.solid = SOLID_NOT;
	self.think = oldone_finale_text;
	self.nextthink = time + 2;
};

// The body shakes while explosions run across it
void() oldone_shake =
{
	local vector org;

	self.frame = self.frame + 1;
	if (self.frame > 65)
		self.frame = 46;

	org = self.origin;
	org_x = org_x + (random() - 0.5) * 256;
	org_y = org_y + (random() - 0.5) * 256;
	org_z = org_z + random() * 256;
	WriteByte (MSG_BROADCAST, SVC_TEMPENTITY);
	WriteByte (MSG_BROADCAST, TE_EXPLOSION);
	WriteCoord (MSG_BROADCAST, org_x);
	WriteCoord (MSG_BROADCAST, org_y);
	WriteCoord (MSG_BROADCAST, org_z);
	if (random() < 0.3)
		sound (self, CHAN_AUTO, "weapons/r_exp3.wav", 1, ATTN_NONE);

	if (time >= self.attack_finished)
		self.think = oldone_burst;
	else
		self.think = oldone_shake;
	self.nextthink = time + 0.1;
};

// th_die: freeze the players at the intermission camera, looking at the dying old one
void() oldone_finale =
{
	local entity spot, pl;
	local vector ang;

	intermission_running = 1;
	intermission_exittime = time + 10000; // no exit until the ending text is up
	nextmap = "start";

	spot = FindIntermission ();
	ang = vectoangles ((self.origin + '0 0 128') - spot.origin);
	ang_x = 0 - ang_x; // view pitch points the other way
	spot.mangle = ang;

	pl = find (world, classname, "player");
	while (pl)
	{
		Intermission_PlaceClient (pl, spot);
		pl = find (pl, classname, "player");
	}

	self.takedamage = DAMAGE_NO;
	self.frame = 46;
	self.attack_finished = time + 3;
	self.think = oldone_shake;
	self.nextthink = time + 0.1;
};

/*QUAKED monster_oldone (1 0 0) (-16 -16 -24) (16 16 32)
*/
void() monster_oldone =
{
	if (deathmatch)
	{
		remove (self);
		return;
	}
	precache_model ("progs/oldone.mdl");
	precache_sound ("weapons/r_exp3.wav");
	precache_sound ("player/udeath.wav");

	self.solid = SOLID_SLIDEBOX;
	self.movetype = MOVETYPE_STEP;
	setmodel (self, "progs/oldone.mdl");
	setsize (self, '-160 -128 -24', '160 128 256');

	self.health = 40000;
	self.takedamage = DAMAGE_YES;
	self.flags = self.flags | FL_MONSTER;
	self.th_pain = oldone_pain;
	self.th_die = oldone_finale;
	total_monsters = total_monsters + 1;

	self.frame = 0;
	self.think = oldone_idle;
	self.nextthink = time + 0.1;
};
