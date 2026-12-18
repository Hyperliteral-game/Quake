// Monster AI (fteqcc / gmqcc -std=fteqcc compatible)
//
// Every monster runs the same loop: stand or patrol until FindTarget sees or
// hears a player, then run at the enemy and let CheckAnyAttack pick melee or
// missile attacks. Animations are frame index ranges (the model frame names
// are generic), played by AI_Sequence with one action per frame.

// Per monster attack checks, defined in fight.qc
float() CheckAttack;
float() SoldierCheckAttack;
float() OgreCheckAttack;
float() DogCheckAttack;
float() DemonCheckAttack;
float() ShamCheckAttack;
float() WizardCheckAttack;

void() HuntTarget;
void() SightSound;
void() enemy_stand_think;
void() enemy_walk_think;
void() enemy_run_think;
void() enemy_attack_think;
void() enemy_attack_fire;

// Results of the last ai_run look at the enemy, shared with fight.qc
float	enemy_vis;
float	enemy_infront;
float	enemy_range;
float	enemy_yaw;
float	ai_movedist;		// distance of the current ai_run step, used when sliding

.float	pausetime;		// standing monsters start patrolling after this time
.float	leap_timeout;		// leaping monsters give up waiting for the landing after this time

// Animation sequence state
.float	seq_first, seq_last;	// frame range being played
.float	seq_dist;		// move distance handed to the per frame action
.void()	seq_frame;		// called on every frame of the sequence
.void()	seq_end;		// called once the last frame has been shown

//
// Animation sequences
//

void() AI_SequenceThink =
{
	if (self.frame >= self.seq_last)
	{
		// The end callback decides what comes next (loop, run, hold the corpse...)
		self.seq_end();
		return;
	}
	self.frame = self.frame + 1;
	// think is set before the action, so an action that starts another
	// sequence (sight, attack, pain) overrides it
	self.think = AI_SequenceThink;
	self.nextthink = time + 0.1;
	self.seq_frame();
};

void(float first, float last, float dist, void() action, void() done) AI_Sequence =
{
	self.seq_first = first;
	self.seq_last = last;
	self.seq_dist = dist;
	self.seq_frame = action;
	self.seq_end = done;
	self.frame = first;
	self.think = AI_SequenceThink;
	self.nextthink = time + 0.1;
	self.seq_frame();
};

// Frame offset inside the current sequence, 0 on its first frame
float() AI_SeqOffset =
{
	return self.frame - self.seq_first;
};

// Sequence end callbacks
void() AI_Repeat = { AI_Sequence(self.seq_first, self.seq_last, self.seq_dist, self.seq_frame, self.seq_end); };
void() AI_EndToRun = { self.th_run(); };
void() AI_EndHold = { self.nextthink = -1; };

//
// Small helpers
//

float(float v) AI_AngleMod =
{
	while (v >= 360)
		v = v - 360;
	while (v < 0)
		v = v + 360;
	return v;
};

float() AI_CRandom =
{
	return 2 * (random() - 0.5);
};

// Nightmare skill keeps monsters from flinching more than once every 5 seconds
float() AI_PainBlocked =
{
	if (self.pain_finished > time)
		return TRUE;
	return FALSE;
};

void(float delay) AI_PainFinished =
{
	self.pain_finished = time + delay;
	if (skill == 3)
		self.pain_finished = time + 5;
};

//
// Senses
//

float(entity targ) range =
{
	local vector spot1, spot2;
	local float r;

	spot1 = self.origin + self.view_ofs;
	spot2 = targ.origin + targ.view_ofs;
	r = vlen(spot1 - spot2);
	if (r < 120)
		return RANGE_MELEE;
	if (r < 500)
		return RANGE_NEAR;
	if (r < 1000)
		return RANGE_MID;
	return RANGE_FAR;
};

float(entity targ) visible =
{
	local vector spot1, spot2;

	spot1 = self.origin + self.view_ofs;
	spot2 = targ.origin + targ.view_ofs;
	traceline(spot1, spot2, TRUE, self); // monsters do not block sight

	// a line crossing a water surface does not count as sight
	if (trace_inopen && trace_inwater)
		return FALSE;
	if (trace_fraction == 1)
		return TRUE;
	return FALSE;
};

float(entity targ) infront =
{
	local vector dir;

	makevectors(self.angles);
	dir = normalize(targ.origin - self.origin);
	if (dir * v_forward > 0.3)
		return TRUE;
	return FALSE;
};

float() FacingIdeal =
{
	local float delta;

	delta = AI_AngleMod(self.angles_y - self.ideal_yaw);
	if (delta > 45 && delta < 315)
		return FALSE;
	return TRUE;
};

void() SightSound =
{
	local float r;

	if (self.classname == "monster_army")
		sound(self, CHAN_VOICE, "soldier/sight1.wav", 1, ATTN_NORM);
	else if (self.classname == "monster_dog")
		sound(self, CHAN_VOICE, "dog/dsight.wav", 1, ATTN_NORM);
	else if (self.classname == "monster_knight")
		sound(self, CHAN_VOICE, "knight/ksight.wav", 1, ATTN_NORM);
	else if (self.classname == "monster_hell_knight")
		sound(self, CHAN_VOICE, "hknight/sight1.wav", 1, ATTN_NORM);
	else if (self.classname == "monster_ogre")
		sound(self, CHAN_VOICE, "ogre/ogwake.wav", 1, ATTN_NORM);
	else if (self.classname == "monster_wizard")
		sound(self, CHAN_VOICE, "wizard/wsight.wav", 1, ATTN_NORM);
	else if (self.classname == "monster_zombie")
		sound(self, CHAN_VOICE, "zombie/z_idle.wav", 1, ATTN_NORM);
	else if (self.classname == "monster_demon1")
		sound(self, CHAN_VOICE, "demon/sight2.wav", 1, ATTN_NORM);
	else if (self.classname == "monster_shambler")
		sound(self, CHAN_VOICE, "shambler/ssight.wav", 1, ATTN_NORM);
	else if (self.classname == "monster_shalrath")
		sound(self, CHAN_VOICE, "shalrath/sight.wav", 1, ATTN_NORM);
	else if (self.classname == "monster_tarbaby")
		sound(self, CHAN_VOICE, "blob/sight1.wav", 1, ATTN_NORM);
	else if (self.classname == "monster_enforcer")
	{
		r = random();
		if (r < 0.25)
			sound(self, CHAN_VOICE, "enforcer/sight1.wav", 1, ATTN_NORM);
		else if (r < 0.5)
			sound(self, CHAN_VOICE, "enforcer/sight2.wav", 1, ATTN_NORM);
		else if (r < 0.75)
			sound(self, CHAN_VOICE, "enforcer/sight3.wav", 1, ATTN_NORM);
		else
			sound(self, CHAN_VOICE, "enforcer/sight4.wav", 1, ATTN_NORM);
	}
	// fish make no sight sound
};

void() HuntTarget =
{
	self.goalentity = self.enemy;
	self.think = self.th_run;
	self.ideal_yaw = vectoyaw(self.enemy.origin - self.origin);
	self.nextthink = time + 0.1;
	SUB_AttackFinished(1); // a short pause before the first attack
};

void() FoundTarget =
{
	if (self.enemy.classname == "player")
	{
		// monsters that can hear this one wake up as well (see FindTarget)
		sight_entity = self;
		sight_entity_time = time;
	}
	self.show_hostile = time + 1;
	SightSound();
	HuntTarget();
};

// Zombies use spawnflag 1 for "crucified", so their ambush flag is 2
float() AI_IsAmbusher =
{
	if (self.classname == "monster_zombie")
		return self.spawnflags & 2;
	return self.spawnflags & SPAWNFLAG_AMBUSH;
};

// Looks for a player once per call. A monster that woke up in the last
// frame is "heard" by every non ambush monster that checks this frame;
// otherwise checkclient hands out one potentially visible client.
float() FindTarget =
{
	local entity client;
	local float r;

	if (sight_entity_time >= time - 0.1 && !AI_IsAmbusher())
	{
		client = sight_entity;
		if (client.enemy == self.enemy)
			return FALSE;
	}
	else
	{
		client = checkclient();
		if (!client)
			return FALSE;
	}

	if (client == self.enemy)
		return FALSE;
	if (client.flags & FL_NOTARGET)
		return FALSE;
	if (client.items & IT_INVISIBILITY)
		return FALSE;

	r = range(client);
	if (r == RANGE_FAR)
		return FALSE;
	if (!visible(client))
		return FALSE;

	if (r == RANGE_NEAR)
	{
		// close by: noticed when in front or when the player just fired
		if (client.show_hostile < time && !infront(client))
			return FALSE;
	}
	else if (r == RANGE_MID)
	{
		if (!infront(client))
			return FALSE;
	}

	// a heard monster hands over its own enemy
	self.enemy = client;
	if (self.enemy.classname != "player")
	{
		self.enemy = self.enemy.enemy;
		if (self.enemy.classname != "player")
		{
			self.enemy = world;
			return FALSE;
		}
	}

	FoundTarget();
	return TRUE;
};

// Infighting: called first inside every monster th_pain. A monster hurt by
// another monster or a client turns on it, remembering the player to come
// back to. Monsters of the same kind ignore each other, except grunts.
void(entity attacker) AI_DamageReact =
{
	if (!(self.flags & FL_MONSTER))
		return;
	if (self.health <= 0)
		return;
	if (attacker == world || attacker == self || attacker == self.enemy)
		return;
	if (!(attacker.flags & (FL_CLIENT | FL_MONSTER)))
		return;
	if (attacker.classname == self.classname && self.classname != "monster_army")
		return;

	if (self.enemy.classname == "player")
		self.oldenemy = self.enemy;
	self.enemy = attacker;
	FoundTarget();
};

//
// Movement steps, called from the animation frames
//

void(float dist) ai_forward =
{
	walkmove(self.angles_y, dist);
};

void(float dist) ai_back =
{
	walkmove(self.angles_y + 180, dist);
};

void(float dist) ai_pain =
{
	ai_back(dist);
};

void(float dist) ai_painforward =
{
	walkmove(self.ideal_yaw, dist);
};

void() ai_face =
{
	self.ideal_yaw = vectoyaw(self.enemy.origin - self.origin);
	ChangeYaw();
};

void(float dist) ai_charge =
{
	ai_face();
	movetogoal(dist);
};

// Steps sideways around the enemy while swinging
void() ai_charge_side =
{
	local vector dtemp;
	local float heading;

	self.ideal_yaw = vectoyaw(self.enemy.origin - self.origin);
	ChangeYaw();
	makevectors(self.angles);
	dtemp = self.enemy.origin - 30 * v_right;
	heading = vectoyaw(dtemp - self.origin);
	walkmove(heading, 20);
};

void() ai_melee =
{
	local float ldmg;

	if (!self.enemy)
		return;
	if (vlen(self.enemy.origin - self.origin) > 60)
		return;
	ldmg = (random() + random() + random()) * 3;
	T_Damage(self.enemy, self, self, ldmg);
};

void() ai_melee_side =
{
	local float ldmg;

	if (!self.enemy)
		return;
	ai_charge_side();
	if (vlen(self.enemy.origin - self.origin) > 60)
		return;
	if (!CanDamage(self.enemy, self))
		return;
	ldmg = (random() + random() + random()) * 3;
	T_Damage(self.enemy, self, self, ldmg);
};

void() ai_turn =
{
	if (FindTarget())
		return;
	ChangeYaw();
};

void() ai_stand =
{
	if (FindTarget())
		return;
	if (time > self.pausetime)
	{
		self.th_walk();
		return;
	}
};

void(float dist) ai_walk =
{
	ai_movedist = dist;
	if (FindTarget())
		return;
	movetogoal(dist);
};

void() ai_run_melee =
{
	self.ideal_yaw = enemy_yaw;
	ChangeYaw();
	if (FacingIdeal())
	{
		self.th_melee();
		self.attack_state = AS_STRAIGHT;
	}
};

void() ai_run_missile =
{
	self.ideal_yaw = enemy_yaw;
	ChangeYaw();
	if (FacingIdeal())
	{
		self.th_missile();
		self.attack_state = AS_STRAIGHT;
	}
};

void() ai_run_slide =
{
	local float ofs;

	self.ideal_yaw = enemy_yaw;
	ChangeYaw();
	if (self.lefty)
		ofs = 90;
	else
		ofs = -90;
	if (walkmove(self.ideal_yaw + ofs, ai_movedist))
		return;
	self.lefty = 1 - self.lefty;
	walkmove(self.ideal_yaw - ofs, ai_movedist);
};

float() CheckAnyAttack =
{
	if (!enemy_vis)
		return FALSE;
	if (self.classname == "monster_army")
		return SoldierCheckAttack();
	if (self.classname == "monster_ogre")
		return OgreCheckAttack();
	if (self.classname == "monster_shambler")
		return ShamCheckAttack();
	if (self.classname == "monster_demon1")
		return DemonCheckAttack();
	if (self.classname == "monster_dog")
		return DogCheckAttack();
	if (self.classname == "monster_wizard")
		return WizardCheckAttack();
	return CheckAttack();
};

void(float dist) ai_run =
{
	ai_movedist = dist;

	if (self.enemy.health <= 0)
	{
		// enemy dead: go back to the remembered player or to the patrol
		self.enemy = world;
		if (self.oldenemy.health > 0)
		{
			self.enemy = self.oldenemy;
			HuntTarget();
		}
		else
		{
			if (self.movetarget)
				self.th_walk();
			else
				self.th_stand();
			return;
		}
	}

	self.show_hostile = time + 1; // wake up monsters nearby that see the player

	enemy_vis = visible(self.enemy);
	if (enemy_vis)
		self.search_time = time + 5;

	// in coop, look for a closer player once the enemy has been lost for a while
	if (coop && self.search_time < time)
	{
		if (FindTarget())
			return;
	}

	enemy_infront = infront(self.enemy);
	enemy_range = range(self.enemy);
	enemy_yaw = vectoyaw(self.enemy.origin - self.origin);

	if (self.attack_state == AS_MISSILE)
	{
		ai_run_missile();
		return;
	}
	if (self.attack_state == AS_MELEE)
	{
		ai_run_melee();
		return;
	}
	if (CheckAnyAttack())
		return;
	if (self.attack_state == AS_SLIDING)
	{
		ai_run_slide();
		return;
	}
	movetogoal(dist);
};

// Common per frame actions for AI_Sequence
void() AI_StandFrame = { ai_stand(); };
void() AI_WalkFrame = { ai_walk(self.seq_dist); };
void() AI_RunFrame = { ai_run(self.seq_dist); };
void() AI_FaceFrame = { ai_face(); };
void() AI_ChargeFrame = { ai_charge(self.seq_dist); };
void() AI_PainFrame = { ai_pain(self.seq_dist); };
void() AI_NoFrameAction = {};

// Corpses stop blocking a few frames into the death animation
void() AI_DeathFrame =
{
	if (AI_SeqOffset() == 2)
		self.solid = SOLID_NOT;
};

//
// Patrols
//

// path_corner touch: a patrolling monster that reaches its corner heads for the next one
void() t_movetarget =
{
	local entity temp;

	if (other.movetarget != self)
		return;
	if (other.enemy)
		return; // fighting, not patrolling

	temp = self;
	self = other;
	other = temp;

	if (self.classname == "monster_ogre")
		sound(self, CHAN_VOICE, "ogre/ogdrag.wav", 1, ATTN_IDLE); // chainsaw drag

	self.goalentity = self.movetarget = find(world, targetname, other.target);
	self.ideal_yaw = vectoyaw(self.goalentity.origin - self.origin);
	if (!self.movetarget)
	{
		self.pausetime = time + 999999;
		self.th_stand();
		return;
	}
};

//
// Spawning
//

void() AI_PrecacheCommon =
{
	precache_model("progs/gib1.mdl");
	precache_model("progs/gib2.mdl");
	precache_model("progs/gib3.mdl");
	precache_sound("player/udeath.wav");
};

// Triggered monsters (trigger_relay, buttons) attack whoever fired the trigger
void() monster_use =
{
	if (self.enemy)
		return;
	if (self.health <= 0)
		return;
	if (activator.items & IT_INVISIBILITY)
		return;
	if (activator.flags & FL_NOTARGET)
		return;
	if (activator.classname != "player")
		return;

	// delay a bit so the monster does not react the same frame
	self.enemy = activator;
	self.nextthink = time + 0.1;
	self.think = FoundTarget;
};

// Start of every death: fire the monster's targets and let it fall
void() AI_MonsterDeath =
{
	self.flags = self.flags - (self.flags & (FL_FLY | FL_SWIM));
	self.deadflag = DEAD_DEAD;
	if (!self.target)
		return;
	activator = self.enemy;
	SUB_UseTargets();
};

// Gibs the monster when its health went below gibhealth; returns TRUE if it did
float(string headmdl, float gibhealth) AI_TryGib =
{
	if (self.health >= gibhealth)
		return FALSE;
	sound(self, CHAN_VOICE, "player/udeath.wav", 1, ATTN_NORM);
	ThrowGib("progs/gib1.mdl", self.health);
	ThrowGib("progs/gib2.mdl", self.health);
	ThrowGib("progs/gib3.mdl", self.health);
	ThrowHead(headmdl, self.health); // self becomes the head, nothing may follow
	return TRUE;
};

// Shared setup once the monster has settled into the level
void() AI_StartCommon =
{
	self.takedamage = DAMAGE_AIM;
	self.ideal_yaw = self.angles * '0 1 0';
	if (!self.yaw_speed)
		self.yaw_speed = 20;
	self.use = monster_use;
	self.flags = self.flags | FL_MONSTER;

	if (self.target)
	{
		self.goalentity = self.movetarget = find(world, targetname, self.target);
		self.ideal_yaw = vectoyaw(self.goalentity.origin - self.origin);
		if (!self.movetarget)
		{
			dprint("monster can't find target at ");
			dprint(vtos(self.origin));
			dprint("\n");
		}
		if (self.movetarget.classname == "path_corner")
		{
			self.th_walk();
		}
		else
		{
			self.pausetime = 99999999;
			self.th_stand();
		}
	}
	else
	{
		self.pausetime = 99999999;
		self.th_stand();
	}

	// spread the monsters' thinks over several frames
	self.nextthink = self.nextthink + random() * 0.5;
};

void() walkmonster_start_go =
{
	self.origin_z = self.origin_z + 1; // raise off the floor a bit
	droptofloor();
	if (!walkmove(0, 0))
	{
		dprint("walkmonster in wall at: ");
		dprint(vtos(self.origin));
		dprint("\n");
	}
	self.view_ofs = '0 0 25';
	AI_StartCommon();
};

void() flymonster_start_go =
{
	self.view_ofs = '0 0 25';
	self.flags = self.flags | FL_FLY;
	if (!walkmove(0, 0))
	{
		dprint("flymonster in wall at: ");
		dprint(vtos(self.origin));
		dprint("\n");
	}
	AI_StartCommon();
};

void() swimmonster_start_go =
{
	self.view_ofs = '0 0 10';
	self.flags = self.flags | FL_SWIM;
	AI_StartCommon();
};

// Spawn functions call these after setting model, size, health and th_* fields.
// The real start is delayed so that doors and plats have spawned and the
// monsters do not all think on the same frame.
void() walkmonster_start =
{
	AI_PrecacheCommon();
	self.nextthink = time + 0.1 + random() * 0.1;
	self.think = walkmonster_start_go;
	total_monsters = total_monsters + 1;
};

void() flymonster_start =
{
	AI_PrecacheCommon();
	self.nextthink = time + 0.1 + random() * 0.1;
	self.think = flymonster_start_go;
	total_monsters = total_monsters + 1;
};

void() swimmonster_start =
{
	AI_PrecacheCommon();
	self.nextthink = time + 0.1 + random() * 0.1;
	self.think = swimmonster_start_go;
	total_monsters = total_monsters + 1;
};

//
// Original enemy_* entry points, kept working on top of the monster AI
//

void() enemy_clear_muzzleflash =
{
	self.effects = self.effects - (self.effects & EF_MUZZLEFLASH);
};

float() enemy_has_valid_target =
{
	return (self.enemy != world) && (self.enemy.health > 0);
};

float() enemy_can_see_enemy =
{
	if (!enemy_has_valid_target())
		return FALSE;
	return visible(self.enemy);
};

float() enemy_find_target =
{
	return FindTarget();
};

void() enemy_face_target =
{
	if (!enemy_has_valid_target())
		return;
	ai_face();
};

void() enemy_stand_think = { self.th_stand(); };
void() enemy_walk_think = { self.th_walk(); };
void() enemy_run_think = { self.th_run(); };

void() enemy_attack_think =
{
	if (self.th_missile)
		self.th_missile();
	else if (self.th_melee)
		self.th_melee();
	else
		self.th_run();
};

void() enemy_attack_fire = { enemy_attack_think(); };
