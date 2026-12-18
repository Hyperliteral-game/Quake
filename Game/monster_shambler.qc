// Shambler (fteqcc / gmqcc -std=fteqcc compatible)
//
// shambler.mdl frame ranges: stand 0-16, walk 17-28, run 29-34, smash 35-46,
// swingr 47-55, swingl 56-64, magic 65-76, pain 77-82, death 83-93
//
// Explosions only do half damage to it; Damage_Radius handles that by classname.

void() sham_stand = { AI_Sequence(0, 16, 0, AI_StandFrame, AI_Repeat); };

void() sham_walk_frame =
{
	if (AI_SeqOffset() == 11 && random() < 0.1)
		sound(self, CHAN_VOICE, "shambler/sidle.wav", 1, ATTN_IDLE);
	ai_walk(self.seq_dist);
};

void() sham_walk = { AI_Sequence(17, 28, 8, sham_walk_frame, AI_Repeat); };

void() sham_run_frame =
{
	if (AI_SeqOffset() == 5 && random() < 0.1)
		sound(self, CHAN_VOICE, "shambler/sidle.wav", 1, ATTN_IDLE);
	ai_run(self.seq_dist);
};

void() sham_run = { AI_Sequence(29, 34, 21, sham_run_frame, AI_Repeat); };

//
// Melee
//

// Two handed smash straight down
void() sham_smash_hit =
{
	local float ldmg;
	local vector org;

	if (!self.enemy)
		return;
	ai_charge(0);
	if (vlen(self.enemy.origin - self.origin) > 100)
		return;
	if (!Damage_CanReach(self.enemy, self))
		return;

	ldmg = (random() + random() + random()) * 40;
	T_Damage(self.enemy, self, self, ldmg);
	sound(self, CHAN_VOICE, "shambler/smack.wav", 1, ATTN_NORM);

	makevectors(self.angles);
	org = self.origin + v_forward * 16;
	Blood_Spray(org, AI_CRandom() * 100 * v_right, ldmg);
	Blood_Spray(org, AI_CRandom() * 100 * v_right, ldmg);
};

// One claw; side sends the blood left or right
void(float side) sham_claw =
{
	local float ldmg;

	if (!self.enemy)
		return;
	ai_charge(10);
	if (vlen(self.enemy.origin - self.origin) > 100)
		return;

	ldmg = (random() + random() + random()) * 20;
	T_Damage(self.enemy, self, self, ldmg);
	sound(self, CHAN_VOICE, "shambler/smack.wav", 1, ATTN_NORM);

	if (side)
	{
		makevectors(self.angles);
		Blood_Spray(self.origin + v_forward * 16, side * v_right, ldmg);
	}
};

void() sham_smash_frame =
{
	local float ofs;

	ofs = AI_SeqOffset();
	if (ofs == 0)
		sound(self, CHAN_VOICE, "shambler/melee1.wav", 1, ATTN_NORM);
	if (ofs == 9)
		sham_smash_hit();
	else if (ofs < 6)
		ai_charge(4);
	else
		ai_charge(0);
};

void() sham_swingl;
void() sham_swingr;

// After a claw it sometimes follows up with the other hand
void() sham_swing_end =
{
	if (random() < 0.5 && self.enemy.health > 0 && range(self.enemy) == RANGE_MELEE)
	{
		if (self.seq_first == 56)
			sham_swingr();
		else
			sham_swingl();
		return;
	}
	self.th_run();
};

void() sham_swingl_frame =
{
	local float ofs;

	ofs = AI_SeqOffset();
	if (ofs == 0)
		sound(self, CHAN_VOICE, "shambler/melee2.wav", 1, ATTN_NORM);
	if (ofs == 6)
		sham_claw(250);
	else
		ai_charge(5);
};

void() sham_swingr_frame =
{
	local float ofs;

	ofs = AI_SeqOffset();
	if (ofs == 0)
		sound(self, CHAN_VOICE, "shambler/melee1.wav", 1, ATTN_NORM);
	if (ofs == 6)
		sham_claw(-250);
	else
		ai_charge(5);
};

void() sham_swingl = { AI_Sequence(56, 64, 0, sham_swingl_frame, sham_swing_end); };
void() sham_swingr = { AI_Sequence(47, 55, 0, sham_swingr_frame, sham_swing_end); };

void() sham_melee =
{
	local float chance;

	chance = random();
	// an unhurt shambler always opens with the smash
	if (chance > 0.6 || self.health == 600)
		AI_Sequence(35, 46, 0, sham_smash_frame, AI_EndToRun);
	else if (chance > 0.3)
		sham_swingr();
	else
		sham_swingl();
};

//
// Lightning
//

void() sham_cast_lightning =
{
	local vector org, dir;

	self.effects = self.effects | EF_MUZZLEFLASH;
	ai_face();

	org = self.origin + '0 0 40';
	dir = normalize(self.enemy.origin + '0 0 16' - org);
	traceline(org, self.origin + dir * 600, TRUE, self);

	WriteByte(MSG_BROADCAST, SVC_TEMPENTITY);
	WriteByte(MSG_BROADCAST, TE_LIGHTNING1);
	WriteEntity(MSG_BROADCAST, self);
	WriteCoord(MSG_BROADCAST, org_x);
	WriteCoord(MSG_BROADCAST, org_y);
	WriteCoord(MSG_BROADCAST, org_z);
	WriteCoord(MSG_BROADCAST, trace_endpos_x);
	WriteCoord(MSG_BROADCAST, trace_endpos_y);
	WriteCoord(MSG_BROADCAST, trace_endpos_z);

	LightningDamage(org, trace_endpos, self, 10);
};

void() sham_magic_frame =
{
	local float ofs;

	ofs = AI_SeqOffset();
	if (ofs == 0)
		sound(self, CHAN_WEAPON, "shambler/sattck1.wav", 1, ATTN_NORM);
	if (ofs <= 2)
		ai_face();
	if (ofs == 2)
	{
		// charging up between the hands, slightly longer frame
		self.nextthink = self.nextthink + 0.2;
		self.effects = self.effects | EF_MUZZLEFLASH;
	}
	else if (ofs == 3 || ofs == 4)
		self.effects = self.effects | EF_MUZZLEFLASH;
	else if (ofs == 5)
	{
		sound(self, CHAN_WEAPON, "shambler/sboom.wav", 1, ATTN_NORM);
		sham_cast_lightning();
	}
	else if (ofs == 8 || ofs == 9)
		sham_cast_lightning();
	else if (ofs == 10)
	{
		if (skill == 3)
			sham_cast_lightning(); // nightmare gets one more bolt
	}
	else
		self.effects = self.effects - (self.effects & EF_MUZZLEFLASH);
};

void() sham_magic = { AI_Sequence(65, 76, 0, sham_magic_frame, AI_EndToRun); };

void(entity attacker, float damage) sham_pain =
{
	AI_DamageReact(attacker);
	sound(self, CHAN_VOICE, "shambler/shurt2.wav", 1, ATTN_NORM);

	if (self.health <= 0)
		return;
	if (random() * 400 > damage)
		return; // only very big hits make it flinch
	if (AI_PainBlocked())
		return;

	AI_PainFinished(2);
	self.effects = self.effects - (self.effects & EF_MUZZLEFLASH);
	AI_Sequence(77, 82, 0, AI_NoFrameAction, AI_EndToRun);
};

void() sham_die =
{
	self.effects = self.effects - (self.effects & EF_MUZZLEFLASH);
	AI_MonsterDeath();
	if (AI_TryGib("progs/h_shams.mdl", -60))
		return;

	sound(self, CHAN_VOICE, "shambler/sdeath.wav", 1, ATTN_NORM);
	AI_Sequence(83, 93, 0, AI_DeathFrame, AI_EndHold);
};

void() monster_shambler =
{
	if (deathmatch)
	{
		remove(self);
		return;
	}
	precache_model("progs/shambler.mdl");
	precache_model("progs/h_shams.mdl");
	precache_sound("shambler/sattck1.wav");
	precache_sound("shambler/sboom.wav");
	precache_sound("shambler/sdeath.wav");
	precache_sound("shambler/shurt2.wav");
	precache_sound("shambler/sidle.wav");
	precache_sound("shambler/ssight.wav");
	precache_sound("shambler/melee1.wav");
	precache_sound("shambler/melee2.wav");
	precache_sound("shambler/smack.wav");

	self.solid = SOLID_SLIDEBOX;
	self.movetype = MOVETYPE_STEP;
	setmodel(self, "progs/shambler.mdl");
	setsize(self, VEC_HULL2_MIN, VEC_HULL2_MAX);
	self.health = 600;

	self.th_stand = sham_stand;
	self.th_walk = sham_walk;
	self.th_run = sham_run;
	self.th_die = sham_die;
	self.th_melee = sham_melee;
	self.th_missile = sham_magic;
	self.th_pain = sham_pain;

	walkmonster_start();
};
