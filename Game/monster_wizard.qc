// Scrag (fteqcc / gmqcc -std=fteqcc compatible)
//
// wizard.mdl frame ranges: hover 0-14, fly 15-28, magatt 29-41, pain 42-45,
// death 46-53

.float	idle_sound_time;	// keeps the scrag from moaning every frame

void() wiz_idle_sound =
{
	if (self.idle_sound_time > time)
		return;
	self.idle_sound_time = time + 2;
	if (random() < 0.3)
	{
		if (random() < 0.5)
			sound(self, CHAN_VOICE, "wizard/widle1.wav", 1, ATTN_IDLE);
		else
			sound(self, CHAN_VOICE, "wizard/widle2.wav", 1, ATTN_IDLE);
	}
};

void() wiz_stand = { AI_Sequence(0, 7, 0, AI_StandFrame, AI_Repeat); };

void() wiz_walk_frame =
{
	if (AI_SeqOffset() == 0)
		wiz_idle_sound();
	ai_walk(self.seq_dist);
};

void() wiz_walk = { AI_Sequence(0, 7, 8, wiz_walk_frame, AI_Repeat); };

void() wiz_run_frame =
{
	if (AI_SeqOffset() == 0)
		wiz_idle_sound();
	ai_run(self.seq_dist);
};

// straight flight at the enemy, and hovering sideways when close
void() wiz_run = { AI_Sequence(15, 28, 16, wiz_run_frame, AI_Repeat); };
void() wiz_side = { AI_Sequence(0, 7, 8, wiz_run_frame, AI_Repeat); };

// One spit from the left or right of the body (side -1 / 1)
void(float side) wiz_spit =
{
	local vector org, dir;

	if (!self.enemy || self.enemy.health <= 0)
		return;

	self.effects = self.effects | EF_MUZZLEFLASH;
	makevectors(self.angles);
	org = self.origin + side * 14 * v_right + v_forward * 14 + '0 0 30';
	dir = normalize(self.enemy.origin + self.enemy.view_ofs * 0.5 - org);

	sound(self, CHAN_WEAPON, "wizard/wattack.wav", 1, ATTN_NORM);
	launch_spike(org, dir);
	newmis.classname = "wizspike";
	setmodel(newmis, "progs/w_spike.mdl");
	setsize(newmis, '0 0 0', '0 0 0');
	newmis.velocity = dir * 600;
};

void() wiz_attack_frame =
{
	local float ofs;

	ofs = AI_SeqOffset();
	ai_face();
	if (ofs == 3)
		wiz_spit(-1);
	else if (ofs == 6)
		wiz_spit(1);
	else if (ofs == 7)
	{
		self.effects = self.effects - (self.effects & EF_MUZZLEFLASH);
		SUB_AttackFinished(2);
	}
};

void() wiz_attack = { AI_Sequence(29, 41, 0, wiz_attack_frame, AI_EndToRun); };

void(entity attacker, float damage) wiz_pain =
{
	AI_DamageReact(attacker);
	sound(self, CHAN_VOICE, "wizard/wpain.wav", 1, ATTN_NORM);
	if (AI_PainBlocked())
		return;
	if (random() * 70 > damage)
		return; // light hits do not stop it

	AI_PainFinished(0);
	AI_Sequence(42, 45, 0, AI_NoFrameAction, AI_EndToRun);
};

void() wiz_die =
{
	AI_MonsterDeath(); // clears FL_FLY so the body drops
	if (AI_TryGib("progs/h_wizard.mdl", -40))
		return;

	// tossed backwards out of the air
	self.velocity_x = -200 + 400 * random();
	self.velocity_y = -200 + 400 * random();
	self.velocity_z = 100 + 100 * random();
	if (self.flags & FL_ONGROUND)
		self.flags = self.flags - FL_ONGROUND;
	sound(self, CHAN_VOICE, "wizard/wdeath.wav", 1, ATTN_NORM);
	AI_Sequence(46, 53, 0, AI_DeathFrame, AI_EndHold);
};

void() monster_wizard =
{
	if (deathmatch)
	{
		remove(self);
		return;
	}
	precache_model("progs/wizard.mdl");
	precache_model("progs/h_wizard.mdl");
	precache_model("progs/w_spike.mdl");
	precache_sound("wizard/hit.wav"); // spit impact
	precache_sound("wizard/wattack.wav");
	precache_sound("wizard/wdeath.wav");
	precache_sound("wizard/widle1.wav");
	precache_sound("wizard/widle2.wav");
	precache_sound("wizard/wpain.wav");
	precache_sound("wizard/wsight.wav");

	self.solid = SOLID_SLIDEBOX;
	self.movetype = MOVETYPE_STEP;
	setmodel(self, "progs/wizard.mdl");
	setsize(self, '-16 -16 -24', '16 16 40');
	self.health = 80;

	self.th_stand = wiz_stand;
	self.th_walk = wiz_walk;
	self.th_run = wiz_run;
	self.th_missile = wiz_attack;
	self.th_pain = wiz_pain;
	self.th_die = wiz_die;

	flymonster_start();
};
