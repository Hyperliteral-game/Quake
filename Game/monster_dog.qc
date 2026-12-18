// Rottweiler (fteqcc / gmqcc -std=fteqcc compatible)
//
// dog.mdl frame ranges: attack 0-7, death 8-16, deathb 17-25, pain 26-31,
// painb 32-47, run 48-59, leap 60-68, stand 69-77, walk 78-85

void() dog_stand = { AI_Sequence(69, 77, 0, AI_StandFrame, AI_Repeat); };

void() dog_walk_frame =
{
	if (AI_SeqOffset() == 0 && random() < 0.2)
		sound(self, CHAN_VOICE, "dog/idle.wav", 1, ATTN_IDLE);
	ai_walk(self.seq_dist);
};

void() dog_walk = { AI_Sequence(78, 85, 8, dog_walk_frame, AI_Repeat); };

void() dog_run_frame =
{
	if (AI_SeqOffset() == 0 && random() < 0.2)
		sound(self, CHAN_VOICE, "dog/idle.wav", 1, ATTN_IDLE);
	ai_run(self.seq_dist);
};

void() dog_run = { AI_Sequence(48, 59, 32, dog_run_frame, AI_Repeat); };

void() dog_bite =
{
	local float ldmg;

	if (!self.enemy)
		return;
	ai_charge(10);
	if (!Damage_CanReach(self.enemy, self))
		return;
	if (vlen(self.enemy.origin - self.origin) > 100)
		return;
	ldmg = (random() + random() + random()) * 8;
	T_Damage(self.enemy, self, self, ldmg);
};

void() dog_attack_frame =
{
	local float ofs;

	ofs = AI_SeqOffset();
	if (ofs == 0)
		sound(self, CHAN_VOICE, "dog/dattack1.wav", 1, ATTN_NORM);
	if (ofs == 3)
		dog_bite();
	else
		ai_charge(10);
};

void() dog_attack = { AI_Sequence(0, 7, 10, dog_attack_frame, AI_EndToRun); };

void() dog_leap;

// The leap only hurts while the dog still flies fast
void() dog_jump_touch =
{
	local float ldmg;

	if (self.health <= 0)
		return;

	if (other.takedamage)
	{
		if (vlen(self.velocity) > 300)
		{
			ldmg = 10 + 10 * random();
			T_Damage(other, self, self, ldmg);
		}
	}

	if (!checkbottom(self))
	{
		if (self.flags & FL_ONGROUND)
		{
			// landed on an edge: jump again
			self.touch = SUB_Null;
			self.think = dog_leap;
			self.nextthink = time + 0.1;
		}
		return; // still in the air
	}

	self.touch = SUB_Null;
	self.think = self.th_run;
	self.nextthink = time + 0.1;
};

void() dog_leap_frame =
{
	local float ofs;

	ofs = AI_SeqOffset();
	if (ofs == 0)
	{
		ai_face();
		self.leap_timeout = time + 3; // fallback if the touch never comes
	}
	else if (ofs == 1)
	{
		ai_face();
		self.touch = dog_jump_touch;
		makevectors(self.angles);
		self.origin_z = self.origin_z + 1;
		self.velocity = v_forward * 300 + '0 0 200';
		if (self.flags & FL_ONGROUND)
			self.flags = self.flags - FL_ONGROUND;
	}
};

// Hold the last leap frame until the landing touch, or give up after a while
void() dog_leap_hold =
{
	if (time > self.leap_timeout)
	{
		self.touch = SUB_Null;
		self.th_run();
		return;
	}
	self.think = dog_leap_hold;
	self.nextthink = time + 0.1;
};

void() dog_leap = { AI_Sequence(60, 68, 0, dog_leap_frame, dog_leap_hold); };

void(entity attacker, float damage) dog_pain =
{
	AI_DamageReact(attacker);
	if (AI_PainBlocked())
		return;
	// dogs flinch on every hit; only nightmare spaces it (5 seconds)
	AI_PainFinished(0);

	sound(self, CHAN_VOICE, "dog/dpain1.wav", 1, ATTN_NORM);
	if (random() > 0.5)
		AI_Sequence(26, 31, 0, AI_NoFrameAction, AI_EndToRun);
	else
		AI_Sequence(32, 47, 2, AI_PainFrame, AI_EndToRun);
};

void() dog_die =
{
	AI_MonsterDeath();
	if (AI_TryGib("progs/h_dog.mdl", -35))
		return;

	sound(self, CHAN_VOICE, "dog/ddeath.wav", 1, ATTN_NORM);
	if (random() > 0.5)
		AI_Sequence(8, 16, 0, AI_DeathFrame, AI_EndHold);
	else
		AI_Sequence(17, 25, 0, AI_DeathFrame, AI_EndHold);
};

void() monster_dog =
{
	if (deathmatch)
	{
		remove(self);
		return;
	}
	precache_model("progs/dog.mdl");
	precache_model("progs/h_dog.mdl");
	precache_sound("dog/dattack1.wav");
	precache_sound("dog/ddeath.wav");
	precache_sound("dog/dpain1.wav");
	precache_sound("dog/dsight.wav");
	precache_sound("dog/idle.wav");

	self.solid = SOLID_SLIDEBOX;
	self.movetype = MOVETYPE_STEP;
	setmodel(self, "progs/dog.mdl");
	setsize(self, '-32 -32 -24', '32 32 40');
	self.health = 25;

	self.th_stand = dog_stand;
	self.th_walk = dog_walk;
	self.th_run = dog_run;
	self.th_pain = dog_pain;
	self.th_die = dog_die;
	self.th_melee = dog_attack;
	self.th_missile = dog_leap;

	walkmonster_start();
};
