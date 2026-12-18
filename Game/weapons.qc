// Weaponry: the eight player weapons, their projectiles and the shared hit effects.
// Damage values are always the base values; quad damage is applied inside T_Damage.

void() PlayerAttackAnim;	// player.qc
void() Powerup_QuadFireSound;	// powerups.qc

.float	wframe_end;		// last view model frame of the current shot, 0 = hold the frame
.float	nail_side;		// alternates the nailgun barrel offset
.float	lightning_time;		// last thunderbolt frame, to play the start sound only once per burst
.float	lightning_sound;	// next time the looping hit sound may restart

// Random value in -1..1; named for this file so it never clashes with another file's helper.
float() W_CRandom =
{
	return 2 * (random() - 0.5);
};

void() W_Precache =
{
	// view models, the axe and shotgun are already precached by worldspawn
	precache_model ("progs/v_shot2.mdl");
	precache_model ("progs/v_nail.mdl");
	precache_model ("progs/v_nail2.mdl");
	precache_model ("progs/v_rock.mdl");
	precache_model ("progs/v_rock2.mdl");
	precache_model ("progs/v_light.mdl");

	// projectiles and effects spawned while playing
	precache_model ("progs/spike.mdl");
	precache_model ("progs/s_spike.mdl");
	precache_model ("progs/grenade.mdl");
	precache_model ("progs/missile.mdl");
	precache_model ("progs/s_explod.spr");
	precache_model ("progs/backpack.mdl");
	precache_model ("progs/eyes.mdl");	// invisible player
	precache_model ("progs/h_player.mdl");	// player gibs
	precache_model ("progs/gib1.mdl");
	precache_model ("progs/gib2.mdl");
	precache_model ("progs/gib3.mdl");

	precache_sound ("weapons/r_exp3.wav");	// explosion
	precache_sound ("weapons/rocket1i.wav");	// nailgun
	precache_sound ("weapons/sgun1.wav");	// rocket launcher
	precache_sound ("weapons/shotgn2.wav");	// super shotgun
	precache_sound ("weapons/spike2.wav");	// super nailgun
	precache_sound ("weapons/grenade.wav");	// grenade launcher
	precache_sound ("weapons/bounce.wav");	// grenade bounce
	precache_sound ("weapons/lhit.wav");	// thunderbolt loop
	precache_sound ("weapons/lstart.wav");	// thunderbolt start
	precache_sound ("weapons/tink1.wav");	// spike hitting a wall
	precache_sound ("weapons/ric1.wav");
	precache_sound ("weapons/ric2.wav");
	precache_sound ("weapons/ric3.wav");
	precache_sound ("weapons/lock4.wav");	// ammo pickup
	precache_sound ("weapons/pkup.wav");	// weapon pickup
	precache_sound ("misc/power.wav");	// thunderbolt discharge
	precache_sound ("player/axhit1.wav");	// axe hits flesh
	precache_sound ("player/axhit2.wav");	// axe hits a wall
	precache_sound ("player/gib.wav");
	precache_sound ("player/udeath.wav");
	precache_sound ("player/teledth1.wav");
	precache_sound ("items/damage3.wav");	// quad firing
};

// Name shown when a weapon is picked up or dropped in a backpack.
string(float weap) W_WeaponName =
{
	if (weap == IT_AXE)			return "Axe";
	if (weap == IT_SHOTGUN)			return "Shotgun";
	if (weap == IT_SUPER_SHOTGUN)		return "Double-barrelled Shotgun";
	if (weap == IT_NAILGUN)			return "Nailgun";
	if (weap == IT_SUPER_NAILGUN)		return "Super Nailgun";
	if (weap == IT_GRENADE_LAUNCHER)	return "Grenade Launcher";
	if (weap == IT_ROCKET_LAUNCHER)		return "Rocket Launcher";
	if (weap == IT_LIGHTNING)		return "Thunderbolt";
	return string_null;
};

void() W_SetCurrentAmmo =
{
	self.weaponframe = 0;
	self.wframe_end = 0;

	// the status bar highlights the ammo type from these bits
	self.items = self.items - (self.items & (IT_SHELLS | IT_NAILS | IT_ROCKETS | IT_CELLS));

	if (self.weapon == IT_AXE)
	{
		self.currentammo = 0;
		self.weaponmodel = "progs/v_axe.mdl";
	}
	else if (self.weapon == IT_SHOTGUN)
	{
		self.currentammo = self.ammo_shells;
		self.weaponmodel = "progs/v_shot.mdl";
		self.items = self.items | IT_SHELLS;
	}
	else if (self.weapon == IT_SUPER_SHOTGUN)
	{
		self.currentammo = self.ammo_shells;
		self.weaponmodel = "progs/v_shot2.mdl";
		self.items = self.items | IT_SHELLS;
	}
	else if (self.weapon == IT_NAILGUN)
	{
		self.currentammo = self.ammo_nails;
		self.weaponmodel = "progs/v_nail.mdl";
		self.items = self.items | IT_NAILS;
	}
	else if (self.weapon == IT_SUPER_NAILGUN)
	{
		self.currentammo = self.ammo_nails;
		self.weaponmodel = "progs/v_nail2.mdl";
		self.items = self.items | IT_NAILS;
	}
	else if (self.weapon == IT_GRENADE_LAUNCHER)
	{
		self.currentammo = self.ammo_rockets;
		self.weaponmodel = "progs/v_rock.mdl";
		self.items = self.items | IT_ROCKETS;
	}
	else if (self.weapon == IT_ROCKET_LAUNCHER)
	{
		self.currentammo = self.ammo_rockets;
		self.weaponmodel = "progs/v_rock2.mdl";
		self.items = self.items | IT_ROCKETS;
	}
	else if (self.weapon == IT_LIGHTNING)
	{
		self.currentammo = self.ammo_cells;
		self.weaponmodel = "progs/v_light.mdl";
		self.items = self.items | IT_CELLS;
	}
	else
	{
		self.currentammo = 0;
		self.weaponmodel = string_null;
	}
};

// TRUE when self owns the weapon and has enough ammo for at least one shot.
float(float weap) W_HasWeaponAndAmmo =
{
	if (!(self.items & weap))
		return FALSE;
	if (weap == IT_AXE)
		return TRUE;
	if (weap == IT_SHOTGUN)
		return self.ammo_shells >= 1;
	if (weap == IT_SUPER_SHOTGUN)
		return self.ammo_shells >= 2;
	if (weap == IT_NAILGUN)
		return self.ammo_nails >= 1;
	if (weap == IT_SUPER_NAILGUN)
		return self.ammo_nails >= 2;
	if (weap == IT_GRENADE_LAUNCHER || weap == IT_ROCKET_LAUNCHER)
		return self.ammo_rockets >= 1;
	if (weap == IT_LIGHTNING)
		return self.ammo_cells >= 1;
	return FALSE;
};

// Automatic choice when the current weapon runs dry or better ammo shows up.
// Explosive weapons are never chosen automatically so the player does not blow himself up.
float() W_BestWeapon =
{
	if (self.waterlevel <= 1 && W_HasWeaponAndAmmo (IT_LIGHTNING))
		return IT_LIGHTNING;
	if (W_HasWeaponAndAmmo (IT_SUPER_NAILGUN))
		return IT_SUPER_NAILGUN;
	if (W_HasWeaponAndAmmo (IT_SUPER_SHOTGUN))
		return IT_SUPER_SHOTGUN;
	if (W_HasWeaponAndAmmo (IT_NAILGUN))
		return IT_NAILGUN;
	if (W_HasWeaponAndAmmo (IT_SHOTGUN))
		return IT_SHOTGUN;
	return IT_AXE;
};

// Returns TRUE when the current weapon can fire, otherwise switches to the best one.
float() W_CheckNoAmmo =
{
	if (self.weapon == IT_AXE)
		return TRUE;
	if (self.currentammo > 0 && W_HasWeaponAndAmmo (self.weapon))
		return TRUE;
	// the super weapons still fire with a single unit, through their basic version
	if (self.weapon == IT_SUPER_SHOTGUN && self.ammo_shells >= 1)
		return TRUE;
	if (self.weapon == IT_SUPER_NAILGUN && self.ammo_nails >= 1)
		return TRUE;

	self.weapon = W_BestWeapon ();
	W_SetCurrentAmmo ();
	return FALSE;
};

void(float weap) W_ChangeWeapon =
{
	if (!(self.items & weap))
	{
		sprint(self, "no weapon.\n");
		return;
	}

	if (!W_HasWeaponAndAmmo (weap))
	{
		sprint(self, "not enough ammo.\n");
		return;
	}

	self.weapon = weap;
	W_SetCurrentAmmo();
};

// Weapon order used by the cycle impulses.
float(float weap) W_NextWeaponInOrder =
{
	if (weap == IT_AXE)			return IT_SHOTGUN;
	if (weap == IT_SHOTGUN)			return IT_SUPER_SHOTGUN;
	if (weap == IT_SUPER_SHOTGUN)		return IT_NAILGUN;
	if (weap == IT_NAILGUN)			return IT_SUPER_NAILGUN;
	if (weap == IT_SUPER_NAILGUN)		return IT_GRENADE_LAUNCHER;
	if (weap == IT_GRENADE_LAUNCHER)	return IT_ROCKET_LAUNCHER;
	if (weap == IT_ROCKET_LAUNCHER)		return IT_LIGHTNING;
	return IT_AXE;
};

float(float weap) W_PrevWeaponInOrder =
{
	if (weap == IT_LIGHTNING)		return IT_ROCKET_LAUNCHER;
	if (weap == IT_ROCKET_LAUNCHER)		return IT_GRENADE_LAUNCHER;
	if (weap == IT_GRENADE_LAUNCHER)	return IT_SUPER_NAILGUN;
	if (weap == IT_SUPER_NAILGUN)		return IT_NAILGUN;
	if (weap == IT_NAILGUN)			return IT_SUPER_SHOTGUN;
	if (weap == IT_SUPER_SHOTGUN)		return IT_SHOTGUN;
	if (weap == IT_SHOTGUN)			return IT_AXE;
	return IT_LIGHTNING;
};

// Next owned weapon with ammo; at most one full turn so an empty inventory cannot loop forever.
void() Weapon_CycleNext =
{
	local float weap, tries;

	self.impulse = 0;
	weap = self.weapon;
	tries = 0;
	while (tries < 8)
	{
		weap = W_NextWeaponInOrder (weap);
		if (W_HasWeaponAndAmmo (weap))
		{
			self.weapon = weap;
			W_SetCurrentAmmo ();
			return;
		}
		tries = tries + 1;
	}
};

void() Weapon_CyclePrevious =
{
	local float weap, tries;

	self.impulse = 0;
	weap = self.weapon;
	tries = 0;
	while (tries < 8)
	{
		weap = W_PrevWeaponInOrder (weap);
		if (W_HasWeaponAndAmmo (weap))
		{
			self.weapon = weap;
			W_SetCurrentAmmo ();
			return;
		}
		tries = tries + 1;
	}
};

// Called at the 10 Hz animation rate (SetClientFrame) to play the view model shot animation.
void() W_WeaponFrame =
{
	if (!self.weaponframe || !self.wframe_end)
		return;
	if (self.weaponframe < self.wframe_end)
		self.weaponframe = self.weaponframe + 1;
	else
	{
		self.weaponframe = 0;
		self.wframe_end = 0;
	}
};

// Starts a view model animation between two frames.
void(float first, float last) W_StartWeaponFrames =
{
	self.weaponframe = first;
	self.wframe_end = last;
};

/*
Hit effects
*/

void(vector org, vector vel, float damage) Blood_Spray =
{
	particle (org, vel * 0.1, 73, damage * 2);
};

// Blood direction for a projectile that just hit something: back out of the surface with some scatter.
vector() Impact_WallVelocity =
{
	local vector vel;

	vel = normalize (self.velocity);
	vel = normalize (vel + v_up * W_CRandom() * 0.5 + v_right * W_CRandom() * 0.5);
	vel = vel + 2 * trace_plane_normal;
	vel = vel * 200;
	return vel;
};

void(float damage) Impact_SpawnBlood =
{
	local vector vel;

	vel = Impact_WallVelocity () * 0.2;
	Blood_Spray (self.origin + vel * 0.01, vel, damage);
};

void(vector org, float effect) W_TempEntityAt =
{
	WriteByte (MSG_BROADCAST, SVC_TEMPENTITY);
	WriteByte (MSG_BROADCAST, effect);
	WriteCoord (MSG_BROADCAST, org_x);
	WriteCoord (MSG_BROADCAST, org_y);
	WriteCoord (MSG_BROADCAST, org_z);
};

/*
Multi-damage: pellets of one shot that hit the same target are summed and applied
as a single T_Damage, so armor, pain and knockback react once per shot.
*/

void() Bullets_ClearHits =
{
	bullets_hit_ent = world;
	bullets_hit_damage = 0;
};

void() Bullets_ApplyHits =
{
	if (!bullets_hit_ent)
		return;
	T_Damage (bullets_hit_ent, self, self, bullets_hit_damage);
};

void(entity hit, float damage) Bullets_AddHit =
{
	if (!hit)
		return;
	if (hit != bullets_hit_ent)
	{
		Bullets_ApplyHits ();
		bullets_hit_damage = damage;
		bullets_hit_ent = hit;
	}
	else
		bullets_hit_damage = bullets_hit_damage + damage;
};

// Effect and damage of one pellet whose trace already ran.
void(float damage, vector dir) Bullets_HitEffect =
{
	local vector vel, org;

	vel = normalize (dir + v_up * W_CRandom() + v_right * W_CRandom());
	vel = vel + 2 * trace_plane_normal;
	vel = vel * 200;

	org = trace_endpos - dir * 4;

	if (trace_ent.takedamage)
	{
		Blood_Spray (org, vel * 0.2, damage);
		Bullets_AddHit (trace_ent, damage);
	}
	else
		W_TempEntityAt (org, TE_GUNSHOT);
};

// Hitscan pellets for players and monsters; self is the shooter, 4 damage per pellet.
// Spread uses v_right/v_up from the shooter's view angles (zero for monsters, giving a level spread).
void(float shotcount, vector dir, vector spread) Bullets_Fire =
{
	local vector direction, src;

	makevectors (self.v_angle);

	src = self.origin + v_forward * 10;
	src_z = self.absmin_z + self.size_z * 0.7;

	Bullets_ClearHits ();
	while (shotcount > 0)
	{
		direction = dir + W_CRandom() * spread_x * v_right + W_CRandom() * spread_y * v_up;
		traceline (src, src + direction * 2048, FALSE, self);
		if (trace_fraction != 1.0)
			Bullets_HitEffect (4, direction);
		shotcount = shotcount - 1;
	}
	Bullets_ApplyHits ();
};

/*
Axe and shotguns
*/

void() W_FireAxe =
{
	local vector source;
	local vector org;

	makevectors(self.v_angle);
	source = self.origin + self.view_ofs;
	traceline(source, source + v_forward * 64, FALSE, self);

	if (trace_fraction == 1.0)
		return;

	org = trace_endpos - v_forward * 4;

	if (trace_ent.takedamage)
	{
		trace_ent.axhitme = 1;
		Blood_Spray (org, '0 0 0', 20);
		sound (self, CHAN_WEAPON, "player/axhit1.wav", 1, ATTN_NORM);
		T_Damage(trace_ent, self, self, 20);
	}
	else
	{
		sound (self, CHAN_WEAPON, "player/axhit2.wav", 1, ATTN_NORM);
		W_TempEntityAt (org, TE_GUNSHOT);
	}
};

void() W_FireShotgun =
{
	local vector dir;

	self.effects = self.effects | EF_MUZZLEFLASH;

	self.ammo_shells = self.ammo_shells - 1;
	self.currentammo = self.ammo_shells;
	self.punchangle_x = -2;

	sound(self, CHAN_WEAPON, "weapons/guncock.wav", 1, ATTN_NORM);

	makevectors(self.v_angle);
	dir = aim (self, 100000);
	Bullets_Fire (6, dir, '0.04 0.04 0');
};

void() W_FireSuperShotgun =
{
	local vector dir;

	// with a single shell left the double barrel fires like the normal shotgun
	if (self.ammo_shells < 2)
	{
		W_FireShotgun ();
		return;
	}

	self.effects = self.effects | EF_MUZZLEFLASH;

	self.ammo_shells = self.ammo_shells - 2;
	self.currentammo = self.ammo_shells;
	self.punchangle_x = -4;

	sound (self, CHAN_WEAPON, "weapons/shotgn2.wav", 1, ATTN_NORM);

	makevectors (self.v_angle);
	dir = aim (self, 100000);
	Bullets_Fire (14, dir, '0.14 0.08 0');
};

/*
Nails
*/

void(vector org, vector dir) launch_spike =
{
	newmis = spawn ();
	newmis.owner = self;
	newmis.movetype = MOVETYPE_FLYMISSILE;
	newmis.solid = SOLID_BBOX;
	newmis.classname = "spike";

	newmis.angles = vectoangles (dir);
	newmis.touch = spike_touch;
	newmis.think = SUB_Remove;
	newmis.nextthink = time + 6;	// nails that fly out of the level do not live forever

	setmodel (newmis, "progs/spike.mdl");
	setsize (newmis, VEC_ORIGIN, VEC_ORIGIN);
	setorigin (newmis, org);

	newmis.velocity = dir * 1000;
};

void() spike_touch =
{
	if (other == self.owner)
		return;
	if (other.solid == SOLID_TRIGGER)
		return;	// triggers are not walls
	if (pointcontents (self.origin) == CONTENT_SKY)
	{
		remove (self);
		return;
	}

	if (other.takedamage)
	{
		Impact_SpawnBlood (9);
		T_Damage (other, self, self.owner, 9);
	}
	else if (self.classname == "wizspike")
		W_TempEntityAt (self.origin, TE_WIZSPIKE);
	else if (self.classname == "knightspike")
		W_TempEntityAt (self.origin, TE_KNIGHTSPIKE);
	else
		W_TempEntityAt (self.origin, TE_SPIKE);

	remove (self);
};

void() superspike_touch =
{
	if (other == self.owner)
		return;
	if (other.solid == SOLID_TRIGGER)
		return;
	if (pointcontents (self.origin) == CONTENT_SKY)
	{
		remove (self);
		return;
	}

	if (other.takedamage)
	{
		Impact_SpawnBlood (18);
		T_Damage (other, self, self.owner, 18);
	}
	else
		W_TempEntityAt (self.origin, TE_SUPERSPIKE);

	remove (self);
};

void() W_FireSuperSpikes =
{
	local vector dir;

	sound (self, CHAN_WEAPON, "weapons/spike2.wav", 1, ATTN_NORM);
	self.ammo_nails = self.ammo_nails - 2;
	self.currentammo = self.ammo_nails;

	dir = aim (self, 1000);
	launch_spike (self.origin + '0 0 16', dir);
	newmis.touch = superspike_touch;
	setmodel (newmis, "progs/s_spike.mdl");
	setsize (newmis, VEC_ORIGIN, VEC_ORIGIN);

	self.punchangle_x = -2;
};

// Nailgun: the two barrels fire in turn, 4 units to each side of the view.
void() W_FireSpikes =
{
	local vector dir;
	local float offset;

	makevectors (self.v_angle);

	self.effects = self.effects | EF_MUZZLEFLASH;

	if (self.weapon == IT_SUPER_NAILGUN && self.ammo_nails >= 2)
	{
		W_FireSuperSpikes ();
		return;
	}

	sound (self, CHAN_WEAPON, "weapons/rocket1i.wav", 1, ATTN_NORM);
	self.ammo_nails = self.ammo_nails - 1;
	self.currentammo = self.ammo_nails;

	self.nail_side = !self.nail_side;
	if (self.nail_side)
		offset = 4;
	else
		offset = -4;

	dir = aim (self, 1000);
	launch_spike (self.origin + '0 0 16' + v_right * offset, dir);

	self.punchangle_x = -2;
};

/*
Explosives
*/

void() Explosion_Animate =
{
	self.frame = self.frame + 1;
	if (self.frame >= 6)	// s_explod.spr has six frames
	{
		remove (self);
		return;
	}
	self.nextthink = time + 0.1;
};

// self stops and plays the explosion sprite, then removes itself.
void() BecomeExplosion =
{
	self.movetype = MOVETYPE_NONE;
	self.velocity = '0 0 0';
	self.avelocity = '0 0 0';
	self.touch = SUB_Null;
	self.solid = SOLID_NOT;
	self.takedamage = DAMAGE_NO;
	setmodel (self, "progs/s_explod.spr");
	self.frame = 0;
	self.think = Explosion_Animate;
	self.nextthink = time + 0.1;
};

void() T_MissileTouch =
{
	local float damg;

	if (other == self.owner)
		return;	// don't explode on the shooter
	if (pointcontents (self.origin) == CONTENT_SKY)
	{
		remove (self);
		return;
	}
	// stop a second touch in the same frame from exploding twice
	self.touch = SUB_Null;

	damg = 100 + random() * 20;

	if (other.health)
	{
		if (other.classname == "monster_shambler")
			damg = damg * 0.5;	// shamblers resist explosions
		T_Damage (other, self, self.owner, damg);
	}

	// the direct target already took its share
	Damage_Radius (self, self.owner, 120, other);

	self.origin = self.origin - 8 * normalize (self.velocity);
	W_TempEntityAt (self.origin, TE_EXPLOSION);

	BecomeExplosion ();
};

void() W_FireRocket =
{
	local entity missile;

	self.ammo_rockets = self.ammo_rockets - 1;
	self.currentammo = self.ammo_rockets;

	sound (self, CHAN_WEAPON, "weapons/sgun1.wav", 1, ATTN_NORM);
	self.punchangle_x = -2;

	missile = spawn ();
	missile.owner = self;
	missile.movetype = MOVETYPE_FLYMISSILE;
	missile.solid = SOLID_BBOX;
	missile.classname = "missile";

	makevectors (self.v_angle);
	missile.velocity = aim (self, 1000);
	missile.velocity = missile.velocity * 1000;
	missile.angles = vectoangles (missile.velocity);

	missile.touch = T_MissileTouch;
	missile.nextthink = time + 5;
	missile.think = SUB_Remove;

	setmodel (missile, "progs/missile.mdl");
	setsize (missile, '0 0 0', '0 0 0');
	setorigin (missile, self.origin + v_forward * 8 + '0 0 16');
};

void() GrenadeExplode =
{
	Damage_Radius (self, self.owner, 120, world);

	W_TempEntityAt (self.origin, TE_EXPLOSION);

	BecomeExplosion ();
};

void() GrenadeTouch =
{
	if (other == self.owner)
		return;
	// direct hits on anything that can be aimed at explode at once
	if (other.takedamage == DAMAGE_AIM)
	{
		GrenadeExplode ();
		return;
	}
	sound (self, CHAN_WEAPON, "weapons/bounce.wav", 1, ATTN_NORM);
	if (self.velocity == '0 0 0')
		self.avelocity = '0 0 0';
};

void() W_FireGrenade =
{
	local entity missile;

	self.ammo_rockets = self.ammo_rockets - 1;
	self.currentammo = self.ammo_rockets;

	sound (self, CHAN_WEAPON, "weapons/grenade.wav", 1, ATTN_NORM);
	self.punchangle_x = -2;

	missile = spawn ();
	missile.owner = self;
	missile.movetype = MOVETYPE_BOUNCE;
	missile.solid = SOLID_BBOX;
	missile.classname = "grenade";

	makevectors (self.v_angle);
	if (self.v_angle_x)
		missile.velocity = v_forward * 600 + v_up * 200 + W_CRandom() * v_right * 10 + W_CRandom() * v_up * 10;
	else
	{
		missile.velocity = aim (self, 10000);
		missile.velocity = missile.velocity * 600;
		missile.velocity_z = 200;
	}

	missile.avelocity = '300 300 300';
	missile.angles = vectoangles (missile.velocity);

	missile.touch = GrenadeTouch;
	missile.nextthink = time + 2.5;
	missile.think = GrenadeExplode;

	setmodel (missile, "progs/grenade.mdl");
	setsize (missile, '0 0 0', '0 0 0');
	setorigin (missile, self.origin);
};

/*
Thunderbolt
*/

// Three parallel traces along the beam so it is about as wide as a player;
// every entity is hit at most once per call.
void(vector p1, vector p2, entity from, float damage) LightningDamage =
{
	local entity e1, e2;
	local vector f, side;

	// horizontal side vector of the beam, 16 units long
	f = p2 - p1;
	f_z = 0;
	f = normalize (f);
	side_x = 0 - f_y;
	side_y = f_x;
	side_z = 0;
	side = side * 16;

	e1 = e2 = world;

	traceline (p1, p2, FALSE, self);
	if (trace_ent.takedamage)
	{
		particle (trace_endpos, '0 0 100', 225, damage * 4);
		T_Damage (trace_ent, from, from, damage);
		// a client hit by a client's bolt is lifted off the ground
		if ((from.flags & FL_CLIENT) && (trace_ent.flags & FL_CLIENT))
		{
			trace_ent.velocity_z = trace_ent.velocity_z + 400;
			trace_ent.flags = trace_ent.flags - (trace_ent.flags & FL_ONGROUND);
		}
	}
	e1 = trace_ent;

	traceline (p1 + side, p2 + side, FALSE, self);
	if (trace_ent != e1 && trace_ent.takedamage)
	{
		particle (trace_endpos, '0 0 100', 225, damage * 4);
		T_Damage (trace_ent, from, from, damage);
	}
	e2 = trace_ent;

	traceline (p1 - side, p2 - side, FALSE, self);
	if (trace_ent != e1 && trace_ent != e2 && trace_ent.takedamage)
	{
		particle (trace_endpos, '0 0 100', 225, damage * 4);
		T_Damage (trace_ent, from, from, damage);
	}
};

void() W_FireLightning =
{
	local vector org;
	local float cells;

	// firing under water discharges every cell at once around the player
	if (self.waterlevel > 1)
	{
		cells = self.ammo_cells;
		self.ammo_cells = 0;
		W_SetCurrentAmmo ();
		sound (self, CHAN_WEAPON, "misc/power.wav", 1, ATTN_NORM);
		Damage_Radius (self, self, 35 * cells, world);
		return;
	}

	if (self.lightning_sound < time)
	{
		sound (self, CHAN_WEAPON, "weapons/lhit.wav", 1, ATTN_NORM);
		self.lightning_sound = time + 0.6;	// length of the looping sample
	}
	self.punchangle_x = -2;

	self.ammo_cells = self.ammo_cells - 1;
	self.currentammo = self.ammo_cells;

	makevectors (self.v_angle);
	org = self.origin + '0 0 16';

	traceline (org, org + v_forward * 600, TRUE, self);

	WriteByte (MSG_BROADCAST, SVC_TEMPENTITY);
	WriteByte (MSG_BROADCAST, TE_LIGHTNING2);
	WriteEntity (MSG_BROADCAST, self);
	WriteCoord (MSG_BROADCAST, org_x);
	WriteCoord (MSG_BROADCAST, org_y);
	WriteCoord (MSG_BROADCAST, org_z);
	WriteCoord (MSG_BROADCAST, trace_endpos_x);
	WriteCoord (MSG_BROADCAST, trace_endpos_y);
	WriteCoord (MSG_BROADCAST, trace_endpos_z);

	LightningDamage (self.origin, trace_endpos + v_forward * 4, self, 30);
};

void() W_Attack =
{
	if (time < self.attack_finished)
		return;

	if (!W_CheckNoAmmo ())
		return;

	makevectors (self.v_angle);
	self.show_hostile = time + 1;	// wakes up monsters that heard the shot

	Powerup_QuadFireSound ();
	PlayerAttackAnim ();

	if (self.weapon == IT_AXE)
	{
		sound(self, CHAN_WEAPON, "weapons/ax1.wav", 1, ATTN_NORM);
		W_FireAxe();
		// the axe has two swings
		if (random() < 0.5)
			W_StartWeaponFrames (1, 4);
		else
			W_StartWeaponFrames (5, 8);
		self.attack_finished = time + 0.5;
	}
	else if (self.weapon == IT_SHOTGUN)
	{
		W_FireShotgun();
		W_StartWeaponFrames (1, 6);
		self.attack_finished = time + 0.5;
	}
	else if (self.weapon == IT_SUPER_SHOTGUN)
	{
		W_FireSuperShotgun ();
		W_StartWeaponFrames (1, 6);
		self.attack_finished = time + 0.7;
	}
	else if (self.weapon == IT_NAILGUN || self.weapon == IT_SUPER_NAILGUN)
	{
		W_FireSpikes ();
		// the barrel turns one frame per nail while the trigger is held
		self.weaponframe = self.weaponframe + 1;
		if (self.weaponframe > 8)
			self.weaponframe = 1;
		self.wframe_end = 0;
		self.attack_finished = time + 0.1;
	}
	else if (self.weapon == IT_GRENADE_LAUNCHER)
	{
		W_FireGrenade ();
		W_StartWeaponFrames (1, 6);
		self.attack_finished = time + 0.6;
	}
	else if (self.weapon == IT_ROCKET_LAUNCHER)
	{
		W_FireRocket ();
		W_StartWeaponFrames (1, 6);
		self.attack_finished = time + 0.8;
	}
	else if (self.weapon == IT_LIGHTNING)
	{
		// the start sound plays once per burst, not on every bolt
		if (time > self.lightning_time + 0.2)
			sound (self, CHAN_AUTO, "weapons/lstart.wav", 1, ATTN_NORM);
		self.lightning_time = time;
		W_FireLightning ();
		self.weaponframe = self.weaponframe + 1;
		if (self.weaponframe > 4)
			self.weaponframe = 1;
		self.wframe_end = 0;
		self.attack_finished = time + 0.1;
	}
};
