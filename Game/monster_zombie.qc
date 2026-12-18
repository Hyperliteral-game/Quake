// Zombie (fteqcc / gmqcc -std=fteqcc compatible)
//
// zombie.mdl frame ranges: stand 0-14, walk 15-33, run 34-51, atta 52-64,
// attb 65-78, attc 79-90, paina 91-102, painb 103-130, painc 131-148,
// paind 149-161, paine 162-191, cruc 192-197
//
// A zombie can only be killed by gibbing it: its health is set back to 60
// on every hit, so only 60 or more damage at once brings it to zero. Big
// hits knock it down; it gets up again once there is room.

float	ZOMBIE_CRUCIFIED = 1;

.float	inpain;		// 0 standing, 1 short pain, 2 lying on the ground

void() zombie_stand = { AI_Sequence(0, 14, 0, AI_StandFrame, AI_Repeat); };

void() zombie_walk_frame =
{
	if (AI_SeqOffset() == 18 && random() < 0.2)
		sound(self, CHAN_VOICE, "zombie/z_idle.wav", 1, ATTN_IDLE);
	ai_walk(self.seq_dist);
};

void() zombie_walk = { AI_Sequence(15, 33, 0.7, zombie_walk_frame, AI_Repeat); };

void() zombie_run_frame =
{
	local float ofs;

	ofs = AI_SeqOffset();
	if (ofs == 0)
	{
		self.inpain = 0;
		if (random() < 0.1)
			sound(self, CHAN_VOICE, "zombie/z_idle.wav", 1, ATTN_IDLE);
	}
	else if (ofs == 17 && random() > 0.8)
		sound(self, CHAN_VOICE, "zombie/z_idle1.wav", 1, ATTN_IDLE);
	ai_run(self.seq_dist);
};

void() zombie_run = { AI_Sequence(34, 51, 2.7, zombie_run_frame, AI_Repeat); };

// Crucified zombies only twitch on their wall
void() zombie_cruc =
{
	if (random() < 0.1)
		sound(self, CHAN_VOICE, "zombie/idle_w2.wav", 1, ATTN_STATIC);
	self.frame = self.frame + 1;
	if (self.frame < 192 || self.frame > 197)
		self.frame = 192;
	self.think = zombie_cruc;
	self.nextthink = time + 0.1 + random() * 0.1;
};

//
// Flesh throwing
//

void() zombie_gib_touch =
{
	if (other == self.owner)
		return;

	if (other.takedamage)
	{
		T_Damage(other, self, self.owner, 10);
		sound(self, CHAN_WEAPON, "zombie/z_hit.wav", 1, ATTN_NORM);
		remove(self);
		return;
	}

	// missed: the chunk lies on the floor until it is removed
	sound(self, CHAN_WEAPON, "zombie/z_miss.wav", 1, ATTN_NORM);
	self.velocity = '0 0 0';
	self.avelocity = '0 0 0';
	self.touch = SUB_Remove;
};

// st is the throwing hand: forward, right, up from the body center
void(vector st) zombie_throw =
{
	local entity missile;
	local vector org;

	sound(self, CHAN_WEAPON, "zombie/z_shot1.wav", 1, ATTN_NORM);

	makevectors(self.angles);
	org = self.origin + st_x * v_forward + st_y * v_right + (st_z - 24) * v_up;

	missile = spawn();
	missile.owner = self;
	missile.movetype = MOVETYPE_BOUNCE;
	missile.solid = SOLID_BBOX;
	missile.classname = "zombie_gib";

	missile.velocity = normalize(self.enemy.origin - org) * 600;
	missile.velocity_z = 200;
	missile.avelocity = '3000 1000 2000';
	missile.touch = zombie_gib_touch;
	missile.think = SUB_Remove;
	missile.nextthink = time + 2.5;

	setmodel(missile, "progs/zom_gib.mdl");
	setsize(missile, '0 0 0', '0 0 0');
	setorigin(missile, org);
};

void() zombie_atta_frame =
{
	ai_face();
	if (AI_SeqOffset() == 12)
		zombie_throw('-10 -22 30');
};

void() zombie_attb_frame =
{
	ai_face();
	if (AI_SeqOffset() == 13)
		zombie_throw('-10 -24 29');
};

void() zombie_attc_frame =
{
	ai_face();
	if (AI_SeqOffset() == 11)
		zombie_throw('-12 -19 29');
};

void() zombie_missile =
{
	local float r;

	r = random();
	if (r < 0.3)
		AI_Sequence(52, 64, 0, zombie_atta_frame, AI_EndToRun);
	else if (r < 0.6)
		AI_Sequence(65, 78, 0, zombie_attb_frame, AI_EndToRun);
	else
		AI_Sequence(79, 90, 0, zombie_attc_frame, AI_EndToRun);
};

//
// Pain
//

void() zombie_pain_done =
{
	self.inpain = 0;
	self.th_run();
};

void() zombie_paina_frame =
{
	if (AI_SeqOffset() == 0)
		sound(self, CHAN_VOICE, "zombie/z_pain.wav", 1, ATTN_NORM);
	ai_painforward(1);
};

// stumbles and drops to the knees for a moment
void() zombie_painb_frame =
{
	local float ofs;

	ofs = AI_SeqOffset();
	if (ofs == 0)
		sound(self, CHAN_VOICE, "zombie/z_pain1.wav", 1, ATTN_NORM);
	else if (ofs == 8)
		sound(self, CHAN_BODY, "zombie/z_fall.wav", 1, ATTN_NORM);
	if (ofs < 4)
		ai_pain(2);
};

void() zombie_painc_frame =
{
	if (AI_SeqOffset() == 0)
		sound(self, CHAN_VOICE, "zombie/z_pain1.wav", 1, ATTN_NORM);
	ai_painforward(1);
};

void() zombie_paind_frame =
{
	if (AI_SeqOffset() == 0)
		sound(self, CHAN_VOICE, "zombie/z_pain.wav", 1, ATTN_NORM);
};

// Knocked down: falls, lies still for 5 seconds, then gets up when there is room
void() zombie_paine_frame =
{
	local float ofs;

	ofs = AI_SeqOffset();
	if (ofs == 0)
		sound(self, CHAN_VOICE, "zombie/z_pain.wav", 1, ATTN_NORM);
	if (ofs < 9)
		ai_pain(2);
	else if (ofs == 9)
	{
		sound(self, CHAN_BODY, "zombie/z_fall.wav", 1, ATTN_NORM);
		self.solid = SOLID_NOT;
	}
	else if (ofs == 10)
	{
		self.nextthink = time + 5;
		self.health = 60;
	}
	else if (ofs == 11)
	{
		// something stands on the body: keep lying and try again later
		self.solid = SOLID_SLIDEBOX;
		if (!walkmove(0, 0))
		{
			self.solid = SOLID_NOT;
			self.frame = self.seq_first + 10;
			self.nextthink = time + 5;
			return;
		}
		sound(self, CHAN_VOICE, "zombie/z_idle.wav", 1, ATTN_IDLE);
	}
};

void() zombie_fall_down =
{
	self.inpain = 2;
	AI_Sequence(162, 191, 0, zombie_paine_frame, zombie_pain_done);
};

void(entity attacker, float take) zombie_pain =
{
	local float r, oldnext;
	local void() oldthink;

	oldthink = self.think;
	oldnext = self.nextthink;
	AI_DamageReact(attacker);
	self.health = 60; // always: zombies only die from a single big hit

	if (self.inpain == 2)
	{
		// already on the ground: a new enemy must not make it stand up early
		self.think = oldthink;
		self.nextthink = oldnext;
		return;
	}
	if (take < 9)
		return; // too weak to notice
	if (take >= 25)
	{
		zombie_fall_down();
		return;
	}
	if (self.inpain)
	{
		// hit again while flinching: stay in pain longer
		self.pain_finished = time + 3;
		return;
	}
	if (self.pain_finished > time)
	{
		// hit again shortly after a pain: knocked down
		zombie_fall_down();
		return;
	}

	self.inpain = 1;
	r = random();
	if (r < 0.25)
		AI_Sequence(91, 102, 0, zombie_paina_frame, zombie_pain_done);
	else if (r < 0.5)
		AI_Sequence(103, 130, 0, zombie_painb_frame, zombie_pain_done);
	else if (r < 0.75)
		AI_Sequence(131, 148, 0, zombie_painc_frame, zombie_pain_done);
	else
		AI_Sequence(149, 161, 0, zombie_paind_frame, zombie_pain_done);
};

// Killed only by gibbing
void() zombie_die =
{
	AI_MonsterDeath();
	sound(self, CHAN_VOICE, "zombie/z_gib.wav", 1, ATTN_NORM);
	Gib_Throw("progs/gib1.mdl", self.health);
	Gib_Throw("progs/gib2.mdl", self.health);
	Gib_Throw("progs/gib3.mdl", self.health);
	Gib_Head("progs/h_zombie.mdl", self.health);
};

void() monster_zombie =
{
	if (deathmatch)
	{
		remove(self);
		return;
	}
	precache_model("progs/zombie.mdl");
	precache_model("progs/h_zombie.mdl");
	precache_model("progs/zom_gib.mdl");
	precache_model("progs/gib1.mdl");
	precache_model("progs/gib2.mdl");
	precache_model("progs/gib3.mdl");
	precache_sound("zombie/z_idle.wav");
	precache_sound("zombie/z_idle1.wav");
	precache_sound("zombie/z_shot1.wav");
	precache_sound("zombie/z_gib.wav");
	precache_sound("zombie/z_pain.wav");
	precache_sound("zombie/z_pain1.wav");
	precache_sound("zombie/z_fall.wav");
	precache_sound("zombie/z_miss.wav");
	precache_sound("zombie/z_hit.wav");
	precache_sound("zombie/idle_w2.wav");

	self.solid = SOLID_SLIDEBOX;
	self.movetype = MOVETYPE_STEP;
	setmodel(self, "progs/zombie.mdl");
	setsize(self, '-16 -16 -24', '16 16 40');
	self.health = 60;

	self.th_stand = zombie_stand;
	self.th_walk = zombie_walk;
	self.th_run = zombie_run;
	self.th_pain = zombie_pain;
	self.th_die = zombie_die;
	self.th_missile = zombie_missile;

	if (self.spawnflags & ZOMBIE_CRUCIFIED)
	{
		// decoration: cannot move or be hurt, not counted as a monster
		self.movetype = MOVETYPE_NONE;
		self.takedamage = DAMAGE_NO;
		self.frame = 192;
		self.think = zombie_cruc;
		self.nextthink = time + 0.1 + random() * 0.1;
		return;
	}

	walkmonster_start();
};
