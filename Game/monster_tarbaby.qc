// Spawn (fteqcc / gmqcc -std=fteqcc compatible)
//
// tarbaby.mdl frame ranges: walk 0-24, run 25-49, jump 50-55, fly 56-59, exp 60
//
// Attacks only by bouncing into the enemy and explodes when it dies.

void() tbaby_stand = { AI_Sequence(0, 0, 0, AI_StandFrame, AI_Repeat); };

// the blob turns in place for a while, then creeps forward
void() tbaby_walk_frame =
{
	if (AI_SeqOffset() < 10)
		ai_turn();
	else
		ai_walk(2);
};

void() tbaby_walk = { AI_Sequence(0, 24, 2, tbaby_walk_frame, AI_Repeat); };

void() tbaby_run_frame =
{
	if (AI_SeqOffset() < 10)
		ai_face();
	else
		ai_run(2);
};

void() tbaby_run = { AI_Sequence(25, 49, 2, tbaby_run_frame, AI_Repeat); };

void() tbaby_jump;
void() tbaby_launch;

void() tbaby_jump_touch =
{
	local float ldmg;

	if (other.takedamage && other.classname != self.classname)
	{
		if (vlen(self.velocity) > 400)
		{
			ldmg = 10 + 10 * random();
			T_Damage(other, self, self, ldmg);
			sound(self, CHAN_WEAPON, "blob/hit1.wav", 1, ATTN_NORM);
		}
	}
	else
		sound(self, CHAN_WEAPON, "blob/land1.wav", 1, ATTN_NORM);

	if (!checkbottom(self))
	{
		if (self.flags & FL_ONGROUND)
		{
			// stuck on an edge: crawl for a moment instead
			self.touch = SUB_Null;
			self.think = self.th_run;
			self.movetype = MOVETYPE_STEP;
			self.nextthink = time + 0.1;
		}
		return;
	}

	// landed: bounce again right away
	self.touch = SUB_Null;
	self.think = tbaby_jump;
	self.nextthink = time + 0.1;
};

// Spins in the air; after four turns without landing it pushes off again
void() tbaby_fly_end =
{
	self.cnt = self.cnt + 1;
	if (self.cnt == 4)
	{
		tbaby_launch();
		return;
	}
	AI_Repeat();
};

void() tbaby_fly = { AI_Sequence(56, 59, 0, AI_NoFrameAction, tbaby_fly_end); };

void() tbaby_launch =
{
	self.frame = 54;
	self.movetype = MOVETYPE_BOUNCE;
	self.touch = tbaby_jump_touch;
	makevectors(self.angles);
	self.origin_z = self.origin_z + 1;
	self.velocity = v_forward * 600 + '0 0 200';
	self.velocity_z = self.velocity_z + random() * 150;
	if (self.flags & FL_ONGROUND)
		self.flags = self.flags - FL_ONGROUND;
	self.cnt = 0;
	self.think = tbaby_fly;
	self.nextthink = time + 0.1;
};

void() tbaby_jump_frame =
{
	ai_face();
	if (AI_SeqOffset() == 4)
		tbaby_launch();
};

void() tbaby_jump =
{
	self.movetype = MOVETYPE_STEP;
	AI_Sequence(50, 55, 0, tbaby_jump_frame, tbaby_fly);
};

// No pain animation; while airborne the bounce must not be interrupted
void(entity attacker, float damage) tbaby_pain =
{
	local float oldnext;
	local void() oldthink;

	oldthink = self.think;
	oldnext = self.nextthink;
	AI_DamageReact(attacker);
	if (self.movetype == MOVETYPE_BOUNCE)
	{
		self.think = oldthink;
		self.nextthink = oldnext;
	}
};

void() tbaby_explode =
{
	T_RadiusDamage(self, self, 120, world);
	sound(self, CHAN_VOICE, "blob/death1.wav", 1, ATTN_NORM);

	if (vlen(self.velocity) > 0)
		setorigin(self, self.origin - 8 * normalize(self.velocity));
	WriteByte(MSG_BROADCAST, SVC_TEMPENTITY);
	WriteByte(MSG_BROADCAST, TE_TAREXPLOSION);
	WriteCoord(MSG_BROADCAST, self.origin_x);
	WriteCoord(MSG_BROADCAST, self.origin_y);
	WriteCoord(MSG_BROADCAST, self.origin_z);

	BecomeExplosion();
};

void() tbaby_die =
{
	AI_MonsterDeath();
	self.takedamage = DAMAGE_NO;
	self.touch = SUB_Null;
	self.frame = 60;
	self.think = tbaby_explode;
	self.nextthink = time + 0.1;
};

void() monster_tarbaby =
{
	if (deathmatch)
	{
		remove(self);
		return;
	}
	precache_model2("progs/tarbaby.mdl");
	precache_sound2("blob/death1.wav");
	precache_sound2("blob/hit1.wav");
	precache_sound2("blob/land1.wav");
	precache_sound2("blob/sight1.wav");

	self.solid = SOLID_SLIDEBOX;
	self.movetype = MOVETYPE_STEP;
	setmodel(self, "progs/tarbaby.mdl");
	setsize(self, '-16 -16 -24', '16 16 40');
	self.health = 80;

	self.th_stand = tbaby_stand;
	self.th_walk = tbaby_walk;
	self.th_run = tbaby_run;
	self.th_missile = tbaby_jump;
	self.th_melee = tbaby_jump;
	self.th_pain = tbaby_pain;
	self.th_die = tbaby_die;

	walkmonster_start();
};
