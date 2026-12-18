void() CheatsCheck;
void() ChaseCam_Toggle;

void() CheatsCheck =
{
	T_Damage (self, self, self, 65535);
};

// impulse 9: every weapon, both keys and full ammo. Single player only.
void() CheatCommand =
{
	if (deathmatch || coop)
		return;

	self.ammo_rockets = 100;
	self.ammo_nails = 200;
	self.ammo_shells = 100;
	self.ammo_cells = 200;
	self.items = self.items | IT_AXE | IT_SHOTGUN | IT_SUPER_SHOTGUN | IT_NAILGUN | IT_SUPER_NAILGUN
		| IT_GRENADE_LAUNCHER | IT_ROCKET_LAUNCHER | IT_LIGHTNING | IT_KEY1 | IT_KEY2;

	self.weapon = IT_ROCKET_LAUNCHER;
	self.impulse = 0;
	W_SetCurrentAmmo ();
};

// impulse 11: adds one more rune to serverflags each time. Single player only.
void() ServerflagsCommand =
{
	if (deathmatch || coop)
		return;
	serverflags = serverflags * 2 + 1;
};

// impulse 255: 30 seconds of quad damage. Single player only.
void() QuadCheat =
{
	if (deathmatch || coop)
		return;
	self.super_time = 1;
	self.super_damage_finished = time + 30;
	self.items = self.items | IT_QUAD;
	dprint ("quad cheat\n");
};

void() Crouch_Start =
{
	self.crouch_held = TRUE;
	self.crouching = TRUE;
	setsize(self, '-16 -16 -24', '16 16 16');
};

void() Crouch_Stop =
{
	self.crouch_held = FALSE;
};

void() CheckImpulses =
{
	if (self.impulse == 20)  {Crouch_Start();}
	if (self.impulse == 21)  {Crouch_Stop();}
	if (self.impulse == 100) {ChaseCam_Toggle();}
	if (self.impulse == -1)  {CheatsCheck();}
	if (self.impulse == 1)   {W_ChangeWeapon(IT_AXE);}
	if (self.impulse == 2)   {W_ChangeWeapon(IT_SHOTGUN);}
	if (self.impulse == 3)   {W_ChangeWeapon(IT_SUPER_SHOTGUN);}
	if (self.impulse == 4)   {W_ChangeWeapon(IT_NAILGUN);}
	if (self.impulse == 5)   {W_ChangeWeapon(IT_SUPER_NAILGUN);}
	if (self.impulse == 6)   {W_ChangeWeapon(IT_GRENADE_LAUNCHER);}
	if (self.impulse == 7)   {W_ChangeWeapon(IT_ROCKET_LAUNCHER);}
	if (self.impulse == 8)   {W_ChangeWeapon(IT_LIGHTNING);}
	if (self.impulse == 9)   {CheatCommand();}
	if (self.impulse == 10)  {CycleWeaponCommand();}
	if (self.impulse == 11)  {ServerflagsCommand();}
	if (self.impulse == 12)  {CycleWeaponReverseCommand();}
	if (self.impulse == 255) {QuadCheat();}
	self.impulse = 0;
};
