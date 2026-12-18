// Ogre (fteqcc / gmqcc -std=fteqcc compatible)
//
// ogre.mdl frame ranges: stand 0-8, walk 9-24, run 25-32, swing 33-46,
// smash 47-60, shoot 61-66, pain 67-71, painb 72-74, painc 75-80,
// paind 81-96, paine 97-111, death 112-125, bdeath 126-135, pull 136-146

void() ogre_stand_frame =
{
	if (AI_SeqOffset() == 4 && random() < 0.2)
		sound(self, CHAN_VOICE, "ogre/ogidle.wav", 1, ATTN_IDLE);
	ai_stand();
};

void() ogre_stand = { AI_Sequence(0, 8, 0, ogre_stand_frame, AI_Repeat); };

void() ogre_walk_frame =
{
	local float ofs;

	ofs = AI_SeqOffset();
	if (ofs == 2 && random() < 0.2)
		sound(self, CHAN_VOICE, "ogre/ogidle.wav", 1, ATTN_IDLE);
	else if (ofs == 5 && random() < 0.1)
		sound(self, CHAN_VOICE, "ogre/ogdrag.wav", 1, ATTN_IDLE);
	ai_walk(self.seq_dist);
};

void() ogre_walk = { AI_Sequence(9, 24, 2.7, ogre_walk_frame, AI_Repeat); };

void() ogre_run_frame =
{
	if (AI_SeqOffset() == 0 && random() < 0.2)
		sound(self, CHAN_VOICE, "ogre/ogidle2.wav", 1, ATTN_IDLE);
	ai_run(self.seq_dist);
};

void() ogre_run = { AI_Sequence(25, 32, 13.5, ogre_run_frame, AI_Repeat); };

// Chainsaw hit in front; side throws the blood to the left or right
void(float side) ogre_chainsaw =
{
	local float ldmg;
	local vector org;

	if (!self.enemy)
		return;
	if (!Damage_CanReach(self.enemy, self))
		return;

	ai_charge(10);
	if (vlen(self.enemy.origin - self.origin) > 100)
		return;

	ldmg = (random() + random() + random()) * 4;
	T_Damage(self.enemy, self, self, ldmg);

	makevectors(self.angles);
	org = self.origin + v_forward * 16;
	Blood_Spray(org, side * v_right + v_up * 100, ldmg);
};

void() ogre_swing_frame =
{
	local float ofs;

	ofs = AI_SeqOffset();
	if (ofs == 0)
		sound(self, CHAN_WEAPON, "ogre/ogsawatk.wav", 1, ATTN_NORM);
	if (ofs >= 4 && ofs <= 9)
	{
		ai_charge(3);
		if (ofs < 7)
			ogre_chainsaw(200);
		else
			ogre_chainsaw(-200);
	}
	else
		ai_charge(4);
};

void() ogre_smash_frame =
{
	local float ofs;

	ofs = AI_SeqOffset();
	if (ofs == 0)
		sound(self, CHAN_WEAPON, "ogre/ogsawatk.wav", 1, ATTN_NORM);
	if (ofs >= 6 && ofs <= 10)
	{
		ai_charge(2);
		ogre_chainsaw(0);
	}
	else
		ai_charge(4);
};

void() ogre_melee =
{
	if (random() > 0.5)
		AI_Sequence(47, 60, 0, ogre_smash_frame, AI_EndToRun);
	else
		AI_Sequence(33, 46, 0, ogre_swing_frame, AI_EndToRun);
};

void() ogre_grenade_explode =
{
	Damage_Radius(self, self.owner, 40, world);

	// the client plays the explosion sound for TE_EXPLOSION
	WriteByte(MSG_BROADCAST, SVC_TEMPENTITY);
	WriteByte(MSG_BROADCAST, TE_EXPLOSION);
	WriteCoord(MSG_BROADCAST, self.origin_x);
	WriteCoord(MSG_BROADCAST, self.origin_y);
	WriteCoord(MSG_BROADCAST, self.origin_z);

	self.velocity = '0 0 0';
	self.touch = SUB_Null;
	BecomeExplosion();
};

// Bounces off the world, explodes on anything that can be shot
void() ogre_grenade_touch =
{
	if (other == self.owner)
		return;
	if (other.takedamage == DAMAGE_AIM)
	{
		ogre_grenade_explode();
		return;
	}
	sound(self, CHAN_VOICE, "weapons/bounce.wav", 1, ATTN_NORM);
	if (self.velocity == '0 0 0')
		self.avelocity = '0 0 0';
};

void() ogre_fire_grenade =
{
	local entity missile;

	self.effects = self.effects | EF_MUZZLEFLASH;
	sound(self, CHAN_WEAPON, "weapons/grenade.wav", 1, ATTN_NORM);

	missile = spawn();
	missile.owner = self;
	missile.movetype = MOVETYPE_BOUNCE;
	missile.solid = SOLID_BBOX;
	missile.classname = "grenade";

	// thrown straight at the enemy with a fixed upward lob
	missile.velocity = normalize(self.enemy.origin - self.origin) * 600;
	missile.velocity_z = 200;
	missile.avelocity = '300 300 300';
	missile.angles = vectoangles(missile.velocity);

	missile.touch = ogre_grenade_touch;
	missile.think = ogre_grenade_explode;
	missile.nextthink = time + 2.5;

	setmodel(missile, "progs/grenade.mdl");
	setsize(missile, '0 0 0', '0 0 0');
	setorigin(missile, self.origin);
};

void() ogre_shoot_frame =
{
	local float ofs;

	ofs = AI_SeqOffset();
	ai_face();
	if (ofs == 2)
		ogre_fire_grenade();
	else if (ofs == 3)
		self.effects = self.effects - (self.effects & EF_MUZZLEFLASH);
};

void() ogre_shoot = { AI_Sequence(61, 66, 0, ogre_shoot_frame, AI_EndToRun); };

void(entity attacker, float damage) ogre_pain =
{
	local float r;

	AI_DamageReact(attacker);
	if (AI_PainBlocked())
		return;

	sound(self, CHAN_VOICE, "ogre/ogpain1.wav", 1, ATTN_NORM);
	r = random();
	if (r < 0.25)
	{
		AI_PainFinished(1);
		AI_Sequence(67, 71, 0, AI_NoFrameAction, AI_EndToRun);
	}
	else if (r < 0.5)
	{
		AI_PainFinished(1);
		AI_Sequence(72, 74, 0, AI_NoFrameAction, AI_EndToRun);
	}
	else if (r < 0.75)
	{
		AI_PainFinished(1);
		AI_Sequence(75, 80, 0, AI_NoFrameAction, AI_EndToRun);
	}
	else if (r < 0.88)
	{
		AI_PainFinished(2);
		AI_Sequence(81, 96, 1, AI_PainFrame, AI_EndToRun);
	}
	else
	{
		AI_PainFinished(2);
		AI_Sequence(97, 111, 1, AI_PainFrame, AI_EndToRun);
	}
};

void() ogre_die =
{
	AI_MonsterDeath();
	if (AI_TryGib("progs/h_ogre.mdl", -80))
		return;

	sound(self, CHAN_VOICE, "ogre/ogdth.wav", 1, ATTN_NORM);

	// the backpack carries two rockets
	self.ammo_rockets = 2;
	DropBackpack();

	if (random() < 0.5)
		AI_Sequence(112, 125, 0, AI_DeathFrame, AI_EndHold);
	else
		AI_Sequence(126, 135, 0, AI_DeathFrame, AI_EndHold);
};

void() monster_ogre =
{
	if (deathmatch)
	{
		remove(self);
		return;
	}
	precache_model("progs/ogre.mdl");
	precache_model("progs/h_ogre.mdl");
	precache_model("progs/grenade.mdl");
	precache_sound("ogre/ogdrag.wav");
	precache_sound("ogre/ogdth.wav");
	precache_sound("ogre/ogidle.wav");
	precache_sound("ogre/ogidle2.wav");
	precache_sound("ogre/ogpain1.wav");
	precache_sound("ogre/ogsawatk.wav");
	precache_sound("ogre/ogwake.wav");
	precache_sound("weapons/grenade.wav");
	precache_sound("weapons/bounce.wav");

	self.solid = SOLID_SLIDEBOX;
	self.movetype = MOVETYPE_STEP;
	setmodel(self, "progs/ogre.mdl");
	setsize(self, VEC_HULL2_MIN, VEC_HULL2_MAX);
	self.health = 200;

	self.th_stand = ogre_stand;
	self.th_walk = ogre_walk;
	self.th_run = ogre_run;
	self.th_die = ogre_die;
	self.th_melee = ogre_melee;
	self.th_missile = ogre_shoot;
	self.th_pain = ogre_pain;

	walkmonster_start();
};
