// Grunt (fteqcc / gmqcc -std=fteqcc compatible)
//
// soldier.mdl frame ranges: stand 0-7, death 8-17, deathc 18-28, load 29-39,
// pain 40-45, painb 46-59, painc 60-72, run 73-80, shoot 81-89, prowl 90-113

void() army_stand = { AI_Sequence(0, 7, 0, AI_StandFrame, AI_Repeat); };

void() army_walk_frame =
{
	if (AI_SeqOffset() == 0 && random() < 0.2)
		sound(self, CHAN_VOICE, "soldier/idle.wav", 1, ATTN_IDLE);
	ai_walk(self.seq_dist);
};

void() army_walk = { AI_Sequence(90, 113, 1.8, army_walk_frame, AI_Repeat); };

void() army_run_frame =
{
	if (AI_SeqOffset() == 0 && random() < 0.2)
		sound(self, CHAN_VOICE, "soldier/idle.wav", 1, ATTN_IDLE);
	ai_run(self.seq_dist);
};

void() army_run = { AI_Sequence(73, 80, 11, army_run_frame, AI_Repeat); };

// One shotgun blast, aimed where the enemy will be a fifth of a second ago
// so a moving player can sidestep it
void() army_fire =
{
	local vector dir;
	local entity en;

	ai_face();
	sound(self, CHAN_WEAPON, "soldier/sattck1.wav", 1, ATTN_NORM);
	en = self.enemy;
	dir = en.origin - en.velocity * 0.2;
	dir = normalize(dir - self.origin);
	Bullets_Fire(4, dir, '0.1 0.1 0');
	self.effects = self.effects | EF_MUZZLEFLASH;
};

void() army_atk;

void() army_atk_frame =
{
	local float ofs;

	ofs = AI_SeqOffset();
	if (ofs == 0)
		enemy_clear_muzzleflash();
	ai_face();
	if (ofs == 3)
		army_fire();
	else if (ofs == 4)
		enemy_clear_muzzleflash();
	else if (ofs == 6)
		SUB_CheckRefire(army_atk); // nightmare grunts fire again at once
};

void() army_atk = { AI_Sequence(81, 89, 0, army_atk_frame, AI_EndToRun); };

void(entity attacker, float damage) enemy_pain =
{
	local float r;

	AI_DamageReact(attacker);
	if (AI_PainBlocked())
		return;

	enemy_clear_muzzleflash();
	r = random();
	if (r < 0.2)
	{
		AI_PainFinished(0.6);
		sound(self, CHAN_VOICE, "soldier/pain1.wav", 1, ATTN_NORM);
		AI_Sequence(40, 45, 1, AI_PainFrame, AI_EndToRun);
	}
	else if (r < 0.6)
	{
		AI_PainFinished(1.1);
		sound(self, CHAN_VOICE, "soldier/pain2.wav", 1, ATTN_NORM);
		AI_Sequence(46, 59, 1, AI_PainFrame, AI_EndToRun);
	}
	else
	{
		AI_PainFinished(1.1);
		sound(self, CHAN_VOICE, "soldier/pain2.wav", 1, ATTN_NORM);
		AI_Sequence(60, 72, 1, AI_PainFrame, AI_EndToRun);
	}
};

void() army_die_10 =
{
	self.frame = 17;
	self.nextthink = -1; // the corpse stays
};

void() army_die_9  = { self.frame = 16; self.think = army_die_10; self.nextthink = time + 0.1; };
void() army_die_8  = { self.frame = 15; self.think = army_die_9;  self.nextthink = time + 0.1; };
void() army_die_7  = { self.frame = 14; self.think = army_die_8;  self.nextthink = time + 0.1; };
void() army_die_6  = { self.frame = 13; self.think = army_die_7;  self.nextthink = time + 0.1; };
void() army_die_5  = { self.frame = 12; self.think = army_die_6;  self.nextthink = time + 0.1; };
void() army_die_4  = { self.frame = 11; self.think = army_die_5;  self.nextthink = time + 0.1; };
void() army_die_3  = { self.frame = 10; self.think = army_die_4;  self.nextthink = time + 0.1; self.solid = SOLID_NOT; };
void() army_die_2  = { self.frame = 9;  self.think = army_die_3;  self.nextthink = time + 0.1; };
void() army_die_1  = { self.frame = 8;  self.think = army_die_2;  self.nextthink = time + 0.1; };

// Backwards fall, stepping back while dropping
void() army_diec_frame =
{
	local float ofs;

	ofs = AI_SeqOffset();
	if (ofs == 2)
		self.solid = SOLID_NOT;
	if (ofs >= 1 && ofs <= 4)
		ai_back(5);
};

void() enemy_die =
{
	enemy_clear_muzzleflash();
	AI_MonsterDeath();

	if (AI_TryGib("progs/h_guard.mdl", -35))
		return;

	sound(self, CHAN_VOICE, "soldier/death1.wav", 1, ATTN_NORM);

	// the backpack carries a few shells
	self.ammo_shells = 5;
	DropBackpack();

	if (random() < 0.5)
		army_die_1();
	else
		AI_Sequence(18, 28, 0, army_diec_frame, AI_EndHold);
};

// Kept name of the original start function: grunts are walking monsters
void() enemy_start_floor =
{
	walkmonster_start_go();
};

void() monster_army =
{
	if (deathmatch)
	{
		remove(self);
		return;
	}

	precache_model("progs/soldier.mdl");
	precache_model("progs/h_guard.mdl");
	precache_sound("soldier/death1.wav");
	precache_sound("soldier/idle.wav");
	precache_sound("soldier/pain1.wav");
	precache_sound("soldier/pain2.wav");
	precache_sound("soldier/sattck1.wav");
	precache_sound("soldier/sight1.wav");
	precache_sound("player/udeath.wav"); // gib death

	self.solid = SOLID_SLIDEBOX;
	self.movetype = MOVETYPE_STEP;

	setmodel(self, "progs/soldier.mdl");
	setsize(self, '-16 -16 -24', '16 16 40');

	self.health = 30;

	self.th_stand = army_stand;
	self.th_walk = army_walk;
	self.th_run = army_run;
	self.th_missile = army_atk;
	self.th_pain = enemy_pain;
	self.th_die = enemy_die;

	walkmonster_start();
	self.think = enemy_start_floor;
};
