// Temporary bodies for shared functions owned by other gameplay files.
// defs.qc already declares them; without a body a call would abort the server
// (NULL function), so the world entities get minimal stand-ins until the real
// files are merged. This whole file is deleted at integration.

// damage.qc: plain radius damage, without the line of sight test
void(entity inflictor, entity attacker, float damage, entity ignore) T_RadiusDamage =
{
	local entity head;
	local float points;

	head = findradius (inflictor.origin, damage + 40);
	while (head)
	{
		if (head != ignore && head.takedamage)
		{
			points = damage - 0.5 * vlen (inflictor.origin - (head.absmin + head.absmax) * 0.5);
			if (head == attacker)
				points = points * 0.5;
			if (points > 0)
				T_Damage (head, inflictor, attacker, points);
		}
		head = head.chain;
	}
};

// weapons.qc: show the blast, then free the entity
void() BecomeExplosion =
{
	WriteByte (MSG_BROADCAST, SVC_TEMPENTITY);
	WriteByte (MSG_BROADCAST, TE_EXPLOSION);
	WriteCoord (MSG_BROADCAST, self.origin_x);
	WriteCoord (MSG_BROADCAST, self.origin_y);
	WriteCoord (MSG_BROADCAST, self.origin_z);
	remove (self);
};

void() spike_touch =
{
	if (other.takedamage)
		T_Damage (other, self, self.owner, 9);
	remove (self);
};

void() superspike_touch =
{
	if (other.takedamage)
		T_Damage (other, self, self.owner, 18);
	remove (self);
};

void(vector org, vector dir) launch_spike =
{
	newmis = spawn ();
	newmis.owner = self;
	newmis.classname = "spike";
	newmis.movetype = MOVETYPE_FLYMISSILE;
	newmis.solid = SOLID_BBOX;
	newmis.touch = spike_touch;
	newmis.angles = vectoangles (dir);
	newmis.velocity = dir * 1000;
	newmis.nextthink = time + 6;
	newmis.think = SUB_Remove;
	setmodel (newmis, "progs/spike.mdl");
	setsize (newmis, VEC_ORIGIN, VEC_ORIGIN);
	setorigin (newmis, org);
};

// monster_enforcer.qc
void(vector org, vector vec) LaunchLaser =
{
	launch_spike (org, normalize (vec));
	newmis.classname = "laser";
	newmis.velocity = normalize (vec) * 600;
	setmodel (newmis, "progs/laser.mdl");
	setsize (newmis, VEC_ORIGIN, VEC_ORIGIN);
};

// ai.qc
void() t_movetarget = {};

float(entity targ) visible =
{
	traceline (self.origin + self.view_ofs, targ.origin + targ.view_ofs, TRUE, self);
	return (trace_fraction == 1);
};
