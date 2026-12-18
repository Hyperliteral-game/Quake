void() Chasecam_Update;
void() ClientKill;
void() ClientConnect;
void() ClientDisconnect;
void() PlayerPreThink;
void() PlayerPostThink;
void() PlayerDeathThink;
void() respawn;
void() PutClientInServer;

void() Crouch_Update =
{
	float target_z;
	float speed;

	// If crouch is released, poll headroom using crouch_debounce instead of every frame
	if (!self.crouch_held && self.crouching && time >= self.crouch_debounce)
	{
		self.crouch_debounce = time + 0.1; // check every 100ms
		traceline(self.origin, self.origin + '0 0 34', FALSE, self);
		if (trace_fraction == 1)
		{
			self.crouching = FALSE;
			setsize(self, VEC_HULL_MIN, VEC_HULL_MAX);
		}
	}

	if (self.crouching)
		target_z = 12;
	else
		target_z = 22;

	speed = frametime * 12; // tweak: 8 = slower, 16 = snappier
	if (speed > 1)
		speed = 1;

	self.view_ofs_z = self.view_ofs_z + (target_z - self.view_ofs_z) * speed;

	if (self.crouching && (self.flags & FL_ONGROUND))
	{
		self.velocity_x = self.velocity_x * 0.92;
		self.velocity_y = self.velocity_y * 0.92;
	}
};

void() ClientKill =
{
 bprint (self.netname);
 bprint (" suicides\n");
 self.frags = self.frags - 2;
 respawn();
};

void() PlayerDeathThink =
{
        if (self.deadflag == DEAD_DEAD)
        {
                if (self.button2 || self.button1 || self.button0)
                        return;
                self.deadflag = DEAD_RESPAWNABLE;
                return;
        }
        if (!self.button2 && !self.button1 && !self.button0)
                return;
        self.button0 = 0;
        self.button1 = 0;
        self.button2 = 0;
        respawn();
        self.deadflag = 0; // bug fix
};

void() respawn =
{
 if (coop || deathmatch)
 {
 PutClientInServer();
 } 
 else
 {
 localcmd ("restart\n");
 }
};

void() PlayerPreThink =
{
 CheckImpulses();
 Chasecam_Update();
 SetClientFrame ();
 WaterMove ();
 if (self.deadflag >= DEAD_DEAD)
 {
 PlayerDeathThink ();
 return;
 }

 if (self.deadflag == DEAD_DYING)
 return; // dying so do nothing

 Crouch_Update ();

 if (self.button0)
 {
 W_Attack ();
 }

 if (self.button2)
 {
 PlayerJump ();
 }
};

void() PutClientInServer =
{
local entity spawn_spot; // This holds where we want to spawn
spawn_spot = find (world, classname, "info_player_start"); // Find it 
self.classname = "player"; // I'm a player 
self.health = self.max_health = 100; // My health and my max is 100
self.takedamage = DAMAGE_AIM; // I can be fired at 
self.solid = SOLID_SLIDEBOX; // Things sort of 'slide' past me 
self.movetype = MOVETYPE_WALK; // Yes I want to walk 
self.flags = FL_CLIENT; // Yes, I'm a client 

self.items = IT_AXE | IT_SHOTGUN;
self.ammo_shells = 25;
self.weapon = IT_SHOTGUN; // Shotgun as default
self.attack_finished = 0;
W_SetCurrentAmmo();

self.th_die = PlayerDie;
self.th_pain = PlayerPain;

self.origin = spawn_spot.origin + '0 0 1'; // Move to the spawnspot location 
self.angles = spawn_spot.angles; // Face the angle the spawnspot indicates 
self.fixangle = TRUE; // Turn this way immediately 

setmodel (self, "progs/player.mdl"); // Set player model
setsize (self, VEC_HULL_MIN, VEC_HULL_MAX); // Set my size 

self.crouching = FALSE;
self.crouch_held = FALSE;
self.crouch_debounce = 0;
self.view_ofs = '0 0 22'; // Center my view
self.velocity = '0 0 0'; // Stop any old movement
};

void() ClientConnect =
{
 bprint (self.netname);
 bprint (" entered the game\n");
};

void() ClientDisconnect =
{
                bprint (self.netname);
		bprint (" left the game with ");
		bprint (ftos(self.frags));
		bprint (" frags\n");
	        sound (self, CHAN_BODY, "player/tornoff2.wav", 1, ATTN_NONE);
};

void() PlayerPostThink =
{        
        if ((self.jump_flag < -300) && (self.flags & FL_ONGROUND) && (self.health > 0))
        {
                if (self.watertype == CONTENT_WATER)
                        sound (self, CHAN_BODY, "player/h2ojump.wav", 1, ATTN_NORM);
                else if (self.jump_flag < -650)
                {
                        T_Damage (self, world, world, 5);
                        sound (self, CHAN_VOICE, "player/land2.wav", 1, ATTN_NORM);
                        self.deathtype = "falling";
                }
                else
                        sound (self, CHAN_VOICE, "player/land.wav", 1, ATTN_NORM);
                self.jump_flag = 0;
        }
        if (!(self.flags & FL_ONGROUND))
                self.jump_flag = self.velocity_z;

        // Reset viewmodel animation frame and muzzle flash once cooldown finishes
        if (time >= self.attack_finished)
        {
                if (self.weaponframe != 0)
                        self.weaponframe = 0;
                if (self.effects & EF_MUZZLEFLASH)
                        self.effects = self.effects - (self.effects & EF_MUZZLEFLASH);
        }
};