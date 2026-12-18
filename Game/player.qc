.float anim_time; // used for animation timing
.float anim_end; // end frame for current scene
.float anim_priority; // prioritize animations
.float anim_run; // running or not

// client_t->anim_priority
float ANIM_BASIC		= 0;	// stand / run
float ANIM_PAIN			= 1;
float ANIM_ATTACK		= 2;
float ANIM_DEATH		= 3;

void() DeathSound;

// running
$frame axrun1 axrun2 axrun3 axrun4 axrun5 axrun6
$frame rockrun1 rockrun2 rockrun3 rockrun4 rockrun5 rockrun6

// standing
$frame stand1 stand2 stand3 stand4 stand5
$frame axstnd1 axstnd2 axstnd3 axstnd4 axstnd5 axstnd6
$frame axstnd7 axstnd8 axstnd9 axstnd10 axstnd11 axstnd12

// pain
$frame axpain1 axpain2 axpain3 axpain4 axpain5 axpain6
$frame pain1 pain2 pain3 pain4 pain5 pain6

// death
$frame axdeth1 axdeth2 axdeth3 axdeth4 axdeth5 axdeth6
$frame axdeth7 axdeth8 axdeth9
$frame deatha1 deatha2 deatha3 deatha4 deatha5 deatha6 deatha7 deatha8
$frame deatha9 deatha10 deatha11
$frame deathb1 deathb2 deathb3 deathb4 deathb5 deathb6 deathb7 deathb8
$frame deathb9
$frame deathc1 deathc2 deathc3 deathc4 deathc5 deathc6 deathc7 deathc8
$frame deathc9 deathc10 deathc11 deathc12 deathc13 deathc14 deathc15
$frame deathd1 deathd2 deathd3 deathd4 deathd5 deathd6 deathd7
$frame deathd8 deathd9
$frame deathe1 deathe2 deathe3 deathe4 deathe5 deathe6 deathe7
$frame deathe8 deathe9

// attacks
$frame nailatt1 nailatt2
$frame light1 light2
$frame rockatt1 rockatt2 rockatt3 rockatt4 rockatt5 rockatt6
$frame shotatt1 shotatt2 shotatt3 shotatt4 shotatt5 shotatt6
$frame axatt1 axatt2 axatt3 axatt4 axatt5 axatt6
$frame axattb1 axattb2 axattb3 axattb4 axattb5 axattb6
$frame axattc1 axattc2 axattc3 axattc4 axattc5 axattc6
$frame axattd1 axattd2 axattd3 axattd4 axattd5 axattd6

void () SetClientFrame = // note: call whenever weapon frames are called
{
    if (self.anim_time > time)
        return; // don't call every frame, if it is the animations will play too fast
    self.anim_time = time + 0.1;
    W_WeaponFrame (); // view model shot animation runs at the same 10 Hz rate
    local float anim_change, run;
    if (self.velocity_x || self.velocity_y)
        run = TRUE;
    else
        run = FALSE;
    anim_change = FALSE;
    // check for stop/go and animation transitions
    if (run != self.anim_run && self.anim_priority == ANIM_BASIC)
        anim_change = TRUE;
    if (anim_change != TRUE)
    {
        if (self.frame < self.anim_end)
        { // continue an animation
            self.frame = self.frame + 1;
            return;
        }
        if (self.anim_priority == ANIM_DEATH)
        {
            if (self.deadflag == DEAD_DYING)
            {
                self.nextthink = -1;
                self.deadflag = DEAD_DEAD;
            }
            return; // stay there
        }
    }
    // return to either a running or standing frame
    self.anim_priority = ANIM_BASIC;
    self.anim_run = run;
    if (self.velocity_x || self.velocity_y)
    { // running
        if (self.weapon == IT_AXE)
        { // the axe has its own one-handed poses
            self.frame = $axrun1;
            self.anim_end = $axrun6;
        }
        else
        {
            self.frame = $rockrun1;
            self.anim_end = $rockrun6;
        }
    }
    else
    { // standing
        if (self.weapon == IT_AXE)
        {
            self.frame = $axstnd1;
            self.anim_end = $axstnd12;
        }
        else
        {
            self.frame = $stand1;
            self.anim_end = $stand5;
        }
    }
};

void () PlayerAttackAnim = // called by W_Attack for every shot
{
    local float r;
    if (self.anim_priority == ANIM_DEATH)
        return;
    self.anim_priority = ANIM_ATTACK;
    self.anim_time = time + 0.1; // show the first attack frame for a full step
    if (self.weapon == IT_AXE)
    { // four different swings
        r = random();
        if (r < 0.25)
        {
            self.frame = $axatt1;
            self.anim_end = $axatt6;
        }
        else if (r < 0.5)
        {
            self.frame = $axattb1;
            self.anim_end = $axattb6;
        }
        else if (r < 0.75)
        {
            self.frame = $axattc1;
            self.anim_end = $axattc6;
        }
        else
        {
            self.frame = $axattd1;
            self.anim_end = $axattd6;
        }
    }
    else if (self.weapon == IT_SHOTGUN || self.weapon == IT_SUPER_SHOTGUN)
    {
        self.frame = $shotatt1;
        self.anim_end = $shotatt6;
    }
    else if (self.weapon == IT_NAILGUN || self.weapon == IT_SUPER_NAILGUN)
    { // one frame per nail, alternating with the barrel frame (SetClientFrame resets self.frame between shots)
        if (self.weaponframe & 1)
            self.frame = $nailatt2;
        else
            self.frame = $nailatt1;
        self.anim_end = self.frame;
    }
    else if (self.weapon == IT_LIGHTNING)
    {
        if (self.weaponframe & 1)
            self.frame = $light2;
        else
            self.frame = $light1;
        self.anim_end = self.frame;
    }
    else
    { // grenade and rocket launcher
        self.frame = $rockatt1;
        self.anim_end = $rockatt6;
    }
};

void () GibPlayer = // overkill: the body bursts into gibs and self becomes the head
{
    Gib_Head ("progs/h_player.mdl", self.health);
    Gib_Throw ("progs/gib1.mdl", self.health);
    Gib_Throw ("progs/gib2.mdl", self.health);
    Gib_Throw ("progs/gib3.mdl", self.health);

    self.deadflag = DEAD_DEAD;
    // keep SetClientFrame on the single head frame
    self.anim_priority = ANIM_DEATH;
    self.frame = 0;
    self.anim_end = 0;

    if (damage_attacker.classname == "teledeath" || damage_attacker.classname == "teledeath2")
    {
        sound (self, CHAN_VOICE, "player/teledth1.wav", 1, ATTN_NONE);
        return;
    }
    if (random() < 0.5)
        sound (self, CHAN_VOICE, "player/gib.wav", 1, ATTN_NONE);
    else
        sound (self, CHAN_VOICE, "player/udeath.wav", 1, ATTN_NONE);
};

void () PlayerDie =
{
    // powerups end with the player
    self.items = self.items - (self.items & (IT_INVISIBILITY | IT_INVULNERABILITY | IT_SUIT | IT_QUAD));
    self.invisible_finished = 0;
    self.invincible_finished = 0;
    self.super_damage_finished = 0;
    self.radsuit_finished = 0;
    self.effects = 0;
    if (modelindex_player)
        self.modelindex = modelindex_player; // back from the invisible eyes model

    if (deathmatch || coop)
        DropBackpack ();

    self.weaponmodel = string_null;
    self.weaponframe = 0;
    self.view_ofs = '0 0 -8';
    self.angles_x = self.angles_z = 0;
    self.deadflag = DEAD_DYING;
    self.solid = SOLID_NOT;
    self.movetype = MOVETYPE_TOSS;
    self.flags = self.flags - (self.flags & FL_ONGROUND);
    if (self.velocity_z < 10)
        self.velocity_z = self.velocity_z + random()*300;

    if (self.health < -40)
    {
        GibPlayer ();
        return;
    }

    local float rand;
    rand = rint ((random() * 4) + 1); // rand = 1-5

    self.anim_priority = ANIM_DEATH;
    if (self.weapon == IT_AXE)
    { // the axe has its own death
        self.frame = $axdeth1;
        self.anim_end = $axdeth9;
    }
    else if (rand == 1)
    {
        self.frame = $deatha1;
        self.anim_end = $deatha11;
    }
    else if (rand == 2)
    {
        self.frame = $deathb1;
        self.anim_end = $deathb9;
    }
    else if (rand == 3)
    {
        self.frame = $deathc1;
        self.anim_end = $deathc15;
    }
    else if (rand == 4)
    {
        self.frame = $deathd1;
        self.anim_end = $deathd9;
    }
else
    {
        self.frame = $deathe1;
        self.anim_end = $deathe9;
    }
    DeathSound();
};

void() PainSound =
{
    if (self.health < 0)
        return;
    self.noise = "";
    if (self.watertype == CONTENT_WATER && self.waterlevel == 3)
    { // water pain sounds
        if (random() <= 0.5)
            self.noise = "player/drown1.wav";
        else
            self.noise = "player/drown2.wav";
    }
    else if (self.watertype == CONTENT_SLIME || self.watertype == CONTENT_LAVA)
    { // slime/lava pain sounds
        if (random() <= 0.5)
            self.noise = "player/lburn1.wav";
        else
            self.noise = "player/lburn2.wav";
    }
    if (self.noise)
    {
        sound (self, CHAN_VOICE, self.noise, 1, ATTN_NORM);
        return;
    }
//don't make multiple pain sounds right after each other
    if (self.pain_finished > time)
        return;
    self.pain_finished = time + 0.5;
    local float rs;
    rs = rint((random() * 5) + 1); // rs = 1-6
    if (rs == 1)
        self.noise = "player/pain1.wav";
    else if (rs == 2)
        self.noise = "player/pain2.wav";
    else if (rs == 3)
        self.noise = "player/pain3.wav";
    else if (rs == 4)
        self.noise = "player/pain4.wav";
    else if (rs == 5)
        self.noise = "player/pain5.wav";
    else
        self.noise = "player/pain6.wav";
    sound (self, CHAN_VOICE, self.noise, 1, ATTN_NORM);
};

void () PlayerPain =
{
    if (self.anim_priority < ANIM_PAIN && self.invisible_finished <= time)
    { // call only if not attacking and not already in pain; the invisible eyes have no pain frames
        self.anim_priority = ANIM_PAIN;
        if (self.weapon == IT_AXE)
        {
            self.frame = $axpain1;
            self.anim_end = $axpain6;
        }
        else
        {
            self.frame = $pain1;
            self.anim_end = $pain6;
        }
    }
    PainSound ();
};

void() DeathSound =
{
    local float rs;
    rs = rint ((random() * 4) + 1); // rs = 1-5
    if (self.waterlevel == 3) // water death sound
        self.noise = "player/h2odeath.wav";
    else if (rs == 1)
        self.noise = "player/death1.wav";
    else if (rs == 2)
        self.noise = "player/death2.wav";
    else if (rs == 3)
        self.noise = "player/death3.wav";
    else if (rs == 4)
        self.noise = "player/death4.wav";
    else if (rs == 5)
        self.noise = "player/death5.wav";
    sound (self, CHAN_VOICE, self.noise, 1, ATTN_NONE);
};

void() PlayerJump =
{
	local vector start, end;

	if (self.flags & FL_WATERJUMP)
		return;

	if (self.waterlevel >= 2)
	{
        return;
	}
	if (!(self.flags & FL_ONGROUND))
		return;

	self.button2 = 0;
        self.noise = "player/plyrjmp8.wav";
	sound (self, CHAN_BODY, self.noise, 1, ATTN_NONE);
        self.velocity_z = self.velocity_z + 270;
};

// The engine keeps the edict of a client that left. Turn it into a lifeless
// body, so it blocks nothing, takes no damage, is no target for monsters and
// is no longer counted as a player by spawn spots and the frag limit.
void() Player_LeaveBody =
{
	if (self.camera)
	{
		remove (self.camera);
		self.camera = world;
	}
	self.classname = "player_body";
	self.takedamage = DAMAGE_NO;
	self.solid = SOLID_NOT;
	self.movetype = MOVETYPE_TOSS;
	self.deadflag = DEAD_DEAD;
	self.health = 0;
	self.frags = 0;
	self.items = 0;
	self.effects = 0;
	self.weaponmodel = string_null;
	self.touch = SUB_Null;
	self.think = SUB_Null;
	self.nextthink = -1;
	self.frame = $deatha11;
	setorigin (self, self.origin);
};
