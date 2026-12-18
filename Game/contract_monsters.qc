// Temporary bodies for shared functions owned by other gameplay files
// (damage, subs, weapons). The declarations live in defs.qc. These bodies
// only exist so the monsters can be compiled and run on their own; this
// file is deleted when the real implementations are merged.

vector() contract_randomvec =
{
	local vector v;

	v_x = 2 * (random() - 0.5);
	v_y = 2 * (random() - 0.5);
	v_z = 2 * (random() - 0.5);
	return v;
};

// damage.qc
float(entity targ, entity inflictor) CanDamage =
{
	traceline(inflictor.origin, (targ.absmin + targ.absmax) * 0.5, TRUE, self);
	if (trace_fraction == 1)
		return TRUE;
	return FALSE;
};

void(entity inflictor, entity attacker, float damage, entity ignore) T_RadiusDamage =
{
	local entity head;
	local float points;

	head = findradius(inflictor.origin, damage + 40);
	while (head)
	{
		if (head != ignore && head.takedamage)
		{
			points = damage - 0.5 * vlen(inflictor.origin - (head.absmin + head.absmax) * 0.5);
			if (head == attacker)
				points = points * 0.5;
			if (points > 0 && CanDamage(head, inflictor))
				T_Damage(head, inflictor, attacker, points);
		}
		head = head.chain;
	}
};

void(string gibname, float dm) ThrowGib =
{
	local entity gib;

	gib = spawn();
	setmodel(gib, gibname);
	setsize(gib, '0 0 0', '0 0 0');
	setorigin(gib, self.origin);
	gib.movetype = MOVETYPE_BOUNCE;
	gib.solid = SOLID_NOT;
	gib.velocity = '0 0 200' + contract_randomvec() * 200;
	gib.avelocity = contract_randomvec() * 600;
	gib.think = SUB_Remove;
	gib.nextthink = time + 10 + random() * 10;
};

void(string gibname, float dm) ThrowHead =
{
	setmodel(self, gibname);
	setsize(self, '-16 -16 0', '16 16 56');
	self.frame = 0;
	self.movetype = MOVETYPE_BOUNCE;
	self.solid = SOLID_NOT;
	self.takedamage = DAMAGE_NO;
	self.velocity = '0 0 250' + contract_randomvec() * 100;
	self.nextthink = -1;
};

// subs.qc
void(float normal) SUB_AttackFinished =
{
	self.cnt = 0;
	if (skill != 3)
		self.attack_finished = time + normal;
};

void(void() thinkst) SUB_CheckRefire =
{
	if (skill != 3)
		return;
	if (self.cnt == 1)
		return;
	if (!visible(self.enemy))
		return;
	self.cnt = 1;
	self.think = thinkst;
};

// weapons.qc
void() spike_touch =
{
	if (other == self.owner)
		return;
	if (other.takedamage)
		T_Damage(other, self, self.owner, 9);
	remove(self);
};

void(vector org, vector dir) launch_spike =
{
	newmis = spawn();
	newmis.owner = self;
	newmis.movetype = MOVETYPE_FLYMISSILE;
	newmis.solid = SOLID_BBOX;
	newmis.classname = "spike";
	newmis.angles = vectoangles(dir);
	newmis.touch = spike_touch;
	newmis.think = SUB_Remove;
	newmis.nextthink = time + 6;
	setsize(newmis, '0 0 0', '0 0 0');
	setorigin(newmis, org);
	newmis.velocity = dir * 1000;
};

void(float shotcount, vector dir, vector spread) FireBullets =
{
	local vector src, dst;

	makevectors(self.angles);
	src = self.origin + v_forward * 10;
	src_z = self.absmin_z + self.size_z * 0.7;
	while (shotcount > 0)
	{
		dst = dir + 2 * (random() - 0.5) * spread_x * v_right + 2 * (random() - 0.5) * spread_y * v_up;
		traceline(src, src + dst * 2048, FALSE, self);
		if (trace_fraction != 1 && trace_ent.takedamage)
			T_Damage(trace_ent, self, self, 4);
		shotcount = shotcount - 1;
	}
};

void(vector p1, vector p2, entity from, float damage) LightningDamage =
{
	traceline(p1, p2, FALSE, self);
	if (trace_ent.takedamage)
		T_Damage(trace_ent, from, from, damage);
};

void(vector org, vector vel, float damage) SpawnBlood =
{
	particle(org, vel * 0.1, 73, damage * 2);
};

void() BecomeExplosion =
{
	remove(self);
};

void() DropBackpack =
{
};
