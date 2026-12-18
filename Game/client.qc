void() Chasecam_Update;
void() ClientKill;
void() ClientConnect;
void() ClientDisconnect;
void() PlayerPreThink;
void() PlayerPostThink;
void() PlayerDeathThink;
void() respawn;
void() PutClientInServer;
void() WaterMove;
entity() FindIntermission; // rules.qc
void(entity client, entity spot) Intermission_PlaceClient; // rules.qc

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
 // Nothing to kill while watching the intermission or while already dead
 if (intermission_running)
  return;
 if (self.deadflag != DEAD_NO)
  return;
 bprint (self.netname);
 bprint (" suicides\n");
 self.frags = self.frags - 2; // the same penalty as dying to the world twice, so suicide never pays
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
 if (coop)
 {
 // Coop players come back with what they carried when the level started
 setspawnparms (self);
 PutClientInServer();
 }
 else if (deathmatch)
 {
 // Deathmatch respawns always start over with the default inventory
 SetNewParms ();
 PutClientInServer();
 }
 else
 {
 localcmd ("restart\n");
 }
};

void() PlayerPreThink =
{
	// The stats screen freezes everything else: no impulse may turn the chase
	// camera back on or change the inventory that SetChangeParms carries over
	if (intermission_running)
	{
		IntermissionThink (); // waits for a button to leave the level
		return;
	}
	// Only the living switch weapons or use cheats, so a corpse keeps what it dropped
	if (self.deadflag == DEAD_NO)
		CheckImpulses();
	Chasecam_Update();
	SetClientFrame ();
	PM_PlayerPreThink (); // Gamecode player movement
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
		W_Attack ();

	if (time >= self.attack_finished)
	{
		self.weaponframe = 0;
		self.effects = self.effects - (self.effects & EF_MUZZLEFLASH);
	}

};

void() PutClientInServer =
{
local entity spawn_spot; // This holds where we want to spawn
spawn_spot = SelectSpawnPoint (); // start, coop or deathmatch spot depending on the game mode
self.classname = "player"; // I'm a player 
self.health = self.max_health = 100; // My health and my max is 100
self.takedamage = DAMAGE_AIM; // I can be fired at 
self.solid = SOLID_SLIDEBOX; // Things sort of 'slide' past me 
self.movetype = MOVETYPE_NONE; // Movement runs in the gamecode (movement.qc)
self.flags = FL_CLIENT; // Yes, I'm a client 
self.deadflag = DEAD_NO; // alive again after a respawn
self.deathtype = string_null;
self.air_finished = time + 12; // full breath
self.dmg = 2; // drowning damage starts low
self.pain_finished = 0;
self.attack_finished = time;
self.jump_flag = 0;
self.effects = 0;
self.super_damage_finished = 0; // powerups never survive a respawn
self.invincible_finished = 0;
self.invisible_finished = 0;
self.radsuit_finished = 0;
self.super_time = 0;
self.invincible_time = 0;
self.invisible_time = 0;
self.rad_time = 0;

self.th_die = PlayerDie;
self.th_pain = PlayerPain;

self.origin = spawn_spot.origin + '0 0 1'; // Move to the spawnspot location 
self.angles = spawn_spot.angles; // Face the angle the spawnspot indicates 
self.fixangle = TRUE; // Turn this way immediately 

setmodel (self, "progs/player.mdl"); // Set player model
setsize (self, VEC_HULL_MIN, VEC_HULL_MAX); // Set my size 

DecodeLevelParms (); // inventory, health and armor carried from the previous level (parm1..parm9)
W_SetCurrentAmmo (); // view model and ammo counter for the decoded weapon

self.crouching = FALSE;
self.crouch_held = FALSE;
self.crouch_debounce = 0;
self.view_ofs = '0 0 22'; // Center my view
self.velocity = '0 0 0'; // Stop any old movement
PM_PlayerSpawn (); // Reset gamecode movement state

// A client joining while the level-end screen is up goes straight to it
if (intermission_running)
{
 Intermission_PlaceClient (self, FindIntermission ());
 msg_entity = self;
 WriteByte (MSG_ONE, SVC_INTERMISSION);
 return;
}

// Teleport effect, and anyone standing on the spot is telefragged
makevectors (self.angles);
spawn_tfog (self.origin + v_forward * 20);
spawn_tdeath (self.origin, self);
};

void() ClientConnect =
{
 bprint (self.netname);
 bprint (" entered the game\n");
};

void() ClientDisconnect =
{
                // When a deathmatch limit ended the game the server drops everyone, do not announce each one
                if (!gameover)
                {
                bprint (self.netname);
		bprint (" left the game with ");
		bprint (ftos(self.frags));
		bprint (" frags\n");
	        sound (self, CHAN_BODY, "player/tornoff2.wav", 1, ATTN_NONE);
                }
		Player_LeaveBody ();
};

void() PlayerPostThink =
{        
        // Nobody lands or takes fall damage while the level-end screen is up
        if (intermission_running)
                return;
        if ((self.jump_flag < -300) && (self.flags & FL_ONGROUND) && (self.health > 0))
        {
                if (self.watertype == CONTENT_WATER)
                        sound (self, CHAN_BODY, "player/h2ojump.wav", 1, ATTN_NORM);
                else if (self.jump_flag < -650)
                {
                        self.deathtype = "falling"; // must be set before the damage so the obituary can read it
                        T_Damage (self, world, world, 5);
                        self.deathtype = string_null;
                        sound (self, CHAN_VOICE, "player/land2.wav", 1, ATTN_NORM);
                }
                else
                        sound (self, CHAN_VOICE, "player/land.wav", 1, ATTN_NORM);
                self.jump_flag = 0;
        }
        if (!(self.flags & FL_ONGROUND))
                self.jump_flag = self.velocity_z;
	CheckPowerups ();
};