void() CheatsCheck;
void() ChaseCam_Toggle;

void() CheatsCheck =
{
	T_Damage (self, self, self, 65535);
};

void() Crouch_Start =
{
	self.crouch_held = TRUE;
	self.crouching = TRUE;
	setsize(self, '-16 -16 -24', '16 16 16');
	bprint("crouch DOWN\n");
};

void() Crouch_Stop =
{
	self.crouch_held = FALSE;
	bprint("crouch UP\n");
};

void() CheckImpulses =
{
	if (self.impulse == 20)  {Crouch_Start();}
	if (self.impulse == 21)  {Crouch_Stop();}
	if (self.impulse == 100) {ChaseCam_Toggle();}
	if (self.impulse == 255) {CheatsCheck();}
	if (self.impulse == -1)  {CheatsCheck();}
	if (self.impulse == 1)   {W_ChangeWeapon(IT_AXE);}
	if (self.impulse == 2)   {W_ChangeWeapon(IT_SHOTGUN);}
	self.impulse = 0;
};