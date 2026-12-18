// Knight (fteqcc / gmqcc -std=fteqcc compatible)
//
// knight.mdl frame ranges: stand 0-8, runb 9-16, runattack 17-27, pain 28-30,
// painb 31-41, attackb 42-52, walk 53-66, kneel 67-71, standing 72-75,
// death 76-85, deathb 86-96

void() knight_stand = { AI_Sequence(0, 8, 0, AI_StandFrame, AI_Repeat); };

void() knight_walk_frame =
{
	if (AI_SeqOffset() == 0 && random() < 0.2)
		sound(self, CHAN_VOICE, "knight/idle.wav", 1, ATTN_IDLE);
	ai_walk(self.seq_dist);
};

void() knight_walk = { AI_Sequence(53, 66, 3, knight_walk_frame, AI_Repeat); };

void() knight_run_frame =
{
	if (AI_SeqOffset() == 0 && random() < 0.2)
		sound(self, CHAN_VOICE, "knight/idle.wav", 1, ATTN_IDLE);
	ai_run(self.seq_dist);
};

void() knight_run = { AI_Sequence(9, 16, 14, knight_run_frame, AI_Repeat); };

void() knight_sword_sound =
{
	if (random() > 0.5)
		sound(self, CHAN_WEAPON, "knight/sword2.wav", 1, ATTN_NORM);
	else
		sound(self, CHAN_WEAPON, "knight/sword1.wav", 1, ATTN_NORM);
};

// Standing slash for an enemy right in front
void() knight_slash_frame =
{
	local float ofs;

	ofs = AI_SeqOffset();
	if (ofs == 0)
		knight_sword_sound();
	if (ofs >= 5 && ofs <= 7)
	{
		ai_charge(3);
		ai_melee();
	}
	else
		ai_charge(4);
};

// Slash on the run, sidestepping the enemy
void() knight_runattack_frame =
{
	local float ofs;

	ofs = AI_SeqOffset();
	if (ofs == 0)
		knight_sword_sound();
	if (ofs >= 5 && ofs <= 9)
		ai_melee_side();
	else
		ai_charge(20);
};

void() knight_atk =
{
	local float len;

	len = vlen(self.enemy.origin + self.enemy.view_ofs - (self.origin + self.view_ofs));
	if (len < 80)
		AI_Sequence(42, 52, 0, knight_slash_frame, AI_EndToRun);
	else
		AI_Sequence(17, 27, 0, knight_runattack_frame, AI_EndToRun);
};

void(entity attacker, float damage) knight_pain =
{
	AI_DamageReact(attacker);
	if (AI_PainBlocked())
		return;

	sound(self, CHAN_VOICE, "knight/khurt.wav", 1, ATTN_NORM);
	AI_PainFinished(1);
	if (random() < 0.85)
		AI_Sequence(28, 30, 3, AI_PainFrame, AI_EndToRun);
	else
		AI_Sequence(31, 41, 0, AI_NoFrameAction, AI_EndToRun);
};

void() knight_die =
{
	AI_MonsterDeath();
	if (AI_TryGib("progs/h_knight.mdl", -40))
		return;

	sound(self, CHAN_VOICE, "knight/kdeath.wav", 1, ATTN_NORM);
	if (random() < 0.5)
		AI_Sequence(76, 85, 0, AI_DeathFrame, AI_EndHold);
	else
		AI_Sequence(86, 96, 0, AI_DeathFrame, AI_EndHold);
};

void() monster_knight =
{
	if (deathmatch)
	{
		remove(self);
		return;
	}
	precache_model("progs/knight.mdl");
	precache_model("progs/h_knight.mdl");
	precache_sound("knight/kdeath.wav");
	precache_sound("knight/khurt.wav");
	precache_sound("knight/ksight.wav");
	precache_sound("knight/sword1.wav");
	precache_sound("knight/sword2.wav");
	precache_sound("knight/idle.wav");

	self.solid = SOLID_SLIDEBOX;
	self.movetype = MOVETYPE_STEP;
	setmodel(self, "progs/knight.mdl");
	setsize(self, '-16 -16 -24', '16 16 40');
	self.health = 75;

	self.th_stand = knight_stand;
	self.th_walk = knight_walk;
	self.th_run = knight_run;
	self.th_melee = knight_atk;
	self.th_pain = knight_pain;
	self.th_die = knight_die;

	walkmonster_start();
};
