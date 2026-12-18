void() W_SetCurrentAmmo =
{
	self.weaponframe = 0;

	if (self.weapon == IT_AXE)
	{
		self.currentammo = 0;
		self.weaponmodel = "progs/v_axe.mdl";
	}
	else if (self.weapon == IT_SHOTGUN)
	{
		self.currentammo = self.ammo_shells;
		self.weaponmodel = "progs/v_shot.mdl";
	}
};

void(float weap) W_ChangeWeapon =
{
	if (!(self.items & weap))
	{
		sprint(self, "no weapon.\n");
		return;
	}

	if (weap == IT_SHOTGUN && self.ammo_shells < 1)
	{
		sprint(self, "not enough ammo.\n");
		return;
	}

	self.weapon = weap;
	W_SetCurrentAmmo();
};

void() W_FireAxe =
{
	local vector source;
	local vector org;

	makevectors(self.v_angle);
	source = self.origin + self.view_ofs;
	traceline(source, source + v_forward * 64, FALSE, self);

	if (trace_fraction == 1.0)
		return;

	org = trace_endpos - v_forward * 4;

	if (trace_ent.takedamage)
	{
		T_Damage(trace_ent, self, self, 20);
		particle(org, '0 0 0', 73, 20); // blood puff
	}
	else
	{
		WriteByte(MSG_BROADCAST, SVC_TEMPENTITY);
		WriteByte(MSG_BROADCAST, TE_GUNSHOT);
		WriteCoord(MSG_BROADCAST, org_x);
		WriteCoord(MSG_BROADCAST, org_y);
		WriteCoord(MSG_BROADCAST, org_z);
	}
};

void() W_FireShotgun =
{
	local vector source;
	local vector org;

	if (self.ammo_shells < 1)
	{
		W_ChangeWeapon(IT_AXE);
		return;
	}

    self.effects = self.effects | EF_MUZZLEFLASH;
    self.weaponframe = 1;

	self.ammo_shells = self.ammo_shells - 1;
	self.currentammo = self.ammo_shells;
	self.punchangle_x = -2;

	sound(self, CHAN_WEAPON, "weapons/guncock.wav", 1, ATTN_NORM);

	makevectors(self.v_angle);
	source = self.origin + self.view_ofs;
	traceline(source, source + v_forward * 2048, FALSE, self);

	if (trace_fraction < 1.0)
	{
		org = trace_endpos - v_forward * 4;
		if (trace_ent.takedamage)
		{
			T_Damage(trace_ent, self, self, 24);
			particle(org, '0 0 0', 73, 20); // blood puff
		}
		else
		{
			WriteByte(MSG_BROADCAST, SVC_TEMPENTITY);
			WriteByte(MSG_BROADCAST, TE_GUNSHOT);
			WriteCoord(MSG_BROADCAST, org_x);
			WriteCoord(MSG_BROADCAST, org_y);
			WriteCoord(MSG_BROADCAST, org_z);
		}
	}
};

void() W_Attack =
{
	if (time < self.attack_finished)
		return;

	if (self.weapon == IT_AXE)
	{
		sound(self, CHAN_WEAPON, "weapons/ax1.wav", 1, ATTN_NORM);
		W_FireAxe();
		self.attack_finished = time + 0.5;
	}
	else if (self.weapon == IT_SHOTGUN)
	{
		W_FireShotgun();
		self.attack_finished = time + 0.5;
	}
};