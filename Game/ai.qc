// Enemy AI loop (fteqcc / gmqcc -std=fteqcc compatible)

void() enemy_stand_think;
void() enemy_walk_think;
void() enemy_run_think;
void() enemy_attack_think;
void() enemy_attack_fire;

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
	local vector spot1, spot2;

	if (!enemy_has_valid_target())
		return FALSE;

	spot1 = self.origin + self.view_ofs;
	spot2 = self.enemy.origin + self.enemy.view_ofs;
	traceline(spot1, spot2, TRUE, self);

	return (trace_fraction == 1) || (trace_ent == self.enemy);
};

float() enemy_find_target =
{
	local entity client;

	client = find(world, classname, "player");
	if (!client || client.health <= 0)
		return FALSE;

	if (vlen(client.origin - self.origin) > 1024)
		return FALSE;

	self.enemy = client;
	if (!enemy_can_see_enemy())
	{
		self.enemy = world;
		return FALSE;
	}

	self.goalentity = self.enemy;
	self.ideal_yaw = vectoyaw(self.enemy.origin - self.origin);
	return TRUE;
};

void() enemy_face_target =
{
	if (!enemy_has_valid_target())
		return;
	self.ideal_yaw = vectoyaw(self.enemy.origin - self.origin);
	ChangeYaw();
};

void() enemy_stand_think =
{
	enemy_clear_muzzleflash();

	self.frame = self.frame + 1;
	if (self.frame < 0 || self.frame > 8)
		self.frame = 0;

	if (enemy_find_target())
	{
		self.think = enemy_run_think;
		self.nextthink = time + 0.1;
		return;
	}
	self.think = enemy_stand_think;
	self.nextthink = time + 0.2;
};

void() enemy_walk_think =
{
	enemy_clear_muzzleflash();

	self.frame = self.frame + 1;
	if (self.frame < 90 || self.frame > 113)
		self.frame = 90;

	if (enemy_find_target())
	{
		self.think = enemy_run_think;
		self.nextthink = time + 0.1;
		return;
	}
	movetogoal(4);
	self.think = enemy_walk_think;
	self.nextthink = time + 0.1;
};

void() enemy_run_think =
{
	local float dist;

	enemy_clear_muzzleflash();

	if (!enemy_has_valid_target())
	{
		self.enemy = world;
		self.think = enemy_stand_think;
		self.nextthink = time + 0.2;
		return;
	}

	enemy_face_target();
	dist = vlen(self.enemy.origin - self.origin);

	if (dist <= 768 && enemy_can_see_enemy())
	{
		if (self.th_missile)
		{
			self.think = self.th_missile;
			self.nextthink = time + 0.1;
			return;
		}
		self.think = enemy_attack_think;
		self.nextthink = time + 0.1;
		return;
	}

	movetogoal(12);

	self.frame = self.frame + 1;
	if (self.frame < 78 || self.frame > 85)
		self.frame = 78;

	self.think = enemy_run_think;
	self.nextthink = time + 0.1;
};

void() enemy_attack_fire =
{
	local vector start, dir;

	if (!enemy_has_valid_target())
	{
		enemy_clear_muzzleflash();
		self.enemy = world;
		self.think = enemy_stand_think;
		self.nextthink = time + 0.2;
		return;
	}

	enemy_face_target();
	self.frame = 86;
	self.effects = self.effects | EF_MUZZLEFLASH;

	if (enemy_can_see_enemy())
	{
		start = self.origin + '0 0 16';
		dir = normalize((self.enemy.origin + '0 0 16') - start);
		traceline(start, start + dir * 768, FALSE, self);
		if (trace_ent == self.enemy)
			T_Damage(self.enemy, self, self, 5);
	}

	self.think = enemy_run_think;
	self.nextthink = time + 0.25;
};

void() enemy_attack_think =
{
	if (!enemy_has_valid_target())
	{
		enemy_clear_muzzleflash();
		self.enemy = world;
		self.think = enemy_stand_think;
		self.nextthink = time + 0.2;
		return;
	}

	enemy_face_target();

	self.frame = 85;
	self.effects = self.effects | EF_MUZZLEFLASH;
	self.think = enemy_attack_fire;
	self.nextthink = time + 0.35;
};