// Elevators & moving platforms (gmqcc -std=fteqcc)

float LIFT_START_LOW = 1;

.entity lift_sensor;
.float lift_speed;
.float lift_wait;

void() Lift_Ascend;
void() Lift_Descend;
void() Track_Step;

void() Lift_AtTop =
{
	if (self.noise1 != "")
		sound(self, CHAN_VOICE, self.noise1, 1, ATTN_NORM);

	self.state = STATE_RAISED;
	self.think = Lift_Descend;
	self.nextthink = self.ltime + self.lift_wait;
};

void() Lift_AtBottom =
{
	if (self.noise1 != "")
		sound(self, CHAN_VOICE, self.noise1, 1, ATTN_NORM);

	self.state = STATE_LOWERED;
};

void() Lift_Descend =
{
	if (self.noise != "")
		sound(self, CHAN_VOICE, self.noise, 1, ATTN_NORM);

	self.state = STATE_DOWN;
	SUB_CalcMove(self.pos2, self.lift_speed, Lift_AtBottom);

	dprint("Lift_Descend ltime=");
	dprint(ftos(self.ltime));
	dprint(" vel_z=");
	dprint(ftos(self.velocity_z));
	dprint(" nextthink=");
	dprint(ftos(self.nextthink));
	dprint("\n");
};

void() Lift_Ascend =
{
	if (self.noise != "")
		sound(self, CHAN_VOICE, self.noise, 1, ATTN_NORM);

	self.state = STATE_UP;
	SUB_CalcMove(self.pos1, self.lift_speed, Lift_AtTop);

	dprint("Lift_Ascend ltime=");
	dprint(ftos(self.ltime));
	dprint(" vel_z=");
	dprint(ftos(self.velocity_z));
	dprint(" nextthink=");
	dprint(ftos(self.nextthink));
	dprint("\n");
};

void() Lift_Blocked =
{
	if (other.takedamage)
		T_Damage(other, self, self, 2);

	if (self.state == STATE_UP)
		Lift_Descend();
	else if (self.state == STATE_DOWN)
		Lift_Ascend();
};

void() Lift_SensorTouch =
{
	local entity oself;

	if (other.classname != "player" || other.health <= 0)
		return;

	if (!self.owner)
		return;

	oself = self;
	self = self.owner;

	if (self.state == STATE_LOWERED)
		Lift_Ascend();
	else if (self.state == STATE_RAISED)
		self.nextthink = self.ltime + 1.0;

	self = oself;
};

void() Lift_Use =
{
	self.use = SUB_Null;
	if (self.state == STATE_RAISED || self.state == STATE_UP)
		Lift_Descend();
	else
		Lift_Ascend();
};

void() Lift_CreateSensor =
{
	local entity sensor;
	local vector smin, smax;

	sensor = spawn();
	sensor.classname = "lift_sensor";
	sensor.owner = self;
	sensor.movetype = MOVETYPE_NONE;
	sensor.solid = SOLID_TRIGGER;
	sensor.touch = Lift_SensorTouch;

	smin = self.mins + '24 24 0';
	smax = self.maxs + '-24 -24 8';
	smin_z = smax_z - ((self.pos1_z - self.pos2_z) + 8);

	if (self.spawnflags & LIFT_START_LOW)
		smax_z = smin_z + 8;

	if (self.size_x <= 48)
	{
		smin_x = (self.mins_x + self.maxs_x) * 0.5 - 8;
		smax_x = smin_x + 8;
	}
	if (self.size_y <= 48)
	{
		smin_y = (self.mins_y + self.maxs_y) * 0.5 - 8;
		smax_y = smin_y + 8;
	}

	setsize(sensor, smin, smax);
	self.lift_sensor = sensor;
};

void() func_plat =
{
	if (!self.speed)
		self.lift_speed = 150;
	else
		self.lift_speed = self.speed;

	if (!self.wait)
		self.lift_wait = 3.0;
	else
		self.lift_wait = self.wait;

	if (self.sounds == 1)
	{
		precache_sound("plats/plat1.wav");
		precache_sound("plats/plat2.wav");
		self.noise = "plats/plat1.wav";
		self.noise1 = "plats/plat2.wav";
	}
	else if (self.sounds == 2)
	{
		precache_sound("plats/medplat1.wav");
		precache_sound("plats/medplat2.wav");
		self.noise = "plats/medplat1.wav";
		self.noise1 = "plats/medplat2.wav";
	}

	self.angles = '0 0 0';
	self.classname = "plat";
	self.solid = SOLID_BSP;
	self.movetype = MOVETYPE_PUSH;
	self.blocked = Lift_Blocked;

	setmodel(self, self.model);
	setsize(self, self.mins, self.maxs);
	setorigin(self, self.origin);

	self.pos1 = self.origin;
	self.pos2 = self.origin;
	if (self.height)
		self.pos2_z = self.origin_z - self.height;
	else
		self.pos2_z = self.origin_z - (self.size_z - 8);

	Lift_CreateSensor();

	if (self.targetname != "")
	{
		self.state = STATE_RAISED;
		self.use = Lift_Use;
	}
	else
	{
		setorigin(self, self.pos2);
		self.state = STATE_LOWERED;
	}
};

// --- Waypoint platform (func_train) ---

void() Track_Blocked =
{
	if (other.takedamage && self.dmg)
		T_Damage(other, self, self, self.dmg);
};

void() Track_Wait =
{
	if (self.wait > 0)
		self.nextthink = self.ltime + self.wait;
	else
		self.nextthink = self.ltime + 0.05;

	self.think = Track_Step;
};

void() Track_Step =
{
	local entity node;

	node = find(world, targetname, self.target);
	if (!node)
		return;

	self.target = node.target;
	self.wait = node.wait;

	if (self.noise1 != "")
		sound(self, CHAN_VOICE, self.noise1, 1, ATTN_NORM);

	SUB_CalcMove(node.origin - self.mins, self.lift_speed, Track_Wait);
};

void() Track_Use =
{
	if (self.think != Track_Step)
		return;
	Track_Step();
};

void() Track_Init =
{
	local entity first_node;

	first_node = find(world, targetname, self.target);
	if (!first_node)
		return;

	self.target = first_node.target;
	setorigin(self, first_node.origin - self.mins);

	if (self.targetname == "")
	{
		self.think = Track_Step;
		self.nextthink = self.ltime + 0.1;
	}
};

void() func_train =
{
	if (!self.speed)
		self.lift_speed = 100;
	else
		self.lift_speed = self.speed;

	if (!self.target)
		return;

	if (self.sounds == 1)
	{
		precache_sound("plats/train1.wav");
		precache_sound("plats/train2.wav");
		self.noise = "plats/train2.wav";
		self.noise1 = "plats/train1.wav";
	}

	self.classname = "train";
	self.solid = SOLID_BSP;
	self.movetype = MOVETYPE_PUSH;
	self.blocked = Track_Blocked;
	self.use = Track_Use;

	setmodel(self, self.model);
	setsize(self, self.mins, self.maxs);
	setorigin(self, self.origin);

	self.think = Track_Init;
	self.nextthink = self.ltime + 0.1;
};