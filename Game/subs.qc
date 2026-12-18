void() SUB_CalcMoveDone;
void() SUB_CalcAngleMoveDone;

void() DelayThink =
{
	activator = self.enemy;
	SUB_UseTargets ();
	remove(self);
};

void() SUB_UseTargets =
{
	local entity t, stemp, otemp, act;

	if (self.delay)
	{
	// create a temp object to fire at a later time
		t = spawn();
		t.classname = "DelayedUse";
		t.nextthink = time + self.delay;
		t.think = DelayThink;
		t.enemy = activator;
		t.message = self.message;
		t.killtarget = self.killtarget;
		t.target = self.target;
		return;
	}

	if (activator.classname == "player" && self.message != "")
	{
		centerprint (activator, self.message);
		if (!self.noise)
			sound (activator, CHAN_VOICE, "misc/talk.wav", 1, ATTN_NORM);
	}
	if (self.killtarget)
	{
		// Stop at the last match without leaving the function, the targets below still have to fire.
		t = find (world, targetname, self.killtarget);
		while (t)
		{
			remove (t);
			t = find (t, targetname, self.killtarget);
		}
	}

	// Fire every entity whose targetname matches. Each use() runs with self = the target and
	// other = activator, and the globals are restored after each call because a use() may
	// itself fire other targets and change them.
	if (self.target)
	{
		act = activator;
		t = find (world, targetname, self.target);
		while (t)
		{
			stemp = self;
			otemp = other;
			self = t;
			other = act;
			if (self.use != SUB_Null)
			{
				if (self.use)
					self.use ();
			}
			self = stemp;
			other = otemp;
			activator = act;
			t = find (t, targetname, self.target);
		}
	}
};

void(vector tdest, float tspeed, void() func) SUB_CalcMove =
{
	local vector vdestdelta;
	local float len, traveltime;
	if (!tspeed)
		objerror("No speed is defined!");
	self.think1 = func;
	self.finaldest = tdest;
	self.think = SUB_CalcMoveDone;
	if (tdest == self.origin)
	{
		self.velocity = '0 0 0';
		self.nextthink = self.ltime + 0.1;
		return;
	}
	vdestdelta = tdest - self.origin; // calculate length of vector
	len = vlen (vdestdelta); // divide by speed to get time to reach dest
	traveltime = len / tspeed;

	if (traveltime < 0.1)
	{
		self.velocity = '0 0 0';
		self.nextthink = self.ltime + 0.1;
		return;
	}
	// set nextthink to trigger a think when dest is reached
	self.nextthink = self.ltime + traveltime;
	// scale the destdelta vector by the time spent traveling to get velocity
	self.velocity = vdestdelta * (1/traveltime);    // qcc won't take vec/float
};

// Same move for another entity, so a controller can drive a mover without becoming it.
void(entity ent, vector tdest, float tspeed, void() func) SUB_CalcMoveEnt =
{
	local entity stemp;

	stemp = self;
	self = ent;
	SUB_CalcMove (tdest, tspeed, func);
	self = stemp;
};

void() SUB_CalcMoveDone =
{
	setorigin(self, self.finaldest);
	self.velocity = '0 0 0';
	self.nextthink = -1;
	if (self.think1)
		self.think1();
};

// Rotate a pusher to destangle at tspeed degrees per second, then call func.
// Uses ltime like SUB_CalcMove because MOVETYPE_PUSH thinks run on the entity's local clock.
void(vector destangle, float tspeed, void() func) SUB_CalcAngleMove =
{
	local vector destdelta;
	local float len, traveltime;

	if (!tspeed)
		objerror("No speed is defined!");

	destdelta = destangle - self.angles;
	len = vlen (destdelta);
	traveltime = len / tspeed;
	if (traveltime < 0.1)
		traveltime = 0.1;

	self.nextthink = self.ltime + traveltime;
	self.avelocity = destdelta * (1 / traveltime);

	self.think1 = func;
	self.finalangle = destangle;
	self.think = SUB_CalcAngleMoveDone;
};

void() SUB_CalcAngleMoveDone =
{
	self.angles = self.finalangle;
	self.avelocity = '0 0 0';
	self.nextthink = -1;
	if (self.think1)
		self.think1();
};

// Monster attack delay. On nightmare (skill 3) there is no delay, SUB_CheckRefire
// gives the monster one extra shot instead.
void(float normal) SUB_AttackFinished =
{
	self.cnt = 0;	// refire count for nightmare
	if (skill != 3)
		self.attack_finished = time + normal;
};

// Nightmare only: repeat the attack animation once if the enemy is still visible.
void(void() thinkst) SUB_CheckRefire =
{
	if (skill != 3)
		return;
	if (self.cnt == 1)
		return;
	if (!visible (self.enemy))
		return;
	self.cnt = 1;
	self.think = thinkst;
};
