// Pickups: health, ammo, weapons, keys, the sigil, artifacts and backpacks.
// Armor stays in misc.qc. Placement uses StartItem/PlaceItem and respawn uses SUB_regen (misc.qc).

void() StartItem;	// misc.qc
void() SUB_regen;	// misc.qc

// Common item feedback: bonus flash on the picker's screen.
void(entity who) Item_Flash =
{
	stuffcmd (who, "bf\n");
};

// Hides a picked item and, in deathmatch 1, brings it back after delay seconds.
void(float delay) Item_TakeAway =
{
	self.model = string_null;
	self.solid = SOLID_NOT;
	if (deathmatch == 1)
	{
		self.nextthink = time + delay;
		self.think = SUB_regen;
	}
};

// Ammo limits per type, the status bar only has room for three digits.
void(entity who) Ammo_ClampToMax =
{
	if (who.ammo_shells > 100)
		who.ammo_shells = 100;
	if (who.ammo_nails > 200)
		who.ammo_nails = 200;
	if (who.ammo_rockets > 100)
		who.ammo_rockets = 100;
	if (who.ammo_cells > 100)
		who.ammo_cells = 100;
};

// Deathmatch switch rule: take the new weapon only when it ranks above the current one.
float(float weap) W_DeathmatchRank =
{
	if (weap == IT_LIGHTNING)		return 1;
	if (weap == IT_ROCKET_LAUNCHER)		return 2;
	if (weap == IT_SUPER_NAILGUN)		return 3;
	if (weap == IT_GRENADE_LAUNCHER)	return 4;
	if (weap == IT_SUPER_SHOTGUN)		return 5;
	if (weap == IT_NAILGUN)			return 6;
	return 7;
};

// self is the player.
void(float new) Weapon_SwitchOnPickup =
{
	if (W_DeathmatchRank (new) < W_DeathmatchRank (self.weapon))
		self.weapon = new;
};

/*
Health
*/

float	H_ROTTEN	= 1;	// spawnflags
float	H_MEGA		= 2;

// Adds health; ignore lets the megahealth go above max_health. Returns FALSE when nothing was added.
float(entity e, float healamount, float ignore) Health_Give =
{
	if (e.health <= 0)
		return FALSE;
	if (!ignore && e.health >= e.max_health)
		return FALSE;

	healamount = ceil (healamount);
	e.health = e.health + healamount;
	if (!ignore && e.health >= e.max_health)
		e.health = e.max_health;
	if (e.health > 250)
		e.health = 250;
	return TRUE;
};

// Megahealth over max_health wears off one point per second; the box respawns after that.
void() item_megahealth_rot =
{
	other = self.owner;

	if (other.health > other.max_health)
	{
		other.health = other.health - 1;
		self.nextthink = time + 1;
		return;
	}

	other.items = other.items - (other.items & IT_SUPERHEALTH);

	if (deathmatch == 1)
	{
		self.nextthink = time + 20;
		self.think = SUB_regen;
	}
};

void() health_touch =
{
	if (other.classname != "player")
		return;

	if (self.healtype == 2)
	{
		if (other.health >= 250)
			return;
		if (!Health_Give (other, self.healamount, 1))
			return;
	}
	else
	{
		if (!Health_Give (other, self.healamount, 0))
			return;
	}

	sprint (other, "You receive ");
	sprint (other, ftos (self.healamount));
	sprint (other, " health\n");

	sound (other, CHAN_ITEM, self.noise, 1, ATTN_NORM);
	Item_Flash (other);

	self.model = string_null;
	self.solid = SOLID_NOT;

	if (self.healtype == 2)
	{
		// the box only comes back after the extra health has rotted away
		other.items = other.items | IT_SUPERHEALTH;
		self.owner = other;
		self.nextthink = time + 5;
		self.think = item_megahealth_rot;
	}
	else if (deathmatch == 1)
	{
		self.nextthink = time + 20;
		self.think = SUB_regen;
	}

	activator = other;
	SUB_UseTargets ();
};

void() item_health =
{
	self.touch = health_touch;

	if (self.spawnflags & H_ROTTEN)
	{
		precache_model ("maps/b_bh10.bsp");
		precache_sound ("items/r_item1.wav");
		setmodel (self, "maps/b_bh10.bsp");
		self.noise = "items/r_item1.wav";
		self.healamount = 15;
		self.healtype = 0;
	}
	else if (self.spawnflags & H_MEGA)
	{
		precache_model ("maps/b_bh100.bsp");
		precache_sound ("items/r_item2.wav");
		setmodel (self, "maps/b_bh100.bsp");
		self.noise = "items/r_item2.wav";
		self.healamount = 100;
		self.healtype = 2;
	}
	else
	{
		precache_model ("maps/b_bh25.bsp");
		precache_sound ("items/health1.wav");
		setmodel (self, "maps/b_bh25.bsp");
		self.noise = "items/health1.wav";
		self.healamount = 25;
		self.healtype = 1;
	}
	setsize (self, '0 0 0', '32 32 56');
	StartItem ();
};

/*
Ammo
*/

float	WEAPON_BIG2	= 1;	// spawnflags: large box

// self.weapon holds the ammo type: 1 shells, 2 nails, 3 rockets, 4 cells; self.aflag the amount.
void() ammo_touch =
{
	local entity stemp;
	local float best;

	if (other.classname != "player")
		return;
	if (other.health <= 0)
		return;

	// remember the best weapon before the ammo is added
	stemp = self;
	self = other;
	best = W_BestWeapon ();
	self = stemp;

	if (self.weapon == 1)
	{
		if (other.ammo_shells >= 100)
			return;
		other.ammo_shells = other.ammo_shells + self.aflag;
	}
	else if (self.weapon == 2)
	{
		if (other.ammo_nails >= 200)
			return;
		other.ammo_nails = other.ammo_nails + self.aflag;
	}
	else if (self.weapon == 3)
	{
		if (other.ammo_rockets >= 100)
			return;
		other.ammo_rockets = other.ammo_rockets + self.aflag;
	}
	else if (self.weapon == 4)
	{
		if (other.ammo_cells >= 100)
			return;
		other.ammo_cells = other.ammo_cells + self.aflag;
	}

	Ammo_ClampToMax (other);

	sprint (other, "You got the ");
	sprint (other, self.netname);
	sprint (other, "\n");

	sound (other, CHAN_ITEM, "weapons/lock4.wav", 1, ATTN_NORM);
	Item_Flash (other);

	// a player holding his best weapon moves up if the new ammo makes a better one usable
	stemp = self;
	self = other;
	if (self.weapon == best)
		self.weapon = W_BestWeapon ();
	W_SetCurrentAmmo ();
	self = stemp;

	Item_TakeAway (30);

	activator = other;
	SUB_UseTargets ();
};

void() item_shells =
{
	self.touch = ammo_touch;
	if (self.spawnflags & WEAPON_BIG2)
	{
		precache_model ("maps/b_shell1.bsp");
		setmodel (self, "maps/b_shell1.bsp");
		self.aflag = 40;
	}
	else
	{
		precache_model ("maps/b_shell0.bsp");
		setmodel (self, "maps/b_shell0.bsp");
		self.aflag = 20;
	}
	self.weapon = 1;
	self.netname = "shells";
	setsize (self, '0 0 0', '32 32 56');
	StartItem ();
};

void() item_spikes =
{
	self.touch = ammo_touch;
	if (self.spawnflags & WEAPON_BIG2)
	{
		precache_model ("maps/b_nail1.bsp");
		setmodel (self, "maps/b_nail1.bsp");
		self.aflag = 50;
	}
	else
	{
		precache_model ("maps/b_nail0.bsp");
		setmodel (self, "maps/b_nail0.bsp");
		self.aflag = 25;
	}
	self.weapon = 2;
	self.netname = "nails";
	setsize (self, '0 0 0', '32 32 56');
	StartItem ();
};

void() item_rockets =
{
	self.touch = ammo_touch;
	if (self.spawnflags & WEAPON_BIG2)
	{
		precache_model ("maps/b_rock1.bsp");
		setmodel (self, "maps/b_rock1.bsp");
		self.aflag = 10;
	}
	else
	{
		precache_model ("maps/b_rock0.bsp");
		setmodel (self, "maps/b_rock0.bsp");
		self.aflag = 5;
	}
	self.weapon = 3;
	self.netname = "rockets";
	setsize (self, '0 0 0', '32 32 56');
	StartItem ();
};

void() item_cells =
{
	self.touch = ammo_touch;
	if (self.spawnflags & WEAPON_BIG2)
	{
		precache_model ("maps/b_batt1.bsp");
		setmodel (self, "maps/b_batt1.bsp");
		self.aflag = 12;
	}
	else
	{
		precache_model ("maps/b_batt0.bsp");
		setmodel (self, "maps/b_batt0.bsp");
		self.aflag = 6;
	}
	self.weapon = 4;
	self.netname = "cells";
	setsize (self, '0 0 0', '32 32 56');
	StartItem ();
};

/*
Weapons
*/

void() weapon_touch =
{
	local entity stemp;
	local float new, leave;

	if (!(other.flags & FL_CLIENT))
		return;
	if (other.health <= 0)
		return;

	// coop and deathmatch 2 keep weapons in place; each player can take a weapon only once
	if (coop || deathmatch == 2)
		leave = TRUE;
	else
		leave = FALSE;

	if (leave && (other.items & self.weapon))
		return;

	new = self.weapon;
	if (new == IT_SUPER_SHOTGUN)
		other.ammo_shells = other.ammo_shells + 5;
	else if (new == IT_NAILGUN || new == IT_SUPER_NAILGUN)
		other.ammo_nails = other.ammo_nails + 30;
	else if (new == IT_GRENADE_LAUNCHER || new == IT_ROCKET_LAUNCHER)
		other.ammo_rockets = other.ammo_rockets + 5;
	else if (new == IT_LIGHTNING)
		other.ammo_cells = other.ammo_cells + 15;

	sprint (other, "You got the ");
	sprint (other, self.netname);
	sprint (other, "\n");

	sound (other, CHAN_ITEM, "weapons/pkup.wav", 1, ATTN_NORM);
	Item_Flash (other);

	Ammo_ClampToMax (other);
	other.items = other.items | new;

	// single player always takes the new weapon, deathmatch only an upgrade
	stemp = self;
	self = other;
	if (!deathmatch)
		self.weapon = new;
	else
		Weapon_SwitchOnPickup (new);
	W_SetCurrentAmmo ();
	self = stemp;

	if (leave)
		return;

	Item_TakeAway (30);

	activator = other;
	SUB_UseTargets ();
};

void() weapon_supershotgun =
{
	precache_model ("progs/g_shot.mdl");
	setmodel (self, "progs/g_shot.mdl");
	self.weapon = IT_SUPER_SHOTGUN;
	self.netname = W_WeaponName (self.weapon);
	self.touch = weapon_touch;
	setsize (self, '-16 -16 0', '16 16 56');
	StartItem ();
};

void() weapon_nailgun =
{
	precache_model ("progs/g_nail.mdl");
	setmodel (self, "progs/g_nail.mdl");
	self.weapon = IT_NAILGUN;
	self.netname = W_WeaponName (self.weapon);
	self.touch = weapon_touch;
	setsize (self, '-16 -16 0', '16 16 56');
	StartItem ();
};

void() weapon_supernailgun =
{
	precache_model ("progs/g_nail2.mdl");
	setmodel (self, "progs/g_nail2.mdl");
	self.weapon = IT_SUPER_NAILGUN;
	self.netname = W_WeaponName (self.weapon);
	self.touch = weapon_touch;
	setsize (self, '-16 -16 0', '16 16 56');
	StartItem ();
};

void() weapon_grenadelauncher =
{
	precache_model ("progs/g_rock.mdl");
	setmodel (self, "progs/g_rock.mdl");
	self.weapon = IT_GRENADE_LAUNCHER;
	self.netname = W_WeaponName (self.weapon);
	self.touch = weapon_touch;
	setsize (self, '-16 -16 0', '16 16 56');
	StartItem ();
};

void() weapon_rocketlauncher =
{
	precache_model ("progs/g_rock2.mdl");
	setmodel (self, "progs/g_rock2.mdl");
	self.weapon = IT_ROCKET_LAUNCHER;
	self.netname = W_WeaponName (self.weapon);
	self.touch = weapon_touch;
	setsize (self, '-16 -16 0', '16 16 56');
	StartItem ();
};

void() weapon_lightning =
{
	precache_model ("progs/g_light.mdl");
	setmodel (self, "progs/g_light.mdl");
	self.weapon = IT_LIGHTNING;
	self.netname = W_WeaponName (self.weapon);
	self.touch = weapon_touch;
	setsize (self, '-16 -16 0', '16 16 56');
	StartItem ();
};

/*
Keys: the model, name and sound depend on world.worldtype.
*/

void() key_touch =
{
	if (other.classname != "player")
		return;
	if (other.health <= 0)
		return;
	if (other.items & self.items)
		return;	// already carried

	sprint (other, "You got the ");
	sprint (other, self.netname);
	sprint (other, "\n");

	sound (other, CHAN_ITEM, self.noise, 1, ATTN_NORM);
	Item_Flash (other);
	other.items = other.items | self.items;

	// in coop every player needs his own copy, so the key stays
	if (!coop)
	{
		self.solid = SOLID_NOT;
		self.model = string_null;
	}

	activator = other;
	SUB_UseTargets ();
};

// Sound and size shared by both keys.
void() key_setsounds =
{
	if (world.worldtype == WORLDTYPE_METAL)
		self.noise = "misc/runekey.wav";
	else if (world.worldtype == WORLDTYPE_BASE)
		self.noise = "misc/basekey.wav";
	else
		self.noise = "misc/medkey.wav";
	precache_sound (self.noise);
	setsize (self, '-16 -16 -24', '16 16 32');
	self.touch = key_touch;
	StartItem ();
};

void() item_key1 =
{
	if (world.worldtype == WORLDTYPE_METAL)
	{
		self.mdl = "progs/m_s_key.mdl";
		self.netname = "silver runekey";
	}
	else if (world.worldtype == WORLDTYPE_BASE)
	{
		self.mdl = "progs/b_s_key.mdl";
		self.netname = "silver keycard";
	}
	else
	{
		self.mdl = "progs/w_s_key.mdl";
		self.netname = "silver key";
	}
	precache_model (self.mdl);
	setmodel (self, self.mdl);
	self.items = IT_KEY1;
	key_setsounds ();
};

void() item_key2 =
{
	if (world.worldtype == WORLDTYPE_METAL)
	{
		self.mdl = "progs/m_g_key.mdl";
		self.netname = "gold runekey";
	}
	else if (world.worldtype == WORLDTYPE_BASE)
	{
		self.mdl = "progs/b_g_key.mdl";
		self.netname = "gold keycard";
	}
	else
	{
		self.mdl = "progs/w_g_key.mdl";
		self.netname = "gold key";
	}
	precache_model (self.mdl);
	setmodel (self, self.mdl);
	self.items = IT_KEY2;
	key_setsounds ();
};

/*
Sigil: the end-of-episode rune. Its spawnflags (1, 2, 4, 8) go into serverflags,
which survive level changes and are shown on the status bar by the engine.
*/

void() sigil_touch =
{
	if (other.classname != "player")
		return;
	if (other.health <= 0)
		return;

	centerprint (other, "The rune is yours!");

	sound (other, CHAN_ITEM, self.noise, 1, ATTN_NORM);
	Item_Flash (other);
	self.solid = SOLID_NOT;
	self.model = string_null;
	serverflags = serverflags | (self.spawnflags & (SFL_EPISODE_1 | SFL_EPISODE_2 | SFL_EPISODE_3 | SFL_EPISODE_4));
	self.classname = "";	// no longer a rune for anything searching by classname

	activator = other;
	SUB_UseTargets ();
};

void() item_sigil =
{
	if (!self.spawnflags)
		objerror ("no spawnflags");

	precache_sound ("misc/runekey.wav");
	self.noise = "misc/runekey.wav";

	if (self.spawnflags & SFL_EPISODE_1)
		self.mdl = "progs/end1.mdl";
	else if (self.spawnflags & SFL_EPISODE_2)
		self.mdl = "progs/end2.mdl";
	else if (self.spawnflags & SFL_EPISODE_3)
		self.mdl = "progs/end3.mdl";
	else
		self.mdl = "progs/end4.mdl";
	precache_model (self.mdl);
	setmodel (self, self.mdl);

	self.touch = sigil_touch;
	setsize (self, '-16 -16 -24', '16 16 32');
	StartItem ();
};

/*
Artifacts: 30 seconds each; timers and warnings run in CheckPowerups (powerups.qc).
*/

void() powerup_touch =
{
	if (other.classname != "player")
		return;
	if (other.health <= 0)
		return;

	sprint (other, "You got the ");
	sprint (other, self.netname);
	sprint (other, "\n");

	if (deathmatch)
	{
		// the strongest ones come back much later
		self.mdl = self.model;
		if (self.classname == "item_artifact_invulnerability" || self.classname == "item_artifact_invisibility")
			self.nextthink = time + 60 * 5;
		else
			self.nextthink = time + 60;
		self.think = SUB_regen;
	}

	sound (other, CHAN_VOICE, self.noise, 1, ATTN_NORM);
	Item_Flash (other);
	self.solid = SOLID_NOT;
	other.items = other.items | self.items;
	self.model = string_null;

	if (self.classname == "item_artifact_envirosuit")
	{
		other.rad_time = 1;
		other.radsuit_finished = time + 30;
	}
	else if (self.classname == "item_artifact_invulnerability")
	{
		other.invincible_time = 1;
		other.invincible_finished = time + 30;
	}
	else if (self.classname == "item_artifact_invisibility")
	{
		other.invisible_time = 1;
		other.invisible_finished = time + 30;
	}
	else if (self.classname == "item_artifact_super_damage")
	{
		other.super_time = 1;
		other.super_damage_finished = time + 30;
	}

	activator = other;
	SUB_UseTargets ();
};

void() item_artifact_invulnerability =
{
	self.touch = powerup_touch;
	precache_model ("progs/invulner.mdl");
	precache_sound ("items/protect.wav");
	precache_sound ("items/protect2.wav");
	precache_sound ("items/protect3.wav");
	self.noise = "items/protect.wav";
	setmodel (self, "progs/invulner.mdl");
	self.netname = "Pentagram of Protection";
	self.items = IT_INVULNERABILITY;
	setsize (self, '-16 -16 -24', '16 16 32');
	StartItem ();
};

void() item_artifact_envirosuit =
{
	self.touch = powerup_touch;
	precache_model ("progs/suit.mdl");
	precache_sound ("items/suit.wav");
	precache_sound ("items/suit2.wav");
	self.noise = "items/suit.wav";
	setmodel (self, "progs/suit.mdl");
	self.netname = "Biosuit";
	self.items = IT_SUIT;
	setsize (self, '-16 -16 -24', '16 16 32');
	StartItem ();
};

void() item_artifact_invisibility =
{
	self.touch = powerup_touch;
	precache_model ("progs/invisibl.mdl");
	precache_sound ("items/inv1.wav");
	precache_sound ("items/inv2.wav");
	precache_sound ("items/inv3.wav");
	self.noise = "items/inv1.wav";
	setmodel (self, "progs/invisibl.mdl");
	self.netname = "Ring of Shadows";
	self.items = IT_INVISIBILITY;
	setsize (self, '-16 -16 -24', '16 16 32');
	StartItem ();
};

void() item_artifact_super_damage =
{
	self.touch = powerup_touch;
	precache_model ("progs/quaddama.mdl");
	precache_sound ("items/damage.wav");
	precache_sound ("items/damage2.wav");
	precache_sound ("items/damage3.wav");
	self.noise = "items/damage.wav";
	setmodel (self, "progs/quaddama.mdl");
	self.netname = "Quad Damage";
	self.items = IT_QUAD;
	setsize (self, '-16 -16 -24', '16 16 32');
	StartItem ();
};

/*
Backpacks: dropped by dying players (coop/deathmatch) and by monsters that set their ammo first.
*/

void() BackpackTouch =
{
	local entity stemp;
	local float new, acount;

	if (other.classname != "player")
		return;
	if (other.health <= 0)
		return;

	other.ammo_shells = other.ammo_shells + self.ammo_shells;
	other.ammo_nails = other.ammo_nails + self.ammo_nails;
	other.ammo_rockets = other.ammo_rockets + self.ammo_rockets;
	other.ammo_cells = other.ammo_cells + self.ammo_cells;

	new = self.items;
	if (!new)
		new = other.weapon;
	other.items = other.items | new;

	Ammo_ClampToMax (other);

	sprint (other, "You get ");
	acount = 0;
	if (self.netname)
	{
		sprint (other, "the ");
		sprint (other, self.netname);
		acount = 1;
	}
	if (self.ammo_shells)
	{
		if (acount)
			sprint (other, ", ");
		acount = 1;
		sprint (other, ftos (self.ammo_shells));
		sprint (other, " shells");
	}
	if (self.ammo_nails)
	{
		if (acount)
			sprint (other, ", ");
		acount = 1;
		sprint (other, ftos (self.ammo_nails));
		sprint (other, " nails");
	}
	if (self.ammo_rockets)
	{
		if (acount)
			sprint (other, ", ");
		acount = 1;
		sprint (other, ftos (self.ammo_rockets));
		sprint (other, " rockets");
	}
	if (self.ammo_cells)
	{
		if (acount)
			sprint (other, ", ");
		acount = 1;
		sprint (other, ftos (self.ammo_cells));
		sprint (other, " cells");
	}
	sprint (other, "\n");

	sound (other, CHAN_ITEM, "weapons/lock4.wav", 1, ATTN_NORM);
	Item_Flash (other);

	stemp = self;
	remove (self);

	self = other;
	if (!deathmatch)
		self.weapon = new;
	else
		Weapon_SwitchOnPickup (new);
	W_SetCurrentAmmo ();
	self = stemp;	// the engine expects self back after the touch, even when removed
};

void() DropBackpack =
{
	local entity item;

	if (!(self.ammo_shells + self.ammo_nails + self.ammo_rockets + self.ammo_cells))
		return;	// nothing in it

	item = spawn ();
	item.origin = self.origin - '0 0 24';

	// players drop their current weapon too, the axe and shotgun everybody has
	if (self.weapon != IT_AXE && self.weapon != IT_SHOTGUN)
	{
		item.items = self.weapon;
		item.netname = W_WeaponName (self.weapon);
	}

	item.ammo_shells = self.ammo_shells;
	item.ammo_nails = self.ammo_nails;
	item.ammo_rockets = self.ammo_rockets;
	item.ammo_cells = self.ammo_cells;

	item.velocity_z = 300;
	item.velocity_x = -100 + (random() * 200);
	item.velocity_y = -100 + (random() * 200);

	item.flags = FL_ITEM;
	item.solid = SOLID_TRIGGER;
	item.movetype = MOVETYPE_TOSS;
	item.classname = "item_backpack";
	setmodel (item, "progs/backpack.mdl");
	setsize (item, '-16 -16 0', '16 16 56');
	item.touch = BackpackTouch;

	item.nextthink = time + 120;	// unclaimed backpacks vanish after two minutes
	item.think = SUB_Remove;
};
