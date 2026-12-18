// Fiend (fteqcc / gmqcc -std=fteqcc compatible)
//
// demon.mdl frame ranges: stand 0-12, walk 13-20, run 21-26, leap 27-38,
// pain 39-44, death 45-53, attacka 54-68

void() demon_stand = { AI_Sequence(0, 12, 0, AI_StandFrame, AI_Repeat); };

void() demon_walk_frame =
{
	if (AI_SeqOffset() == 0 && random() < 0.2)
		sound(self, CHAN_VOICE, "demon/idle1.wav", 1, ATTN_IDLE);
	ai_walk(self.seq_dist);
};

void() demon_walk = { AI_Sequence(13, 20, 7, demon_walk_frame, AI_Repeat); };

void() demon_run_frame =
{
	if (AI_SeqOffset() == 0 && random() < 0.2)
		sound(self, CHAN_VOICE, "demon/idle1.wav", 1, ATTN_IDLE);
	ai_run(self.seq_dist);
};

void() demon_run = { AI_Sequence(21, 26, 23.5, demon_run_frame, AI_Repeat); };

// Claw swipe; side throws the blood to the right (+) or left (-)
void(float side) demon_claw =
{
	local float ldmg;

	ai_face();
	walkmove(self.ideal_yaw, 12); // lunge in

	if (vlen(self.enemy.origin - self.origin) > 100)
		return;
	if (!Damage_CanReach(self.enemy, self))
		return;

	sound(self, CHAN_WEAPON, "demon/dhit2.wav", 1, ATTN_NORM);
	ldmg = 10 + 5 * random();
	T_Damage(self.enemy, self, self, ldmg);

	makevectors(self.angles);
	Blood_Spray(self.origin + v_forward * 16, side * v_right, ldmg);
};

void() demon_attack_frame =
{
	local float ofs;

	ofs = AI_SeqOffset();
	if (ofs == 4)
		demon_claw(200);
	else if (ofs == 10)
		demon_claw(-200);
	else
		ai_charge(4);
};

void() demon_attack = { AI_Sequence(54, 68, 0, demon_attack_frame, AI_EndToRun); };

void() demon_leap;

// Ends the leap: no more touches, and the next think after a short pause.
void(void() next) demon_leap_end =
{
	self.touch = SUB_Null;
	self.think = next;
	self.nextthink = time + 0.1;
};

// Touch during a leap. Only a hit at full leap speed hurts. Solid ground under
// the fiend ends the leap; standing on an edge with nothing below starts another.
void() demon_leap_touch =
{
	if (self.health <= 0)
		return;

	if (other.takedamage && vlen(self.velocity) > 400)
		T_Damage(other, self, self, 40 + 10 * random());

	if (checkbottom(self))
	{
		sound(self, CHAN_BODY, "demon/dland2.wav", 1, ATTN_NORM);
		demon_leap_end(self.th_run);
	}
	else if (self.flags & FL_ONGROUND)
		demon_leap_end(demon_leap);
};

void() demon_leap_frame =
{
	local float ofs;

	ofs = AI_SeqOffset();
	if (ofs < 2)
		ai_face();
	if (ofs == 0)
		self.leap_timeout = time + 3; // fallback if the touch never comes
	else if (ofs == 2)
	{
		ai_face();
		sound(self, CHAN_VOICE, "demon/djump.wav", 1, ATTN_NORM);
		self.touch = demon_leap_touch;
		makevectors(self.angles);
		self.origin_z = self.origin_z + 1;
		self.velocity = v_forward * 600 + '0 0 250';
		if (self.flags & FL_ONGROUND)
			self.flags = self.flags - FL_ONGROUND;
	}
};

// Hold the last leap frame until landing, or give up after a while
void() demon_leap_hold =
{
	if (time > self.leap_timeout)
	{
		self.touch = SUB_Null;
		self.th_run();
		return;
	}
	self.think = demon_leap_hold;
	self.nextthink = time + 0.1;
};

void() demon_leap = { AI_Sequence(27, 38, 0, demon_leap_frame, demon_leap_hold); };

void(entity attacker, float damage) demon_pain =
{
	AI_DamageReact(attacker);
	if (self.touch == demon_leap_touch)
		return; // no pain in mid leap
	if (AI_PainBlocked())
		return;

	AI_PainFinished(1);
	sound(self, CHAN_VOICE, "demon/dpain1.wav", 1, ATTN_NORM);
	if (random() * 200 > damage)
		return; // only big hits make it flinch
	AI_Sequence(39, 44, 0, AI_NoFrameAction, AI_EndToRun);
};

void() demon_die =
{
	AI_MonsterDeath();
	if (AI_TryGib("progs/h_demon.mdl", -80))
		return;

	sound(self, CHAN_VOICE, "demon/ddeath.wav", 1, ATTN_NORM);
	AI_Sequence(45, 53, 0, AI_DeathFrame, AI_EndHold);
};

void() monster_demon1 =
{
	if (deathmatch)
	{
		remove(self);
		return;
	}
	precache_model("progs/demon.mdl");
	precache_model("progs/h_demon.mdl");
	precache_sound("demon/ddeath.wav");
	precache_sound("demon/dhit2.wav");
	precache_sound("demon/djump.wav");
	precache_sound("demon/dpain1.wav");
	precache_sound("demon/idle1.wav");
	precache_sound("demon/sight2.wav");
	precache_sound("demon/dland2.wav");

	self.solid = SOLID_SLIDEBOX;
	self.movetype = MOVETYPE_STEP;
	setmodel(self, "progs/demon.mdl");
	setsize(self, VEC_HULL2_MIN, VEC_HULL2_MAX);
	self.health = 300;

	self.th_stand = demon_stand;
	self.th_walk = demon_walk;
	self.th_run = demon_run;
	self.th_die = demon_die;
	self.th_melee = demon_attack;
	self.th_missile = demon_leap;
	self.th_pain = demon_pain;

	walkmonster_start();
};
