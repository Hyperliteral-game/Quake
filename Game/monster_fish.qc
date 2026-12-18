// Rotfish (fteqcc / gmqcc -std=fteqcc compatible)
//
// fish.mdl frame ranges: attack 0-17, death 18-38, swim 39-56, pain 57-65

void() fish_stand = { AI_Sequence(39, 56, 0, AI_StandFrame, AI_Repeat); };
void() fish_walk = { AI_Sequence(39, 56, 8, AI_WalkFrame, AI_Repeat); };

void() fish_run_frame =
{
	if (AI_SeqOffset() == 0 && random() < 0.5)
		sound(self, CHAN_VOICE, "fish/idle.wav", 1, ATTN_NORM);
	ai_run(self.seq_dist);
};

void() fish_run = { AI_Sequence(39, 56, 12, fish_run_frame, AI_Repeat); };

void() fish_bite =
{
	local float ldmg;

	if (!self.enemy)
		return;
	if (vlen(self.enemy.origin - self.origin) > 60)
		return;
	sound(self, CHAN_VOICE, "fish/bite.wav", 1, ATTN_NORM);
	ldmg = (random() + random()) * 3;
	T_Damage(self.enemy, self, self, ldmg);
};

void() fish_attack_frame =
{
	local float ofs;

	ofs = AI_SeqOffset();
	ai_charge(10);
	if (ofs == 2 || ofs == 8 || ofs == 14)
		fish_bite();
};

void() fish_attack = { AI_Sequence(0, 17, 10, fish_attack_frame, AI_EndToRun); };

void(entity attacker, float damage) fish_pain =
{
	AI_DamageReact(attacker);
	if (AI_PainBlocked())
		return;
	AI_PainFinished(0); // fish flinch on every hit except in nightmare
	AI_Sequence(57, 65, 6, AI_PainFrame, AI_EndToRun);
};

void() fish_die =
{
	AI_MonsterDeath();
	sound(self, CHAN_VOICE, "fish/death.wav", 1, ATTN_NORM);
	AI_Sequence(18, 38, 0, AI_DeathFrame, AI_EndHold);
};

void() monster_fish =
{
	if (deathmatch)
	{
		remove(self);
		return;
	}
	precache_model2("progs/fish.mdl");
	precache_sound2("fish/death.wav");
	precache_sound2("fish/bite.wav");
	precache_sound2("fish/idle.wav");

	self.solid = SOLID_SLIDEBOX;
	self.movetype = MOVETYPE_STEP;
	setmodel(self, "progs/fish.mdl");
	setsize(self, '-16 -16 -24', '16 16 24');
	self.health = 25;

	self.th_stand = fish_stand;
	self.th_walk = fish_walk;
	self.th_run = fish_run;
	self.th_die = fish_die;
	self.th_pain = fish_pain;
	self.th_melee = fish_attack;

	swimmonster_start();
};
