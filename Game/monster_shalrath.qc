// Vore (fteqcc / gmqcc -std=fteqcc compatible)
//
// shalrath.mdl frame ranges: attack 0-10, pain 11-15, death 16-22, walk 23-34

void() shal_stand = { AI_Sequence(23, 23, 0, AI_StandFrame, AI_Repeat); };

void() shal_walk_frame =
{
	if (AI_SeqOffset() == 0 && random() < 0.2)
		sound(self, CHAN_VOICE, "shalrath/idle.wav", 1, ATTN_IDLE);
	ai_walk(self.seq_dist);
};

void() shal_walk = { AI_Sequence(23, 34, 3, shal_walk_frame, AI_Repeat); };

void() shal_run_frame =
{
	if (AI_SeqOffset() == 0 && random() < 0.2)
		sound(self, CHAN_VOICE, "shalrath/idle.wav", 1, ATTN_IDLE);
	ai_run(self.seq_dist);
};

void() shal_run = { AI_Sequence(23, 34, 3, shal_run_frame, AI_Repeat); };

//
// Homing voreball
//

void() shal_ball_touch =
{
	if (other == self.owner)
		return; // never hits its own vore

	// zombies are blown apart by a direct hit
	if (other.classname == "monster_zombie")
		T_Damage(other, self, self, 110);

	T_RadiusDamage(self, self.owner, 40, world);

	WriteByte(MSG_BROADCAST, SVC_TEMPENTITY);
	WriteByte(MSG_BROADCAST, TE_EXPLOSION);
	WriteCoord(MSG_BROADCAST, self.origin_x);
	WriteCoord(MSG_BROADCAST, self.origin_y);
	WriteCoord(MSG_BROADCAST, self.origin_z);

	self.velocity = '0 0 0';
	self.touch = SUB_Null;
	BecomeExplosion();
};

// Re-aims at the target five times a second; faster in nightmare
void() shal_ball_home =
{
	local vector dir;

	if (self.enemy.health < 1)
	{
		remove(self);
		return;
	}

	dir = normalize(self.enemy.origin + '0 0 10' - self.origin);
	if (skill == 3)
		self.velocity = dir * 350;
	else
		self.velocity = dir * 250;
	self.think = shal_ball_home;
	self.nextthink = time + 0.2;
};

void() shal_launch_ball =
{
	local entity missile;
	local vector dir;
	local float flytime;

	dir = normalize(self.enemy.origin + '0 0 10' - self.origin);

	// starts homing once it is about half way
	flytime = vlen(self.enemy.origin - self.origin) * 0.002;
	if (flytime < 0.1)
		flytime = 0.1;

	self.effects = self.effects | EF_MUZZLEFLASH;
	sound(self, CHAN_WEAPON, "shalrath/attack2.wav", 1, ATTN_NORM);

	missile = spawn();
	missile.owner = self;
	missile.enemy = self.enemy;
	missile.movetype = MOVETYPE_FLYMISSILE;
	missile.solid = SOLID_BBOX;
	missile.classname = "vore_ball";

	setmodel(missile, "progs/v_spike.mdl");
	setsize(missile, '0 0 0', '0 0 0');
	setorigin(missile, self.origin + '0 0 10');

	missile.velocity = dir * 400;
	missile.avelocity = '300 300 300';
	missile.nextthink = time + flytime;
	missile.think = shal_ball_home;
	missile.touch = shal_ball_touch;
};

void() shal_attack_frame =
{
	local float ofs;

	ofs = AI_SeqOffset();
	if (ofs == 0)
		sound(self, CHAN_VOICE, "shalrath/attack.wav", 1, ATTN_NORM);
	ai_face();
	if (ofs == 8)
		shal_launch_ball();
	else if (ofs == 9)
		self.effects = self.effects - (self.effects & EF_MUZZLEFLASH);
};

void() shal_attack = { AI_Sequence(0, 10, 0, shal_attack_frame, AI_EndToRun); };

void(entity attacker, float damage) shal_pain =
{
	AI_DamageReact(attacker);
	if (AI_PainBlocked())
		return;

	sound(self, CHAN_VOICE, "shalrath/pain.wav", 1, ATTN_NORM);
	AI_PainFinished(3);
	AI_Sequence(11, 15, 0, AI_NoFrameAction, AI_EndToRun);
};

void() shal_die =
{
	self.effects = self.effects - (self.effects & EF_MUZZLEFLASH);
	AI_MonsterDeath();
	if (AI_TryGib("progs/h_shal.mdl", -90))
		return;

	sound(self, CHAN_VOICE, "shalrath/death.wav", 1, ATTN_NORM);
	AI_Sequence(16, 22, 0, AI_DeathFrame, AI_EndHold);
};

void() monster_shalrath =
{
	if (deathmatch)
	{
		remove(self);
		return;
	}
	precache_model2("progs/shalrath.mdl");
	precache_model2("progs/h_shal.mdl");
	precache_model2("progs/v_spike.mdl");
	precache_sound2("shalrath/attack.wav");
	precache_sound2("shalrath/attack2.wav");
	precache_sound2("shalrath/death.wav");
	precache_sound2("shalrath/idle.wav");
	precache_sound2("shalrath/pain.wav");
	precache_sound2("shalrath/sight.wav");

	self.solid = SOLID_SLIDEBOX;
	self.movetype = MOVETYPE_STEP;
	setmodel(self, "progs/shalrath.mdl");
	setsize(self, VEC_HULL2_MIN, VEC_HULL2_MAX);
	self.health = 400;

	self.th_stand = shal_stand;
	self.th_walk = shal_walk;
	self.th_run = shal_run;
	self.th_die = shal_die;
	self.th_pain = shal_pain;
	self.th_missile = shal_attack;

	walkmonster_start();
};
