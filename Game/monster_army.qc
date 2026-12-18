// Minimal spawnable enemy entity (fteqcc / gmqcc -std=fteqcc compatible)

void(entity attacker, float damage) enemy_pain =
{
	self.frame = 38;
	self.think = enemy_run_think;
	self.nextthink = time + 0.15;
};

void() army_die_10 =
{
	self.frame = 17;
	self.think = SUB_Remove;
	self.nextthink = time + 3.0;
};

void() army_die_9  = { self.frame = 16; self.think = army_die_10; self.nextthink = time + 0.1; };
void() army_die_8  = { self.frame = 15; self.think = army_die_9;  self.nextthink = time + 0.1; };
void() army_die_7  = { self.frame = 14; self.think = army_die_8;  self.nextthink = time + 0.1; };
void() army_die_6  = { self.frame = 13; self.think = army_die_7;  self.nextthink = time + 0.1; };
void() army_die_5  = { self.frame = 12; self.think = army_die_6;  self.nextthink = time + 0.1; };
void() army_die_4  = { self.frame = 11; self.think = army_die_5;  self.nextthink = time + 0.1; };
void() army_die_3  = { self.frame = 10; self.think = army_die_4;  self.nextthink = time + 0.1; };
void() army_die_2  = { self.frame = 9;  self.think = army_die_3;  self.nextthink = time + 0.1; };
void() army_die_1  = { self.frame = 8;  self.think = army_die_2;  self.nextthink = time + 0.1; };

void() enemy_die =
{
	self.solid = SOLID_NOT;
	self.takedamage = DAMAGE_NO;
	self.movetype = MOVETYPE_NONE;
	army_die_1();
};

void() enemy_start_floor =
{
	self.origin_z = self.origin_z + 1;
	droptofloor();

	self.takedamage = DAMAGE_AIM;
	self.ideal_yaw = self.angles_y;
	if (!self.yaw_speed)
		self.yaw_speed = 20;
	self.view_ofs = '0 0 25';
	self.flags = self.flags | FL_MONSTER;

	self.th_stand = enemy_stand_think;
	self.th_walk = enemy_walk_think;
	self.th_run = enemy_run_think;
	self.th_pain = enemy_pain;
	self.th_die = enemy_die;

	self.think = self.th_stand;
	self.nextthink = time + 0.1 + random() * 0.2;
};

void() monster_army =
{
	self.solid = SOLID_SLIDEBOX;
	self.movetype = MOVETYPE_STEP;

	precache_model("progs/soldier.mdl");
	setmodel(self, "progs/soldier.mdl");
	setsize(self, '-16 -16 -24', '16 16 40');

	self.health = 30;

	total_monsters = total_monsters + 1;
	self.think = enemy_start_floor;
	self.nextthink = time + 0.1 + random() * 0.2;
};