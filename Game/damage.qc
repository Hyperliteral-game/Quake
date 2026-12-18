.float watermove_inside; // last liquid contents the player was in, so enter/leave sounds play once

// Random number in -1..1, used to scatter gibs
float() Damage_CRandom =
{
	return 2 * (random() - 0.5);
};

void(entity targ, entity attacker) Killed =
{
	local entity oself;

	oself = self;
	self = targ;

	// Shootable world brushes (buttons, doors) only run their trigger,
	// they are not creatures and must not count as kills or print obituaries.
	// Players are MOVETYPE_NONE too (movement is gamecode), so they are excluded here.
	if (!(self.flags & (FL_CLIENT | FL_MONSTER)) && (self.movetype == MOVETYPE_PUSH || self.movetype == MOVETYPE_NONE))
	{
		self.th_die ();
		self = oself;
		return;
	}

	self.enemy = attacker;

	if (self.health < -99)
		self.health = -99; // don't let sbar look bad if a player

	if (self.flags & FL_MONSTER)
	{
		killed_monsters = killed_monsters + 1;
		WriteByte (MSG_ALL, SVC_KILLEDMONSTER); // the engine counts kills for the HUD from this message

		// Dead monsters fall and sink instead of hovering
		self.flags = self.flags - (self.flags & (FL_FLY | FL_SWIM));

		// Maps hang doors and relays on monster deaths, fire them before the death animation
		if (self.target != "")
		{
			activator = attacker;
			SUB_UseTargets ();
		}
	}

	ClientObituary (self, attacker);

	self.takedamage = DAMAGE_NO;
	self.touch = SUB_Null;
	self.th_die (); // self must be targ for th_die
	self = oself;
};

void(entity targ, entity inflictor, entity attacker, float damage) T_Damage = {
    local	vector	dir;
    local	entity	oldself;
    local       float   save;
    local       float   take;
    if (!targ.takedamage)
        return;

    damage_attacker = attacker;

    // Quad damage multiplies everything the attacker deals
    if (attacker.super_damage_finished > time)
        damage = damage * 4;

    // Invulnerability ignores everything except a telefrag, which must always win
    if (targ.invincible_finished >= time && damage < 50000)
    {
        if (targ.invincible_sound < time)
        {
            sound (targ, CHAN_ITEM, "items/protect3.wav", 1, ATTN_NORM);
            targ.invincible_sound = time + 2;
        }
        return;
    }

    // Knockback: players move in the gamecode (MOVETYPE_NONE), so they are matched by FL_CLIENT
    if ( (inflictor != world) && ((targ.flags & FL_CLIENT) || (targ.movetype == MOVETYPE_WALK)) )
    {
        dir = targ.origin - (inflictor.absmin + inflictor.absmax) * 0.5;
        dir = normalize(dir);
        targ.velocity = targ.velocity + dir*damage*8;
        // An upward push must leave the ground or the ground friction cancels it
        if (targ.velocity_z > 0)
            targ.flags = targ.flags - (targ.flags & FL_ONGROUND);
    }
        save = ceil(targ.armortype*damage);
        if (save >= targ.armorvalue)
        {
                save = targ.armorvalue;
                targ.armortype = 0; // lost all armor
                targ.items = targ.items - (targ.items & (IT_ARMOR1 | IT_ARMOR2 | IT_ARMOR3));
        }

        targ.armorvalue = targ.armorvalue - save;
        take = ceil(damage-save);

// add to the damage total for clients, which will be sent as a single message at the end of the frame
    if (targ.flags & FL_CLIENT)
    {
        targ.dmg_take = targ.dmg_take + take;
        targ.dmg_save = targ.dmg_save + save;
        targ.dmg_inflictor = inflictor;
    }

// check for godmode
    if (targ.flags & FL_GODMODE)
        return;

// team play damage avoidance (teamplay 2 lets teammates hurt each other, the frag penalty is in ClientObituary)
    if ( (teamplay == 1) && (targ.team > 0)&&(targ.team == attacker.team) )
        return;

// do the damage
    targ.health = targ.health - take;
    if (targ.health <= 0)
    {
        Killed (targ, attacker);
        return;
    }
// react to the damage
    oldself = self;
    self = targ;
    if (self.th_pain)
        self.th_pain (attacker, take);
    self = oldself;
};

// True when a straight line reaches targ from the inflictor, so explosions do not hurt through walls
float(entity targ, entity inflictor) CanDamage =
{
	// Brush entities have their origin at the map origin, aim at the middle of their bounds
	if (targ.movetype == MOVETYPE_PUSH)
	{
		traceline (inflictor.origin, (targ.absmin + targ.absmax) * 0.5, TRUE, self);
		if (trace_fraction == 1)
			return TRUE;
		if (trace_ent == targ)
			return TRUE;
		return FALSE;
	}

	// Try the centre, then four points around it so a partly covered target is still hit
	traceline (inflictor.origin, targ.origin, TRUE, self);
	if (trace_fraction == 1)
		return TRUE;
	traceline (inflictor.origin, targ.origin + '15 15 0', TRUE, self);
	if (trace_fraction == 1)
		return TRUE;
	traceline (inflictor.origin, targ.origin + '-15 -15 0', TRUE, self);
	if (trace_fraction == 1)
		return TRUE;
	traceline (inflictor.origin, targ.origin + '-15 15 0', TRUE, self);
	if (trace_fraction == 1)
		return TRUE;
	traceline (inflictor.origin, targ.origin + '15 -15 0', TRUE, self);
	if (trace_fraction == 1)
		return TRUE;

	return FALSE;
};

// Explosion: damage falls off by half a point per unit from the blast to the target centre
void(entity inflictor, entity attacker, float damage, entity ignore) T_RadiusDamage =
{
	local float points;
	local entity head;
	local vector org;

	head = findradius (inflictor.origin, damage + 40);
	while (head)
	{
		if (head != ignore && head.takedamage)
		{
			org = head.origin + (head.mins + head.maxs) * 0.5;
			points = 0.5 * vlen (inflictor.origin - org);
			if (points < 0)
				points = 0;
			points = damage - points;
			if (head == attacker)
				points = points * 0.5; // own explosions hurt less, so rocket jumps are possible
			if (points > 0)
			{
				if (CanDamage (head, inflictor))
				{
					// the shambler shrugs off half of any blast
					if (head.classname == "monster_shambler")
						T_Damage (head, inflictor, attacker, points * 0.5);
					else
						T_Damage (head, inflictor, attacker, points);
				}
			}
		}
		head = head.chain;
	}
};

// Area damage centred on the attacker itself (no projectile entity exists)
void(entity attacker, float damage) T_BeamDamage =
{
	local float points;
	local entity head;

	head = findradius (attacker.origin, damage + 40);
	while (head)
	{
		if (head.takedamage)
		{
			points = 0.5 * vlen (attacker.origin - head.origin);
			if (points < 0)
				points = 0;
			points = damage - points;
			if (head == attacker)
				points = points * 0.5;
			if (points > 0)
			{
				if (CanDamage (head, attacker))
					T_Damage (head, attacker, attacker, points);
			}
		}
		head = head.chain;
	}
};

// Gib speed grows with how far below zero health went (dm is the final health, a negative number)
vector(float dm) VelocityForDamage =
{
	local vector v;

	v_x = 100 * Damage_CRandom();
	v_y = 100 * Damage_CRandom();
	v_z = 200 + 100 * random();

	if (dm > -50)
		v = v * 0.7;
	else if (dm > -200)
		v = v * 2;
	else
		v = v * 10;

	return v;
};

void(string gibname, float dm) ThrowGib =
{
	local entity gib;

	gib = spawn();
	gib.classname = "gib";
	gib.origin = self.origin;
	setmodel (gib, gibname);
	setsize (gib, '0 0 0', '0 0 0');
	gib.velocity = VelocityForDamage (dm);
	gib.movetype = MOVETYPE_BOUNCE;
	gib.solid = SOLID_NOT;
	gib.avelocity_x = random() * 600;
	gib.avelocity_y = random() * 600;
	gib.avelocity_z = random() * 600;
	gib.think = SUB_Remove;
	gib.ltime = time;
	gib.nextthink = time + 10 + random() * 10; // gibs stay 10 to 20 seconds
	gib.frame = 0;
	gib.flags = 0;
};

// The dying entity itself becomes the head, so its corpse disappears in the gib burst
void(string gibname, float dm) ThrowHead =
{
	setmodel (self, gibname);
	self.frame = 0;
	self.nextthink = -1;
	self.movetype = MOVETYPE_BOUNCE;
	self.takedamage = DAMAGE_NO;
	self.solid = SOLID_NOT;
	self.view_ofs = '0 0 8';
	setsize (self, '-16 -16 0', '16 16 56');
	self.velocity = VelocityForDamage (dm);
	self.origin_z = self.origin_z - 24;
	self.flags = self.flags - (self.flags & FL_ONGROUND);
	self.avelocity = Damage_CRandom() * '0 600 0';
};

// Enter/leave sounds for liquids, played once per transition
void() WaterMove_Sounds =
{
	if (!self.waterlevel)
	{
		if (self.watermove_inside)
		{
			sound (self, CHAN_BODY, "player/h2ojump.wav", 1, ATTN_NORM);
			self.watermove_inside = 0;
		}
		return;
	}

	if (self.watermove_inside)
		return;

	if (self.watertype == CONTENT_LAVA)
		sound (self, CHAN_BODY, "player/inlava.wav", 1, ATTN_NORM);
	else if (self.watertype == CONTENT_WATER)
		sound (self, CHAN_BODY, "player/inh2o.wav", 1, ATTN_NORM);
	else if (self.watertype == CONTENT_SLIME)
		sound (self, CHAN_BODY, "player/slmbrn2.wav", 1, ATTN_NORM);
	self.watermove_inside = 1;
};

void() WaterMove = {
    if (self.movetype == MOVETYPE_NOCLIP)
        return;
    if (self.health < 0)
        return;

    WaterMove_Sounds ();

    // The biosuit carries its own air
    if (self.radsuit_finished > time)
        self.air_finished = time + 12;

    if (self.waterlevel != 3)
    {
        // Gasp when surfacing after holding the breath for a while
        if (self.air_finished < time)
            sound (self, CHAN_VOICE, "player/gasp2.wav", 1, ATTN_NORM);
        else if (self.air_finished < time + 9)
            sound (self, CHAN_VOICE, "player/gasp1.wav", 1, ATTN_NORM);
        self.air_finished = time + 12;
        self.dmg = 2;
    }
    else if (self.air_finished < time && self.pain_finished < time)
    { // drown!
        self.dmg = self.dmg + 2;
        if (self.dmg > 15)
            self.dmg = 10;
        self.deathtype = "water"; // read by ClientObituary if this kills
        T_Damage (self, world, world, self.dmg);
        self.deathtype = string_null;
        self.pain_finished = time + 1;
    }
    if (self.watertype == CONTENT_LAVA && self.dmgtime < time)
    { // do damage
        self.dmgtime = time + 0.2;
        self.deathtype = "lava";
        T_Damage (self, world, world, 6*self.waterlevel);
        self.deathtype = string_null;
    }
    else if (self.watertype == CONTENT_SLIME && self.dmgtime < time)
    { // do damage, the biosuit protects from slime
        self.dmgtime = time + 1;
        if (self.radsuit_finished < time)
        {
            self.deathtype = "slime";
            T_Damage (self, world, world, 4*self.waterlevel);
            self.deathtype = string_null;
        }
    }
};
