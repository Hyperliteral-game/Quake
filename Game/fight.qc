// Monster attack decisions (fteqcc / gmqcc -std=fteqcc compatible)
//
// Called from ai_run through CheckAnyAttack while the enemy is visible.
// A check returns TRUE after choosing an attack: attack_state AS_MELEE or
// AS_MISSILE makes ai_run turn to the enemy and start th_melee / th_missile.

// TRUE when nothing but the enemy is between the eyes of both
float() AI_ClearShot =
{
	local vector spot1, spot2;

	spot1 = self.origin + self.view_ofs;
	spot2 = self.enemy.origin + self.enemy.view_ofs;
	traceline(spot1, spot2, FALSE, self);
	if (trace_inopen && trace_inwater)
		return FALSE; // shooting across a water surface does not work
	if (trace_ent != self.enemy)
		return FALSE;
	return TRUE;
};

// Generic check: melee when in reach, otherwise a missile with a chance
// that falls with distance (lower again for monsters that also have melee)
float() CheckAttack =
{
	local float chance;

	if (!AI_ClearShot())
		return FALSE;

	if (enemy_range == RANGE_MELEE && self.th_melee)
	{
		self.attack_state = AS_MELEE;
		return TRUE;
	}

	if (!self.th_missile)
		return FALSE;
	if (time < self.attack_finished)
		return FALSE;
	if (enemy_range == RANGE_FAR)
		return FALSE;

	if (enemy_range == RANGE_MELEE)
	{
		chance = 0.9;
		self.attack_finished = 0;
	}
	else if (enemy_range == RANGE_NEAR)
	{
		if (self.th_melee)
			chance = 0.2;
		else
			chance = 0.4;
	}
	else if (enemy_range == RANGE_MID)
	{
		if (self.th_melee)
			chance = 0.05;
		else
			chance = 0.1;
	}
	else
		chance = 0;

	if (random() < chance)
	{
		self.attack_state = AS_MISSILE;
		SUB_AttackFinished(2 * random());
		return TRUE;
	}
	return FALSE;
};

// Grunts only shoot: very likely up close, rarely at mid range
float() SoldierCheckAttack =
{
	local float chance;

	if (!AI_ClearShot())
		return FALSE;
	if (time < self.attack_finished)
		return FALSE;
	if (enemy_range == RANGE_FAR)
		return FALSE;

	if (enemy_range == RANGE_MELEE)
		chance = 0.9;
	else if (enemy_range == RANGE_NEAR)
		chance = 0.4;
	else if (enemy_range == RANGE_MID)
		chance = 0.05;
	else
		chance = 0;

	if (random() < chance)
	{
		self.attack_state = AS_MISSILE;
		SUB_AttackFinished(1 + random());
		if (random() < 0.3)
			self.lefty = 1 - self.lefty;
		return TRUE;
	}
	return FALSE;
};

// Ogres saw in reach and lob a grenade whenever the reload time allows
float() OgreCheckAttack =
{
	if (enemy_range == RANGE_MELEE)
	{
		if (Damage_CanReach(self.enemy, self))
		{
			self.attack_state = AS_MELEE;
			return TRUE;
		}
	}

	if (time < self.attack_finished)
		return FALSE;
	if (!enemy_vis)
		return FALSE;
	if (enemy_range == RANGE_FAR)
		return FALSE;
	if (!AI_ClearShot())
		return FALSE;

	self.attack_state = AS_MISSILE;
	SUB_AttackFinished(1 + 2 * random());
	return TRUE;
};

// Shamblers claw in reach and use lightning at any range but far
float() ShamCheckAttack =
{
	if (enemy_range == RANGE_MELEE)
	{
		if (Damage_CanReach(self.enemy, self))
		{
			self.attack_state = AS_MELEE;
			return TRUE;
		}
	}

	if (time < self.attack_finished)
		return FALSE;
	if (!enemy_vis)
		return FALSE;
	if (enemy_range == RANGE_FAR)
		return FALSE;
	if (!AI_ClearShot())
		return FALSE;

	self.attack_state = AS_MISSILE;
	SUB_AttackFinished(2 + 2 * random());
	return TRUE;
};

// Leaping monsters only jump when the enemy's body is roughly at their
// height and the horizontal distance is inside [mindist, maxdist]
float(float mindist, float maxdist) AI_CheckLeap =
{
	local vector dist;
	local float d;

	if (self.origin_z + self.mins_z > self.enemy.origin_z + self.enemy.mins_z + 0.75 * self.enemy.size_z)
		return FALSE; // enemy too far below
	if (self.origin_z + self.maxs_z < self.enemy.origin_z + self.enemy.mins_z + 0.25 * self.enemy.size_z)
		return FALSE; // enemy too far above

	dist = self.enemy.origin - self.origin;
	dist_z = 0;
	d = vlen(dist);
	if (d < mindist)
		return FALSE;
	if (d > maxdist)
		return FALSE;
	return TRUE;
};

float() DogCheckAttack =
{
	if (enemy_range == RANGE_MELEE)
	{
		if (Damage_CanReach(self.enemy, self))
		{
			self.attack_state = AS_MELEE;
			return TRUE;
		}
	}

	if (time < self.attack_finished)
		return FALSE;

	if (AI_CheckLeap(80, 150))
	{
		self.attack_state = AS_MISSILE;
		return TRUE;
	}
	return FALSE;
};

float() DemonCheckAttack =
{
	if (enemy_range == RANGE_MELEE)
	{
		if (Damage_CanReach(self.enemy, self))
		{
			self.attack_state = AS_MELEE;
			return TRUE;
		}
	}

	if (time < self.attack_finished)
		return FALSE;

	// fiends leap from 100 units on, and rarely from farther than 200
	if (AI_CheckLeap(100, 99999))
	{
		if (vlen(self.enemy.origin - self.origin) > 200 && random() < 0.9)
			return FALSE;
		self.attack_state = AS_MISSILE;
		SUB_AttackFinished(2);
		return TRUE;
	}
	return FALSE;
};

void() wiz_run;
void() wiz_side;

// Scrags strafe sideways up close and fly straight at mid range
float() WizardCheckAttack =
{
	local float chance;

	if (time < self.attack_finished)
		return FALSE;
	if (!enemy_vis)
		return FALSE;

	if (enemy_range == RANGE_FAR || !AI_ClearShot())
	{
		if (self.attack_state != AS_STRAIGHT)
		{
			self.attack_state = AS_STRAIGHT;
			wiz_run();
			return TRUE; // the new animation already ran this frame
		}
		return FALSE;
	}

	if (enemy_range == RANGE_MELEE)
		chance = 0.9;
	else if (enemy_range == RANGE_NEAR)
		chance = 0.6;
	else if (enemy_range == RANGE_MID)
		chance = 0.2;
	else
		chance = 0;

	if (random() < chance)
	{
		self.attack_state = AS_MISSILE;
		return TRUE;
	}

	if (enemy_range == RANGE_MID)
	{
		if (self.attack_state != AS_STRAIGHT)
		{
			self.attack_state = AS_STRAIGHT;
			wiz_run();
			return TRUE;
		}
	}
	else
	{
		if (self.attack_state != AS_SLIDING)
		{
			self.attack_state = AS_SLIDING;
			wiz_side();
			return TRUE;
		}
	}
	return FALSE;
};
