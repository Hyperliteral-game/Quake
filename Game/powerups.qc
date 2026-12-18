// Powerup timers, run for every player at the end of each frame (PlayerPostThink).
// *_finished is the end time; *_time is 1 right after pickup and then the next
// warning flash time during the last 3 seconds.

float	modelindex_eyes;	// cached so the model can be swapped without setmodel resizing the player
float	modelindex_player;

// Looks up a precached model index through a throwaway entity.
float(string mdlname) Powerup_ModelIndex =
{
	local entity e;
	local float idx;

	e = spawn ();
	setmodel (e, mdlname);
	idx = e.modelindex;
	remove (e);
	return idx;
};

// Quad shots make an extra sound, at most once per second.
void() Powerup_QuadFireSound =
{
	if (self.super_damage_finished > time)
	{
		if (self.super_sound < time)
		{
			self.super_sound = time + 1;
			sound (self, CHAN_BODY, "items/damage3.wav", 1, ATTN_NORM);
		}
	}
};

// Shared warning: message and sound once when 3 seconds are left, then a screen flash every second.
float(float finished, float warntime, string msg, string snd) Powerup_Warn =
{
	if (finished < time + 3)
	{
		if (warntime == 1)
		{
			sprint (self, msg);
			stuffcmd (self, "bf\n");
			sound (self, CHAN_AUTO, snd, 1, ATTN_NORM);
			warntime = time + 1;
		}
		if (warntime < time)
		{
			warntime = time + 1;
			stuffcmd (self, "bf\n");
		}
	}
	return warntime;
};

void() CheckPowerups =
{
	if (self.health <= 0)
		return;

	if (!modelindex_player)
	{
		modelindex_player = Powerup_ModelIndex ("progs/player.mdl");
		modelindex_eyes = Powerup_ModelIndex ("progs/eyes.mdl");
	}

	// invisibility: only the eyes are drawn
	if (self.invisible_finished)
	{
		// breathing sound while invisible
		if (self.invisible_sound < time)
		{
			sound (self, CHAN_AUTO, "items/inv3.wav", 0.5, ATTN_IDLE);
			self.invisible_sound = time + ((random() * 3) + 1);
		}

		self.invisible_time = Powerup_Warn (self.invisible_finished, self.invisible_time, "The Ring of Shadows is losing its power\n", "items/inv2.wav");

		if (self.invisible_finished < time)
		{
			self.items = self.items - (self.items & IT_INVISIBILITY);
			self.invisible_finished = 0;
			self.invisible_time = 0;
		}

		self.frame = 0;	// the eyes model has a single frame
		self.modelindex = modelindex_eyes;
	}
	else if (self.modelindex == modelindex_eyes)
		self.modelindex = modelindex_player;

	// invulnerability
	if (self.invincible_finished)
	{
		self.invincible_time = Powerup_Warn (self.invincible_finished, self.invincible_time, "The Pentagram's protection is running out\n", "items/protect2.wav");

		if (self.invincible_finished < time)
		{
			self.items = self.items - (self.items & IT_INVULNERABILITY);
			self.invincible_time = 0;
			self.invincible_finished = 0;
		}
		if (self.invincible_finished > time)
			self.effects = self.effects | EF_DIMLIGHT;
		else
			self.effects = self.effects - (self.effects & EF_DIMLIGHT);
	}

	// quad damage
	if (self.super_damage_finished)
	{
		self.super_time = Powerup_Warn (self.super_damage_finished, self.super_time, "Quad Damage is about to end\n", "items/damage2.wav");

		if (self.super_damage_finished < time)
		{
			self.items = self.items - (self.items & IT_QUAD);
			self.super_damage_finished = 0;
			self.super_time = 0;
		}
		if (self.super_damage_finished > time)
			self.effects = self.effects | EF_DIMLIGHT;
		else
			self.effects = self.effects - (self.effects & EF_DIMLIGHT);
	}

	// biosuit
	if (self.radsuit_finished)
	{
		self.air_finished = time + 12;	// the suit supplies air, so no drowning

		self.rad_time = Powerup_Warn (self.radsuit_finished, self.rad_time, "The Biosuit is running low on air\n", "items/suit2.wav");

		if (self.radsuit_finished < time)
		{
			self.items = self.items - (self.items & IT_SUIT);
			self.rad_time = 0;
			self.radsuit_finished = 0;
		}
	}
};
