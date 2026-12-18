// Hell knight (fteqcc / gmqcc -std=fteqcc compatible)
//
// hknight.mdl frame ranges: stand 0-8, walk 9-28, run 29-36, pain 37-41,
// death 42-53, deathb 54-62, char_a 63-78, magica 79-92, magicb 93-105,
// char_b 106-111, slice 112-121, smash 122-132, w_attack 133-154, magicc 155-165

.float	melee_variant;	// cycles slice, smash and the big swing

void() hknight_stand = { AI_Sequence(0, 8, 0, AI_StandFrame, AI_Repeat); };

void() hknight_idle_sound =
{
	if (random() < 0.2)
		sound(self, CHAN_VOICE, "hknight/idle.wav", 1, ATTN_NORM);
};

void() hknight_walk_frame =
{
	if (AI_SeqOffset() == 0)
		hknight_idle_sound();
	ai_walk(self.seq_dist);
};

void() hknight_walk = { AI_Sequence(9, 28, 3, hknight_walk_frame, AI_Repeat); };

void() hknight_charge;

// A charge needs a visible enemy at the same height, not already at arm's length
void() hknight_check_charge =
{
	if (!enemy_vis)
		return;
	if (time < self.attack_finished)
		return;
	if (fabs(self.origin_z - self.enemy.origin_z) > 20)
		return;
	if (vlen(self.origin - self.enemy.origin) < 80)
		return;
	SUB_AttackFinished(2);
	hknight_charge();
};

void() hknight_run_frame =
{
	if (AI_SeqOffset() == 0)
	{
		hknight_idle_sound();
		ai_run(self.seq_dist);
		if (self.think == AI_SequenceThink && self.seq_first == 29)
			hknight_check_charge(); // only when ai_run kept running
		return;
	}
	ai_run(self.seq_dist);
};

void() hknight_run = { AI_Sequence(29, 36, 19, hknight_run_frame, AI_Repeat); };

void() hknight_charge_frame =
{
	local float ofs;

	ofs = AI_SeqOffset();
	ai_charge(18);
	if (ofs >= 5 && ofs <= 10)
		ai_melee();
};

void() hknight_charge = { AI_Sequence(63, 78, 18, hknight_charge_frame, AI_EndToRun); };

// Fan of magic spikes: offset steps the yaw by 6 degrees per spike
void(float offset) hknight_shot =
{
	local vector org, dir, ang;

	org = self.origin + self.mins + self.size * 0.5;
	dir = normalize(self.enemy.origin - org);
	ang = vectoangles(dir);
	ang_x = 0 - ang_x; // vectoangles pitch is the inverse of makevectors pitch
	ang_y = ang_y + offset * 6;
	makevectors(ang);
	org = org + v_forward * 20;
	dir = v_forward;
	dir_z = dir_z + (random() - 0.5) * 0.1;
	dir = normalize(dir);

	launch_spike(org, dir);
	newmis.classname = "knightspike";
	setmodel(newmis, "progs/k_spike.mdl");
	setsize(newmis, '0 0 0', '0 0 0');
	newmis.velocity = dir * 300;
	sound(self, CHAN_WEAPON, "hknight/attack1.wav", 1, ATTN_NORM);
};

void() hknight_magic_frame =
{
	local float ofs;

	ofs = AI_SeqOffset();
	ai_face();
	if (ofs >= 5)
		hknight_shot(ofs - 7); // -2, -1, 0, 1, 2, 3
};

void() hknight_magic = { AI_Sequence(155, 165, 0, hknight_magic_frame, AI_EndToRun); };

void() hknight_slice_frame =
{
	local float ofs;

	ofs = AI_SeqOffset();
	ai_charge(6);
	if (ofs >= 4 && ofs <= 8)
		ai_melee();
};

void() hknight_smash_frame =
{
	local float ofs;

	ofs = AI_SeqOffset();
	ai_charge(4);
	if (ofs >= 5 && ofs <= 9)
		ai_melee();
};

void() hknight_watk_frame =
{
	local float ofs;

	ofs = AI_SeqOffset();
	ai_charge(3);
	if ((ofs >= 3 && ofs <= 6) || (ofs >= 10 && ofs <= 12) || (ofs >= 16 && ofs <= 18))
		ai_melee();
};

void() hknight_melee =
{
	self.melee_variant = self.melee_variant + 1;
	sound(self, CHAN_WEAPON, "hknight/slash1.wav", 1, ATTN_NORM);
	if (self.melee_variant == 1)
		AI_Sequence(112, 121, 0, hknight_slice_frame, AI_EndToRun);
	else if (self.melee_variant == 2)
		AI_Sequence(122, 132, 0, hknight_smash_frame, AI_EndToRun);
	else
	{
		self.melee_variant = 0;
		AI_Sequence(133, 154, 0, hknight_watk_frame, AI_EndToRun);
	}
};

void(entity attacker, float damage) hknight_pain =
{
	AI_DamageReact(attacker);
	if (AI_PainBlocked())
		return;

	sound(self, CHAN_VOICE, "hknight/pain1.wav", 1, ATTN_NORM);

	// always flinch after 5 calm seconds, otherwise only on big hits
	if (time - self.pain_finished > 5 || random() * 30 <= damage)
	{
		AI_PainFinished(1);
		AI_Sequence(37, 41, 0, AI_NoFrameAction, AI_EndToRun);
	}
};

void() hknight_die =
{
	AI_MonsterDeath();
	if (AI_TryGib("progs/h_hellkn.mdl", -40))
		return;

	sound(self, CHAN_VOICE, "hknight/death1.wav", 1, ATTN_NORM);
	if (random() > 0.5)
		AI_Sequence(42, 53, 0, AI_DeathFrame, AI_EndHold);
	else
		AI_Sequence(54, 62, 0, AI_DeathFrame, AI_EndHold);
};

void() monster_hell_knight =
{
	if (deathmatch)
	{
		remove(self);
		return;
	}
	precache_model2("progs/hknight.mdl");
	precache_model2("progs/k_spike.mdl");
	precache_model2("progs/h_hellkn.mdl");
	precache_sound2("hknight/attack1.wav");
	precache_sound2("hknight/death1.wav");
	precache_sound2("hknight/pain1.wav");
	precache_sound2("hknight/sight1.wav");
	precache_sound("hknight/hit.wav"); // spike impact
	precache_sound2("hknight/slash1.wav");
	precache_sound2("hknight/idle.wav");
	precache_sound2("hknight/grunt.wav");

	self.solid = SOLID_SLIDEBOX;
	self.movetype = MOVETYPE_STEP;
	setmodel(self, "progs/hknight.mdl");
	setsize(self, '-16 -16 -24', '16 16 40');
	self.health = 250;

	self.th_stand = hknight_stand;
	self.th_walk = hknight_walk;
	self.th_run = hknight_run;
	self.th_melee = hknight_melee;
	self.th_missile = hknight_magic;
	self.th_pain = hknight_pain;
	self.th_die = hknight_die;

	walkmonster_start();
};
