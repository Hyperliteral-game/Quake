// Temporary bodies for shared functions owned by other gameplay files.
// The prototypes live in defs.qc; a prototype without a body compiles but aborts
// the server when called, so this branch carries small working versions until the
// owning file is merged. This whole file is deleted at integration.

// damage.qc (rules): simple radius damage, enough to test explosions
void(entity inflictor, entity attacker, float damage, entity ignore) T_RadiusDamage =
{
	local	float	points;
	local	entity	head;
	local	vector	org;

	head = findradius(inflictor.origin, damage + 40);
	while (head)
	{
		if (head != ignore && head.takedamage)
		{
			org = head.origin + (head.mins + head.maxs) * 0.5;
			points = 0.5 * vlen (inflictor.origin - org);
			if (points < 0)
				points = 0;
			points = damage - points;
			if (head == attacker)
				points = points * 0.5;
			if (points > 0)
				T_Damage (head, inflictor, attacker, points);
		}
		head = head.chain;
	}
};

// damage.qc (rules): gib launch speed grows with the overkill damage
vector(float dm) VelocityForDamage =
{
	local vector v;

	v_x = 100 * (random() * 2 - 1);
	v_y = 100 * (random() * 2 - 1);
	v_z = 200 + 100 * random();
	if (dm > -50)
		v = v * 0.7;
	else if (dm > -200)
		v = v * 2;
	else
		v = v * 10;
	return v;
};

// damage.qc (rules): one flying gib that disappears after a while
void(string gibname, float dm) ThrowGib =
{
	local entity gib;

	gib = spawn();
	gib.origin = self.origin;
	setmodel (gib, gibname);
	setsize (gib, '0 0 0', '0 0 0');
	gib.velocity = VelocityForDamage (dm);
	gib.movetype = MOVETYPE_BOUNCE;
	gib.solid = SOLID_NOT;
	gib.avelocity_x = random() * 600;
	gib.avelocity_y = random() * 600;
	gib.avelocity_z = random() * 600;
	gib.think = SUB_Remove;
	gib.ltime = time;
	gib.nextthink = time + 10 + random() * 10;
	gib.frame = 0;
	gib.flags = 0;
};

// damage.qc (rules): turns self into its own severed head
void(string gibname, float dm) ThrowHead =
{
	setmodel (self, gibname);
	self.frame = 0;
	self.nextthink = -1;
	self.movetype = MOVETYPE_BOUNCE;
	self.takedamage = DAMAGE_NO;
	self.solid = SOLID_NOT;
	self.view_ofs = '0 0 8';
	setsize (self, '-16 -16 0', '16 16 56');
	self.velocity = VelocityForDamage (dm);
	self.origin_z = self.origin_z - 24;
	self.flags = self.flags - (self.flags & FL_ONGROUND);
	self.avelocity = '0 0 0';
	self.avelocity_y = (random() * 2 - 1) * 600;
};
