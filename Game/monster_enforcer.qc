// Enforcer (fteqcc / gmqcc -std=fteqcc compatible)
//
// enforcer.mdl frame ranges: stand 0-6, walk 7-22, run 23-30, attack 31-40,
// death 41-54, fdeath 55-65, paina 66-69, painb 70-74, painc 75-82, paind 83-101

.float	laser_shots;	// lasers fired in the current attack (two per attack)

//
// Laser bolt, also used by trap_shooter
//

void() laser_touch =
{
	local vector org;

	if (other == self.owner)
		return;
	if (pointcontents(self.origin) == CONTENT_SKY)
	{
		remove(self);
		return;
	}

	sound(self, CHAN_WEAPON, "enforcer/enfstop.wav", 1, ATTN_STATIC);
	org = self.origin - 8 * normalize(self.velocity);

	if (other.health)
	{
		Blood_Spray(org, self.velocity * 0.2, 15);
		T_Damage(other, self, self.owner, 15);
	}
	else
	{
		WriteByte(MSG_BROADCAST, SVC_TEMPENTITY);
		WriteByte(MSG_BROADCAST, TE_GUNSHOT);
		WriteCoord(MSG_BROADCAST, org_x);
		WriteCoord(MSG_BROADCAST, org_y);
		WriteCoord(MSG_BROADCAST, org_z);
	}
	remove(self);
};

void(vector org, vector vec) LaunchLaser =
{
	if (self.classname == "monster_enforcer")
		sound(self, CHAN_WEAPON, "enforcer/enfire.wav", 1, ATTN_NORM);

	vec = normalize(vec);

	newmis = spawn();
	newmis.owner = self;
	newmis.movetype = MOVETYPE_FLY;
	newmis.solid = SOLID_BBOX;
	newmis.effects = EF_DIMLIGHT;
	newmis.classname = "laser";

	setmodel(newmis, "progs/laser.mdl");
	setsize(newmis, '0 0 0', '0 0 0');
	setorigin(newmis, org);

	newmis.velocity = vec * 600;
	newmis.angles = vectoangles(newmis.velocity);

	newmis.think = SUB_Remove;
	newmis.nextthink = time + 5;
	newmis.touch = laser_touch;
};

//
// Enforcer
//

void() enf_stand = { AI_Sequence(0, 6, 0, AI_StandFrame, AI_Repeat); };

void() enf_walk_frame =
{
	if (AI_SeqOffset() == 0 && random() < 0.2)
		sound(self, CHAN_VOICE, "enforcer/idle1.wav", 1, ATTN_IDLE);
	ai_walk(self.seq_dist);
};

void() enf_walk = { AI_Sequence(7, 22, 2.4, enf_walk_frame, AI_Repeat); };

void() enf_run_frame =
{
	if (AI_SeqOffset() == 0 && random() < 0.2)
		sound(self, CHAN_VOICE, "enforcer/idle1.wav", 1, ATTN_IDLE);
	ai_run(self.seq_dist);
};

void() enf_run = { AI_Sequence(23, 30, 12, enf_run_frame, AI_Repeat); };

void() enf_fire =
{
	local vector org;

	self.effects = self.effects | EF_MUZZLEFLASH;
	makevectors(self.angles);
	org = self.origin + v_forward * 30 + v_right * 8.5 + '0 0 16';
	LaunchLaser(org, self.enemy.origin - self.origin);
};

void() enf_atk;

void() enf_atk_frame =
{
	ai_face();
	if (self.frame == 36)
	{
		enf_fire();
		self.laser_shots = self.laser_shots + 1;
	}
	else
		self.effects = self.effects - (self.effects & EF_MUZZLEFLASH);
};

// The gun comes up once and fires twice, then nightmare may refire at once
void() enf_atk_end =
{
	if (self.laser_shots < 2)
	{
		AI_Sequence(35, 40, 0, enf_atk_frame, enf_atk_end);
		return;
	}
	self.laser_shots = 0;
	SUB_CheckRefire(enf_atk);
	if (self.think == enf_atk)
	{
		self.nextthink = time + 0.1;
		return;
	}
	self.th_run();
};

void() enf_atk =
{
	self.laser_shots = 0;
	AI_Sequence(31, 40, 0, enf_atk_frame, enf_atk_end);
};

void(entity attacker, float damage) enf_pain =
{
	local float r;

	AI_DamageReact(attacker);
	if (AI_PainBlocked())
		return;

	r = random();
	if (r < 0.5)
		sound(self, CHAN_VOICE, "enforcer/pain1.wav", 1, ATTN_NORM);
	else
		sound(self, CHAN_VOICE, "enforcer/pain2.wav", 1, ATTN_NORM);

	self.effects = self.effects - (self.effects & EF_MUZZLEFLASH);
	if (r < 0.2)
	{
		AI_PainFinished(1);
		AI_Sequence(66, 69, 0, AI_NoFrameAction, AI_EndToRun);
	}
	else if (r < 0.4)
	{
		AI_PainFinished(1);
		AI_Sequence(70, 74, 0, AI_NoFrameAction, AI_EndToRun);
	}
	else if (r < 0.7)
	{
		AI_PainFinished(1);
		AI_Sequence(75, 82, 0, AI_NoFrameAction, AI_EndToRun);
	}
	else
	{
		AI_PainFinished(2);
		AI_Sequence(83, 101, 1, AI_PainFrame, AI_EndToRun);
	}
};

void() enf_die =
{
	self.effects = self.effects - (self.effects & EF_MUZZLEFLASH);
	AI_MonsterDeath();
	if (AI_TryGib("progs/h_mega.mdl", -35))
		return;

	sound(self, CHAN_VOICE, "enforcer/death1.wav", 1, ATTN_NORM);

	// the backpack carries a few cells
	self.ammo_cells = 5;
	DropBackpack();

	if (random() > 0.5)
		AI_Sequence(41, 54, 0, AI_DeathFrame, AI_EndHold);
	else
		AI_Sequence(55, 65, 0, AI_DeathFrame, AI_EndHold);
};

void() monster_enforcer =
{
	if (deathmatch)
	{
		remove(self);
		return;
	}
	precache_model2("progs/enforcer.mdl");
	precache_model2("progs/h_mega.mdl");
	precache_model2("progs/laser.mdl");
	precache_sound2("enforcer/death1.wav");
	precache_sound2("enforcer/enfire.wav");
	precache_sound2("enforcer/enfstop.wav");
	precache_sound2("enforcer/idle1.wav");
	precache_sound2("enforcer/pain1.wav");
	precache_sound2("enforcer/pain2.wav");
	precache_sound2("enforcer/sight1.wav");
	precache_sound2("enforcer/sight2.wav");
	precache_sound2("enforcer/sight3.wav");
	precache_sound2("enforcer/sight4.wav");

	self.solid = SOLID_SLIDEBOX;
	self.movetype = MOVETYPE_STEP;
	setmodel(self, "progs/enforcer.mdl");
	setsize(self, '-16 -16 -24', '16 16 40');
	self.health = 80;

	self.th_stand = enf_stand;
	self.th_walk = enf_walk;
	self.th_run = enf_run;
	self.th_pain = enf_pain;
	self.th_die = enf_die;
	self.th_missile = enf_atk;

	walkmonster_start();
};
