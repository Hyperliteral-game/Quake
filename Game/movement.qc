// Player movement in the gamecode
//
// Players are MOVETYPE_NONE, so the engine does not turn, walk, swim, step,
// apply gravity or carry them on movers. All of that is done here, once per
// server frame, from PlayerPreThink. The engine still links the player after
// PlayerPreThink (so triggers keep touching) and still sends velocity,
// FL_ONGROUND and punchangle to the client, so view bob, roll and landing
// keep working from the values set here.
//
// The move input comes from the optional .movement field (x forward, y side,
// z up), which the engine fills from every client move packet.
//
// Numbers and rules follow the classic Quake player physics, so the default
// cvars (sv_maxspeed 320, sv_accelerate 10, sv_friction 4, sv_stopspeed 100,
// edgefriction 2, sv_gravity 800, sv_maxvelocity 2000) give the same feel.

void(vector v1, vector min, vector max, vector v2, float nomonsters, entity forent) tracebox = #90;

float	PM_STEPSIZE		= 18;	// highest ledge the player walks up without jumping
float	PM_MIN_WALK_NORMAL	= 0.7;	// steeper planes are walls, not floors
float	PM_STOP_EPSILON		= 0.1;	// clipped speeds below this snap to zero to avoid jitter

.entity	pm_pusher;		// mover the player stood on at the end of the last frame
.vector	pm_pusher_origin;	// where that mover was, so the player can follow its motion
.float	pm_swim_time;		// next time a swimming stroke may play a sound
.float	pm_air_top;		// highest point of the current jump or fall, for pm_debug reports
.float	pm_stall_time;		// on movers: last time a player stalled it, so two blockers undo one move only

// Clip planes of the current slide move. Kept in globals because the
// codebase does not use arrays.
vector	pm_plane0, pm_plane1, pm_plane2, pm_plane3, pm_plane4;
vector	pm_wall_normal;		// last vertical wall hit by a slide move, for wall friction

void() PM_Precache =
{
	precache_sound ("misc/water1.wav");	// swimming up
	precache_sound ("misc/water2.wav");
	precache_sound ("misc/outwater.wav");	// leaving the water
	precache_sound ("player/inh2o.wav");	// entering water or slime
	precache_sound ("player/inlava.wav");	// entering lava
};

vector(float n) PM_GetPlane =
{
	if (n == 0)
		return pm_plane0;
	if (n == 1)
		return pm_plane1;
	if (n == 2)
		return pm_plane2;
	if (n == 3)
		return pm_plane3;
	return pm_plane4;
};

void(float n, vector plane) PM_SetPlane =
{
	if (n == 0)
		pm_plane0 = plane;
	else if (n == 1)
		pm_plane1 = plane;
	else if (n == 2)
		pm_plane2 = plane;
	else if (n == 3)
		pm_plane3 = plane;
	else
		pm_plane4 = plane;
};

// Remove the part of vel that goes into the plane, so the player slides along it.
vector(vector vel, vector normal, float overbounce) PM_ClipVelocity =
{
	local vector out;
	local float backoff;

	backoff = (vel * normal) * overbounce;
	out = vel - normal * backoff;

	if (out_x > -PM_STOP_EPSILON && out_x < PM_STOP_EPSILON)
		out_x = 0;
	if (out_y > -PM_STOP_EPSILON && out_y < PM_STOP_EPSILON)
		out_y = 0;
	if (out_z > -PM_STOP_EPSILON && out_z < PM_STOP_EPSILON)
		out_z = 0;

	return out;
};

// True when the player's box does not fit at org.
float(vector org) PM_PositionBlocked =
{
	tracebox (org, self.mins, self.maxs, org, FALSE, self);
	return trace_startsolid;
};

// Run the touch functions of the player and of what he bumped into, like the
// engine does for every entity that moves into another one. Buttons pressed by
// walking into them and door messages depend on this.
void(entity hit) PM_Impact =
{
	local entity oself, oother;

	oself = self;
	oother = other;

	if (self.touch && self.solid != SOLID_NOT)
	{
		other = hit;
		self.touch ();
	}

	if (hit.touch && hit.solid != SOLID_NOT)
	{
		self = hit;
		other = oself;
		self.touch ();
	}

	self = oself;
	other = oother;
};

// Sweep the player's box from its origin towards dest and stop at the first hit.
// Leaves the trace_* globals of that sweep for the caller.
void(vector dest) PM_PushTo =
{
	local vector end_pos, end_normal;
	local float end_fraction;
	local entity hit;

	tracebox (self.origin, self.mins, self.maxs, dest, FALSE, self);
	self.origin = trace_endpos;

	if (trace_fraction < 1 && trace_ent)
	{
		// keep this trace for the caller, the touch functions may run traces of their own
		end_pos = trace_endpos;
		end_normal = trace_plane_normal;
		end_fraction = trace_fraction;
		hit = trace_ent;

		PM_Impact (hit);

		trace_endpos = end_pos;
		trace_plane_normal = end_normal;
		trace_fraction = end_fraction;
		trace_ent = hit;
	}
};

/*
	Slide move
	Moves the player for movetime seconds, sliding along up to 4 surfaces.
	Returns 1 when a floor was hit, 2 when a vertical wall or step was hit,
	4 or more when the player was stopped dead.
*/
float(float movetime) PM_FlyMove =
{
	local float bumpcount, numplanes, blocked, i, j, time_left, d, frac;
	local vector primal_velocity, original_velocity, new_velocity, dir, plane, end, p0, p1;
	local entity hit;

	blocked = 0;
	primal_velocity = self.velocity;
	original_velocity = self.velocity;
	new_velocity = self.velocity;
	numplanes = 0;
	time_left = movetime;

	bumpcount = 0;
	while (bumpcount < 4)
	{
		if (self.velocity == '0 0 0')
			break;

		end = self.origin + self.velocity * time_left;
		tracebox (self.origin, self.mins, self.maxs, end, FALSE, self);

		if (trace_allsolid)
		{
			// trapped inside something solid
			self.velocity = '0 0 0';
			return 3;
		}

		if (trace_fraction > 0)
		{
			// covered some distance, so the old planes no longer matter
			self.origin = trace_endpos;
			original_velocity = self.velocity;
			numplanes = 0;
		}

		if (trace_fraction == 1)
			break;	// moved the whole way

		plane = trace_plane_normal;
		frac = trace_fraction;
		hit = trace_ent;

		if (plane_z > PM_MIN_WALK_NORMAL)
		{
			blocked = blocked | 1;	// floor
			// only brush entities are ground, so the player slides off monsters and other players
			if (hit.solid == SOLID_BSP)
			{
				self.flags = self.flags | FL_ONGROUND;
				self.groundentity = hit;
			}
		}
		// Compared with zero instead of using "!": a wall plane from the hull
		// trace can come back with a negative zero z, which "!" does not treat as
		// zero, and then no step-up is tried and stairs block the player.
		if (plane_z == 0)
		{
			blocked = blocked | 2;	// wall or step
			pm_wall_normal = plane;
		}

		PM_Impact (hit);

		time_left = time_left - time_left * frac;

		if (numplanes >= 5)
		{
			// should not happen
			self.velocity = '0 0 0';
			return 3;
		}

		PM_SetPlane (numplanes, plane);
		numplanes = numplanes + 1;

		// find a velocity that does not go into any of the planes hit so far
		i = 0;
		while (i < numplanes)
		{
			new_velocity = PM_ClipVelocity (original_velocity, PM_GetPlane (i), 1);
			j = 0;
			while (j < numplanes)
			{
				if (j != i)
				if (new_velocity * PM_GetPlane (j) < 0)
					break;
				j = j + 1;
			}
			if (j == numplanes)
				break;
			i = i + 1;
		}

		if (i != numplanes)
		{
			// go along this plane
			self.velocity = new_velocity;
		}
		else
		{
			// go along the crease between two planes
			if (numplanes != 2)
			{
				self.velocity = '0 0 0';
				return 7;
			}
			p0 = pm_plane0;
			p1 = pm_plane1;
			dir_x = p0_y * p1_z - p0_z * p1_y;
			dir_y = p0_z * p1_x - p0_x * p1_z;
			dir_z = p0_x * p1_y - p0_y * p1_x;
			d = dir * self.velocity;
			self.velocity = dir * d;
		}

		// moving against the original direction means a sloped corner: stop to avoid jitter
		if (self.velocity * primal_velocity <= 0)
		{
			self.velocity = '0 0 0';
			return blocked;
		}

		bumpcount = bumpcount + 1;
	}

	return blocked;
};

// Running along a wall while looking into it slows the player down.
void() PM_WallFriction =
{
	local float d, into;
	local vector side;

	makevectors (self.v_angle);
	d = pm_wall_normal * v_forward + 0.5;
	if (d >= 0)
		return;

	into = pm_wall_normal * self.velocity;
	side = self.velocity - pm_wall_normal * into;

	self.velocity_x = side_x * (1 + d);
	self.velocity_y = side_y * (1 + d);
};

/*
	Unstick
	Shift the player 2 units in each of the 8 flat directions and retry a short
	move with his old speed. The first shift that lets him get more than 4 units
	away is kept. Returns the clip flags of that move, or 7 when nothing helped.
*/
float(vector oldvel) PM_TryUnstick =
{
	local vector start, nudge;
	local float n, clip;

	start = self.origin;
	n = 0;
	while (n < 8)
	{
		// four straight directions first, then the four diagonals
		if (n == 0) nudge = '2 0 0';
		else if (n == 1) nudge = '0 2 0';
		else if (n == 2) nudge = '-2 0 0';
		else if (n == 3) nudge = '0 -2 0';
		else if (n == 4) nudge = '2 2 0';
		else if (n == 5) nudge = '-2 2 0';
		else if (n == 6) nudge = '2 -2 0';
		else nudge = '-2 -2 0';

		PM_PushTo (self.origin + nudge);

		self.velocity_x = oldvel_x;
		self.velocity_y = oldvel_y;
		self.velocity_z = 0;
		clip = PM_FlyMove (0.1);

		if (fabs (self.origin_x - start_x) > 4 || fabs (self.origin_y - start_y) > 4)
			return clip;

		self.origin = start;
		n = n + 1;
	}

	self.velocity = '0 0 0';
	return 7;
};

/*
	Walk move
	A slide move that also climbs steps up to PM_STEPSIZE high: when the plain
	move hits a wall, the move is retried from PM_STEPSIZE higher and then
	pushed back down onto the step.
*/
void() PM_WalkMove =
{
	local vector oldorg, oldvel, nosteporg, nostepvel, dest;
	local float clip, oldonground;

	oldonground = self.flags & FL_ONGROUND;
	self.flags = self.flags - oldonground;

	oldorg = self.origin;
	oldvel = self.velocity;

	clip = PM_FlyMove (frametime);

	if (!(clip & 2))
		return;		// did not run into a step
	if (!oldonground && self.waterlevel == 0)
		return;		// no stair climbing while jumping
	if (self.movetype != MOVETYPE_NONE)
		return;		// a touch function changed the movetype (cheat or death)
	if (cvar ("sv_nostep"))
		return;
	if (self.flags & FL_WATERJUMP)
		return;

	nosteporg = self.origin;
	nostepvel = self.velocity;

	// try the move again from a step higher
	self.origin = oldorg;
	dest = self.origin;
	dest_z = dest_z + PM_STEPSIZE;
	PM_PushTo (dest);

	self.velocity_x = oldvel_x;
	self.velocity_y = oldvel_y;
	self.velocity_z = 0;
	clip = PM_FlyMove (frametime);

	// Still clipped after the step up and hardly moved sideways: the box is
	// caught on an edge, often by the limited precision of the clip hulls.
	if (clip)
	if (fabs (self.origin_x - oldorg_x) < 0.03125 && fabs (self.origin_y - oldorg_y) < 0.03125)
		clip = PM_TryUnstick (oldvel);

	// extra friction when running into a wall while looking at it
	if (clip & 2)
		PM_WallFriction ();

	// and back down onto the step
	dest = self.origin;
	dest_z = dest_z - PM_STEPSIZE + oldvel_z * frametime;
	PM_PushTo (dest);

	// The ground flag comes from the slide moves, as in the classic physics.
	// When the step down did not end on walkable ground (a wall next to a slope),
	// keep the plain move, so the player cannot hop up slopes too steep to climb.
	if (trace_plane_normal_z <= PM_MIN_WALK_NORMAL)
	{
		self.origin = nosteporg;
		self.velocity = nostepvel;
	}
};

// Ground test used where no slide move ran into the floor this frame.
void() PM_CheckGround =
{
	tracebox (self.origin, self.mins, self.maxs, self.origin - '0 0 1', FALSE, self);
	if (!trace_startsolid && trace_fraction < 1 && trace_plane_normal_z > PM_MIN_WALK_NORMAL && trace_ent.solid == SOLID_BSP)
	{
		self.flags = self.flags | FL_ONGROUND;
		self.groundentity = trace_ent;
	}
};

void() PM_CheckVelocity =
{
	local float maxvel;

	maxvel = cvar ("sv_maxvelocity");
	if (self.velocity_x > maxvel)
		self.velocity_x = maxvel;
	else if (self.velocity_x < -maxvel)
		self.velocity_x = -maxvel;
	if (self.velocity_y > maxvel)
		self.velocity_y = maxvel;
	else if (self.velocity_y < -maxvel)
		self.velocity_y = -maxvel;
	if (self.velocity_z > maxvel)
		self.velocity_z = maxvel;
	else if (self.velocity_z < -maxvel)
		self.velocity_z = -maxvel;
};

// Put the player back into open space when he ended up inside something.
void() PM_CheckStuck =
{
	local float x, y, z;
	local vector org;

	if (!PM_PositionBlocked (self.origin))
	{
		self.oldorigin = self.origin;
		return;
	}

	if (!PM_PositionBlocked (self.oldorigin))
	{
		self.origin = self.oldorigin;
		return;
	}

	z = 0;
	while (z < PM_STEPSIZE)
	{
		x = -1;
		while (x <= 1)
		{
			y = -1;
			while (y <= 1)
			{
				org = self.origin;
				org_x = org_x + x;
				org_y = org_y + y;
				org_z = org_z + z;
				if (!PM_PositionBlocked (org))
				{
					self.origin = org;
					return;
				}
				y = y + 1;
			}
			x = x + 1;
		}
		z = z + 1;
	}

	dprint ("player is stuck\n");
};

/*
	Movers
	MOVETYPE_PUSH entities pass through MOVETYPE_NONE players, so riding and
	being pushed is done here. Players run before movers in a server frame,
	so the mover's motion since the last player frame is its origin change.
*/
/*
	A blocked mover must not pass through the player. The engine pushers ignore
	MOVETYPE_NONE players, so the mover already made its last step into him:
	take that step back and give the time back to its local clock, which delays
	its next think by the same amount. The mover then stalls for as long as the
	player stays in the way and keeps calling its blocked function.
	Things standing on the mover were carried by the engine and go back too.
*/
void(entity mover, vector step) PM_StallMover =
{
	local entity rider;
	local vector centre;

	centre = (mover.absmin + mover.absmax) * 0.5;
	rider = findradius (centre, vlen (mover.size) * 0.5 + 64);
	while (rider)
	{
		if (rider.groundentity == mover && (rider.flags & FL_ONGROUND) && !(rider.flags & FL_CLIENT) && rider.movetype != MOVETYPE_PUSH)
			setorigin (rider, rider.origin - step);
		rider = rider.chain;
	}

	setorigin (mover, mover.origin - step);
	mover.ltime = mover.ltime - frametime;
};

void() PM_RideMovers =
{
	local entity mover, oself, oother;
	local vector delta, push;
	local float oldsolid;

	// follow the mover the player was standing on
	mover = self.pm_pusher;
	self.pm_pusher = world;
	if (mover != world && mover.movetype == MOVETYPE_PUSH && (self.flags & FL_ONGROUND) && self.groundentity == mover)
	{
		delta = mover.origin - self.pm_pusher_origin;
		if (delta != '0 0 0')
		{
			// the mover may already overlap the player, so it must not stop this move
			oldsolid = mover.solid;
			mover.solid = SOLID_NOT;
			tracebox (self.origin, self.mins, self.maxs, self.origin + delta, FALSE, self);
			mover.solid = oldsolid;
			if (!trace_allsolid)
				self.origin = trace_endpos;
		}
	}

	// a mover that moved into the player pushes him along its motion
	tracebox (self.origin, self.mins, self.maxs, self.origin, FALSE, self);
	if (!trace_startsolid)
		return;
	mover = trace_ent;
	if (mover == world || mover.movetype != MOVETYPE_PUSH)
		return;

	push = mover.velocity * frametime;
	if (push == '0 0 0')
		return;		// a mover at rest pushes nobody and is never blocked

	oldsolid = mover.solid;
	mover.solid = SOLID_NOT;
	tracebox (self.origin, self.mins, self.maxs, self.origin + push, FALSE, self);
	mover.solid = oldsolid;
	if (!trace_allsolid && !PM_PositionBlocked (trace_endpos))
	{
		self.origin = trace_endpos;
		return;
	}

	// No room to get out of the way: the player blocks the mover.
	if (mover.pm_stall_time == time)
		return;		// another player already stalled it this frame
	mover.pm_stall_time = time;
	PM_StallMover (mover, push);

	// Doors and plats hurt the player and reverse from their blocked function,
	// trains and secret doors hurt him and try again next frame.
	if (mover.blocked)
	{
		oself = self;
		oother = other;
		self = mover;
		other = oself;
		self.blocked ();
		self = oself;
		other = oother;
	}
};

void() PM_RememberMover =
{
	if ((self.flags & FL_ONGROUND) && self.groundentity != world && self.groundentity.movetype == MOVETYPE_PUSH)
	{
		self.pm_pusher = self.groundentity;
		self.pm_pusher_origin = self.groundentity.origin;
	}
	else
		self.pm_pusher = world;
};

// The view kick of damage and weapons fades out at 10 degrees per second.
void() PM_DropPunchAngle =
{
	local float len;

	len = vlen (self.punchangle);
	if (!len)
		return;
	self.punchangle = self.punchangle * (1 / len);
	len = len - 10 * frametime;
	if (len < 0)
		len = 0;
	self.punchangle = self.punchangle * len;
};

// Body angles: a third of the view pitch, the view yaw, and a roll from strafing speed.
void() PM_SetAngles =
{
	local vector view;
	local float side, sign, rollangle, rollspeed;

	makevectors (self.angles);
	side = self.velocity * v_right;
	sign = 1;
	if (side < 0)
		sign = -1;
	side = fabs (side);

	// the same cvars the client uses for its own view roll
	rollangle = cvar ("cl_rollangle");
	rollspeed = cvar ("cl_rollspeed");
	if (rollspeed <= 0)
		rollspeed = 200;	// dedicated servers have no client cvars

	if (side < rollspeed)
		side = side * rollangle / rollspeed;
	else
		side = rollangle;

	self.angles_z = side * sign * 4;

	if (!self.fixangle)
	{
		view = self.v_angle + self.punchangle;
		self.angles_x = -view_x / 3;
		self.angles_y = view_y;
	}
};

// waterlevel: 0 dry, 1 feet, 2 waist, 3 eyes. watertype: the liquid at the feet.
void() PM_CategorizeWater =
{
	local vector point;
	local float cont;

	self.waterlevel = 0;
	self.watertype = CONTENT_EMPTY;

	point = self.origin;
	point_z = self.origin_z + self.mins_z + 1;
	cont = pointcontents (point);
	if (cont > CONTENT_WATER)
		return;

	self.watertype = cont;
	self.waterlevel = 1;

	point_z = self.origin_z + (self.mins_z + self.maxs_z) * 0.5;
	if (pointcontents (point) > CONTENT_WATER)
		return;
	self.waterlevel = 2;

	point_z = self.origin_z + self.view_ofs_z;
	if (pointcontents (point) > CONTENT_WATER)
		return;
	self.waterlevel = 3;
};

// FL_INWATER marks a player who is in a liquid, so entering and leaving play once.
void() PM_WaterTransition =
{
	if (!self.waterlevel)
	{
		if (self.flags & FL_INWATER)
		{
			sound (self, CHAN_BODY, "misc/outwater.wav", 1, ATTN_NORM);
			self.flags = self.flags - FL_INWATER;
		}
		return;
	}

	if (!(self.flags & FL_INWATER))
	{
		if (self.watertype == CONTENT_LAVA)
			sound (self, CHAN_BODY, "player/inlava.wav", 1, ATTN_NORM);
		else if (self.watertype == CONTENT_SLIME)
			sound (self, CHAN_BODY, "player/slmbrn2.wav", 1, ATTN_NORM);
		else
			sound (self, CHAN_BODY, "player/inh2o.wav", 1, ATTN_NORM);
		self.flags = self.flags | FL_INWATER;
	}

	// liquids drag the player, more the deeper he is
	if (!(self.flags & FL_WATERJUMP))
		self.velocity = self.velocity - self.velocity * (0.8 * self.waterlevel * frametime);
};

void() PM_Friction =
{
	local float speed, newspeed, control, friction;
	local vector start, stop, flat;

	flat = self.velocity;
	flat_z = 0;
	speed = vlen (flat);
	if (!speed)
		return;

	friction = cvar ("sv_friction");

	// more friction when the leading edge is over a drop, so the player stops before falling off
	start_x = self.origin_x + self.velocity_x / speed * 16;
	start_y = self.origin_y + self.velocity_y / speed * 16;
	start_z = self.origin_z + self.mins_z;
	stop = start;
	stop_z = start_z - 34;
	traceline (start, stop, TRUE, self);
	if (trace_fraction == 1)
		friction = friction * cvar ("edgefriction");

	control = speed;
	if (control < cvar ("sv_stopspeed"))
		control = cvar ("sv_stopspeed");
	newspeed = speed - frametime * control * friction;
	if (newspeed < 0)
		newspeed = 0;

	self.velocity = self.velocity * (newspeed / speed);
};

void(float wishspeed, vector wishdir) PM_Accelerate =
{
	local float addspeed, accelspeed;

	addspeed = wishspeed - self.velocity * wishdir;
	if (addspeed <= 0)
		return;
	accelspeed = cvar ("sv_accelerate") * frametime * wishspeed;
	if (accelspeed > addspeed)
		accelspeed = addspeed;
	self.velocity = self.velocity + wishdir * accelspeed;
};

// In the air only 30 units per second can be added in any direction, which
// still allows steering a jump and strafe jumping.
void(float wishspeed, vector wishvel) PM_AirAccelerate =
{
	local float wishspd, addspeed, accelspeed;
	local vector wishdir;

	wishspd = vlen (wishvel);
	wishdir = normalize (wishvel);
	if (wishspd > 30)
		wishspd = 30;

	addspeed = wishspd - self.velocity * wishdir;
	if (addspeed <= 0)
		return;
	accelspeed = cvar ("sv_accelerate") * wishspeed * frametime;
	if (accelspeed > addspeed)
		accelspeed = addspeed;
	self.velocity = self.velocity + wishdir * accelspeed;
};

void(float fmove, float smove) PM_AirMove =
{
	local vector wishvel, wishdir;
	local float wishspeed, maxspeed;

	// the body angles, not the view, so looking up or down walks a bit slower as in the classic physics
	makevectors (self.angles);

	// do not let the player back into the teleporter he just came out of
	if (time < self.teleport_time && fmove < 0)
		fmove = 0;

	wishvel = v_forward * fmove + v_right * smove;
	wishvel_z = 0;

	wishdir = normalize (wishvel);
	wishspeed = vlen (wishvel);
	maxspeed = cvar ("sv_maxspeed");
	if (wishspeed > maxspeed)
	{
		wishvel = wishvel * (maxspeed / wishspeed);
		wishspeed = maxspeed;
	}

	if (self.flags & FL_ONGROUND)
	{
		PM_Friction ();
		PM_Accelerate (wishspeed, wishdir);
	}
	else
		PM_AirAccelerate (wishspeed, wishvel);
};

void(float fmove, float smove, float umove) PM_WaterMove =
{
	local vector wishvel;
	local float wishspeed, maxspeed, speed, newspeed, addspeed, accelspeed;

	// swimming follows the full view direction
	makevectors (self.v_angle);
	wishvel = v_forward * fmove + v_right * smove;

	if (!fmove && !smove && !umove)
		wishvel_z = wishvel_z - 60;	// sink slowly without input
	else
		wishvel_z = wishvel_z + umove;

	wishspeed = vlen (wishvel);
	maxspeed = cvar ("sv_maxspeed");
	if (wishspeed > maxspeed)
	{
		wishvel = wishvel * (maxspeed / wishspeed);
		wishspeed = maxspeed;
	}
	wishspeed = wishspeed * 0.7;

	// water friction
	speed = vlen (self.velocity);
	if (speed)
	{
		newspeed = speed - frametime * speed * cvar ("sv_friction");
		if (newspeed < 0)
			newspeed = 0;
		self.velocity = self.velocity * (newspeed / speed);
	}
	else
		newspeed = 0;

	// water acceleration
	if (!wishspeed)
		return;
	addspeed = wishspeed - newspeed;
	if (addspeed <= 0)
		return;
	accelspeed = cvar ("sv_accelerate") * wishspeed * frametime;
	if (accelspeed > addspeed)
		accelspeed = addspeed;
	self.velocity = self.velocity + normalize (wishvel) * accelspeed;
};

// While jumping out of the water, keep the push towards the ledge until the
// player is out or the time runs out.
void() PM_WaterJump =
{
	if (time > self.teleport_time || !self.waterlevel)
	{
		self.flags = self.flags - (self.flags & FL_WATERJUMP);
		self.teleport_time = 0;
	}
	self.velocity_x = self.movedir_x;
	self.velocity_y = self.movedir_y;
};

// Waist deep in front of a ledge with room above it: jump out of the water.
void() PM_CheckWaterJump =
{
	local vector start, end, flatforward;

	if (self.waterlevel != 2)
		return;

	makevectors (self.angles);
	flatforward = v_forward;
	flatforward_z = 0;
	flatforward = normalize (flatforward);

	start = self.origin;
	start_z = start_z + 8;
	end = start + flatforward * 24;
	traceline (start, end, TRUE, self);
	if (trace_fraction == 1)
		return;		// no wall in front

	start_z = start_z + self.maxs_z - 8;
	end = start + flatforward * 24;
	self.movedir = trace_plane_normal * -50;
	traceline (start, end, TRUE, self);
	if (trace_fraction < 1)
		return;		// the wall goes above the head, nothing to climb on

	self.flags = self.flags | FL_WATERJUMP;
	self.flags = self.flags - (self.flags & FL_JUMPRELEASED);
	self.velocity_z = 225;
	self.teleport_time = time + 2;	// give up the push after two seconds
};

// Jump on button2. FL_JUMPRELEASED needs a frame without the button before the
// next jump, so holding it does not keep bouncing.
void() PM_Jump =
{
	if (!self.button2)
	{
		self.flags = self.flags | FL_JUMPRELEASED;
		return;
	}

	if (self.flags & FL_WATERJUMP)
		return;

	if (self.waterlevel >= 2)
	{
		// swim up, slower in thicker liquids
		if (self.watertype == CONTENT_WATER)
			self.velocity_z = 100;
		else if (self.watertype == CONTENT_SLIME)
			self.velocity_z = 80;
		else
			self.velocity_z = 50;

		if (self.pm_swim_time < time)
		{
			self.pm_swim_time = time + 1;
			if (random () < 0.5)
				sound (self, CHAN_BODY, "misc/water1.wav", 1, ATTN_NORM);
			else
				sound (self, CHAN_BODY, "misc/water2.wav", 1, ATTN_NORM);
		}
		return;
	}

	if (!(self.flags & FL_ONGROUND))
		return;
	if (!(self.flags & FL_JUMPRELEASED))
		return;

	self.flags = self.flags - FL_JUMPRELEASED;
	PlayerJump ();
	// leaving the ground, so the move does not climb steps or keep ground friction
	self.flags = self.flags - (self.flags & FL_ONGROUND);
};

// Optional measurement output: 'set pm_debug 1' prints the ground speed while
// it changes and the height of every jump or fall when landing.
void(float wasonground, float startz) PM_DebugReport =
{
	local float speed;
	local vector flat;

	if (!(self.flags & FL_ONGROUND))
	{
		if (wasonground)
			self.pm_air_top = startz;
		if (self.origin_z > self.pm_air_top)
			self.pm_air_top = self.origin_z;
		return;
	}

	if (!wasonground)
	{
		dprint ("pm_debug: landed, apex ");
		dprint (ftos (self.pm_air_top - self.origin_z));
		dprint (" above landing\n");
	}

	flat = self.velocity;
	flat_z = 0;
	speed = vlen (flat);
	if (speed > 1)
	{
		dprint ("pm_debug: ground speed ");
		dprint (ftos (speed));
		dprint ("\n");
	}
};

void() PM_PlayerSpawn =
{
	self.pm_pusher = world;
	self.pm_swim_time = 0;
	self.pm_air_top = self.origin_z;
	self.oldorigin = self.origin;
	self.flags = self.flags - (self.flags & FL_WATERJUMP);

	PM_CategorizeWater ();
	if (self.waterlevel)
		self.flags = self.flags | FL_INWATER;	// spawning in a liquid is no splash
	else
		self.flags = self.flags - (self.flags & FL_INWATER);

	PM_CheckGround ();
};

void() PM_PlayerPreThink =
{
	local float alive, falling, fall_speed, wasonground, startz;

	// The engine runs PlayerPreThink for a connected client before
	// PutClientInServer has placed it, while the edict still has no size and
	// sits at the world origin. Nothing must move it until it has spawned.
	if (self.classname != "player")
		return;

	// The noclip and fly cheats stay with the engine: its commands toggle by
	// comparing movetype and switch back to MOVETYPE_WALK when turned off.
	// Leaving those movetypes alone keeps the toggles, messages and the
	// noclip-off unstick search working without forwarding client commands.
	if (self.movetype == MOVETYPE_NOCLIP || self.movetype == MOVETYPE_FLY)
		return;
	if (self.movetype == MOVETYPE_WALK)
		self.movetype = MOVETYPE_NONE;	// a cheat was turned off
	if (self.movetype != MOVETYPE_NONE)
		return;		// e.g. a tossed corpse, moved by the engine

	// the intermission camera must not fall or move
	if (intermission_running)
		return;
	if (frametime <= 0)
		return;

	wasonground = self.flags & FL_ONGROUND;
	startz = self.origin_z;

	PM_RideMovers ();
	PM_DropPunchAngle ();
	PM_CategorizeWater ();

	alive = (self.deadflag == DEAD_NO && self.health > 0);
	if (alive)
	{
		PM_WaterTransition ();
		PM_SetAngles ();

		// same order as the classic physics: input first, then the jump checks, then the move
		if (self.flags & FL_WATERJUMP)
			PM_WaterJump ();
		else if (self.waterlevel >= 2)
			PM_WaterMove (self.movement_x, self.movement_y, self.movement_z);
		else
			PM_AirMove (self.movement_x, self.movement_y);

		PM_CheckWaterJump ();
		PM_Jump ();
	}
	else if ((self.flags & FL_ONGROUND) && self.waterlevel < 2)
		PM_Friction ();		// no input while dead, but the body still slides to a stop

	PM_CheckVelocity ();

	falling = FALSE;
	if (self.waterlevel < 2 && !(self.flags & FL_WATERJUMP))
	{
		fall_speed = cvar ("sv_gravity");
		if (self.gravity)
			fall_speed = fall_speed * self.gravity;	// per entity gravity scale, 0 means normal
		self.velocity_z = self.velocity_z - fall_speed * frametime;
		falling = TRUE;
	}

	PM_CheckStuck ();
	PM_WalkMove ();

	// without gravity nothing pressed the player onto the floor during the move
	if (!falling && !(self.flags & FL_ONGROUND) && self.velocity_z <= 0)
		PM_CheckGround ();

	PM_CategorizeWater ();
	PM_RememberMover ();

	// link the new position; the engine links again after PlayerPreThink for trigger touches
	setorigin (self, self.origin);

	if (cvar ("pm_debug"))
		PM_DebugReport (wasonground, startz);
};
