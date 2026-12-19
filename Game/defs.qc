// These lines CANNOT be altered/moved
entity          self;
entity		other;
entity		world;
float		time;
float		frametime;
float		force_retouch;		// force all entities to touch triggers
string		mapname;
float		deathmatch;
float		coop;
float		teamplay;
float		serverflags;		// propagated from level to level, used to
float		total_secrets;
float		total_monsters;
float		found_secrets;		// number of secrets found
float		killed_monsters;	// number of monsters killed
float		parm1, parm2, parm3, parm4, parm5, parm6, parm7, parm8, parm9, parm10, parm11, parm12, parm13, parm14, parm15, parm16;
vector		v_forward, v_up, v_right;	// set by makevectors()
float		trace_allsolid;
float		trace_startsolid;
float		trace_fraction;
vector		trace_endpos;
vector		trace_plane_normal;
float		trace_plane_dist;
entity		trace_ent;
float		trace_inopen;
float		trace_inwater;

entity          msg_entity;                      // destination of single entity writes
void()          main;                            // only for testing
void()		StartFrame;
void()		PlayerPreThink;
void()		PlayerPostThink;
void()		ClientKill;
void()		ClientConnect;
void()		PutClientInServer;		// call after setting the parm1... parms
void()		ClientDisconnect;
void()		SetNewParms;			// called when a client first connects to
void()		SetChangeParms;			// call to set parms for self so they can
void		end_sys_globals;		// flag for structure dumping

.float		modelindex;		// *** model index in the precached list
.vector		absmin, absmax;	// *** origin + mins / maxs
.float		ltime;			// local time for entity
.float		movetype;
.float		solid;
.vector		origin;			// ***
.vector		oldorigin;		// ***
.vector		velocity;
.vector		angles;
.vector		avelocity;
.vector		punchangle;		// temp angle adjust from damage or recoil
.string		classname;		// spawn function
.string		model;
.float		frame;
.float		skin;
.float		effects;
.vector		mins, maxs;		// bounding box extents reletive to origin
.vector		size;			// maxs - mins
.void()		touch;
.void()		use;
.void()		think;
.void()		blocked;		// for doors or plats, called when can't push other
.float		nextthink;
.entity		groundentity;
.float		health;
.float		frags;
.float		weapon;			// one of the IT_SHOTGUN, etc flags
.string		weaponmodel;
.float		weaponframe;
.float		currentammo;
.float		ammo_shells, ammo_nails, ammo_rockets, ammo_cells;
.float		items;			// bit flags
.float		takedamage;
.entity		chain;
.float		deadflag;
.vector		view_ofs;			// add to origin to get eye point
.float		button0;		// fire
.float		button1;		// use
.float		button2;		// jump
.float		impulse;		// weapon changes
.float		fixangle;
.vector		v_angle;		// view / targeting angle for players
.float		idealpitch;		// calculated pitch angle for lookup up slopes
.string		netname;
.entity		enemy;
.float		flags;
.float		colormap;
.float		team;
.float		max_health;		// players maximum health is stored here
.float		teleport_time;	// don't back up
.float		armortype;		// save this fraction of incoming damage
.float		armorvalue;
.float		waterlevel;		// 0 = not in, 1 = feet, 2 = wast, 3 = eyes
.float		watertype;		// a contents value
.float		ideal_yaw;
.float		yaw_speed;
.entity		aiment;
.entity		goalentity;		// a movetarget or an enemy
.float		spawnflags;
.string		target;
.string		targetname;
.float		dmg_take;
.float		dmg_save;
.entity		dmg_inflictor;
.entity		owner;		// who launched a missile
.vector		movedir;	// mostly for doors, but also used for waterjump
.string		message;		// trigger messages
.float		sounds;		// either a cd track number or sound number
.string         noise, noise1, noise2, noise3;  // contains names of wavs to play

void		end_sys_fields;			// flag for structure dumping

// Modifyable

float           IMPULSE_CROUCH = 20; // "bind "c" "impulse 20"" for example
.float  crouching;        // 0 = standing, 1 = crouching
.float  crouch_held;      // 1 while holding crouch, 0 after release
.float  crouch_debounce;  // next time allowed to run headroom traceline check

void()          PlayerJump; // player jump function
void()          func_wall_use; // many entities will use this at future
void()		PlaceItem;

float   IT_SHOTGUN = 1;
float   IT_AXE     = 4096;

.float  attack_finished;

// Scripted Sequence
.string  m_iszEntity;       // targetname or classname of the actor
.string  m_iszNextScript;   // targetname of next scripted_sequence to chain into
.float   m_fMoveTo;         // 0=No, 1=Walk, 2=Run, 4=Instant teleport

// Animation ranges (Quake frame indices; use -1 to skip a phase)
.float   seq_idle_start,   seq_idle_end,   seq_idle_fps;
.float   seq_play_start,   seq_play_end,   seq_play_fps;
.float   seq_post_start,   seq_post_end,   seq_post_fps;
.string  seq_sound;         // optional sound played when action starts
.float   seq_sound_frame;   // frame offset to fire seq_sound

// --- Runtime state (used on both controller & actor) ---
.entity  script_owner;      // on monster: points to active scripted_sequence
.entity  script_actor;      // on controller: points to claimed monster
.float   script_state;      // 0=None, 1=Idle, 2=MoveTo, 3=Play, 4=PostIdle
.float   script_saved_takedamage;
.float   script_saved_movetype;
.void()  script_saved_think;
.void()  script_saved_th_stand;
.void()  script_saved_th_walk;
.void()  script_saved_th_run;
.void(entity attacker, float damage)  script_saved_th_pain;

// Built In functions
void(vector ang) makevectors			= #1;	// sets v_forward, etc globals
void(entity e, vector o) setorigin		= #2;
void(entity e, string m) setmodel		= #3;	// set movetype and solid first
void(entity e, vector min, vector max) setsize	= #4;
void() break					= #6;
float() random					= #7;	// returns 0 - 1
void(entity e, float chan, string samp, float vol, float atten) sound = #8;
vector(vector v) normalize			= #9;
void(string e) error				= #10;
void(string e) objerror				= #11;
float(vector v) vlen				= #12;
float(vector v) vectoyaw			= #13;
entity() spawn					= #14;
void(entity e) remove				= #15;
void(vector v1, vector v2, float nomonsters, entity forent) traceline = #16;	
entity() checkclient				= #17;		// returns a client to look for
entity(entity start, .string fld, string match) find = #18;
string(string s) precache_sound			= #19;
string(string s) precache_model			= #20;
void(entity client, string s)stuffcmd		= #21;
entity(vector org, float rad) findradius	= #22;
void(string s) dprint				= #25;
string(float f) ftos				= #26;
string(vector v) vtos				= #27;
void() coredump					= #28;		// prints all edicts
void() traceon					= #29;		// turns statment trace on
void() traceoff					= #30;
void(entity e) eprint				= #31;		// prints an entire edict
float(float yaw, float dist) walkmove		= #32;		// returns TRUE or FALSE
float() droptofloor	                        = #34;		// TRUE if landed on floor
void(float style, string value) lightstyle	= #35;  
float(float v) rint				= #36;		// round to nearest int
float(float v) floor				= #37;		// largest integer <= v
float(float v) ceil				= #38;		// smallest integer >= v
float(entity e) checkbottom			= #40;		// true if self is on ground
float(vector v) pointcontents			= #41;		// returns a CONTENT_*
float(float f) fabs				= #43;
vector(entity e, float speed) aim		= #44;		// returns the shooting vector
float(string s) cvar				= #45;		// return cvar.value
void(string s) localcmd				= #46;		// put string into local que
entity(entity e) nextent			= #47;		// for looping through all ents
void() ChangeYaw 				= #49;		// turn towards self.ideal_yaw
vector(vector v) vectoangles			= #51;
void(float to, float f) WriteByte		= #52;
void(float to, float f) WriteChar		= #53;
void(float to, float f) WriteShort		= #54;
void(float to, float f) WriteLong		= #55;
void(float to, float f) WriteCoord		= #56;
void(float to, float f) WriteAngle		= #57;
void(float to, string s) WriteString		= #58;
void(float to, entity s) WriteEntity		= #59;
void(float step) movetogoal			= #67;
string(string s) precache_file			= #68;		// no effect except for -copy
void(entity e) makestatic			= #69;
void(string s) changelevel			= #70;
void(string var, string val) cvar_set		= #72;		// sets cvar.value
void(entity client, string s) centerprint 	= #73;		// sprint, but in middle
void(entity client, string s, string s) centerprint2 = #73;
void(entity client, string s, string s, string s) centerprint3 = #73;
void(entity client, string s, string s, string s, string s) centerprint4 = #73;
void(entity client, string s, string s, string s, string s, string s) centerprint5 = #73;
void(entity client, string s, string s, string s, string s, string s, string s) centerprint6 = #73;
void(entity client, string s, string s, string s, string s, string s, string s, string s) centerprint7 = #73;
void(vector pos, string samp, float vol, float atten) ambientsound = #74;
string(string s) precache_model2		= #75;	// registered version only
string(string s) precache_sound2		= #76;	// registered version only
string(string s) precache_file2			= #77;	// registered version only
void(entity e) setspawnparms			= #78;	// set parm1... to the

entity          damage_attacker; // set by T_Damage, DO NOT TOUCH!!
.float          t_length, t_width;
.float          pain_finished, air_finished, dmg, dmgtime;
float IT_ARMOR1 = 8192;
float IT_ARMOR2 = 16384;
float IT_ARMOR3 = 32768;

.float 		jump_flag;
.string         deathtype; // for future printing the death messages
//
// constants
//

float	FALSE					= 0;
float 	TRUE					= 1;

// for buttons
.float state;
.float height;

.float cnt; // misc flag
.string         mdl;
// for subs
.void() think1;
.vector finaldest, finalangle;
// for triggers
.float count;

// edict.flags
float	FL_FLY					= 1;
float	FL_SWIM					= 2;
float	FL_CLIENT				= 8;	// set for all client edicts
float	FL_INWATER				= 16;	// for enter / leave water splash
float	FL_MONSTER				= 32;
float	FL_GODMODE				= 64;	// player cheat
float	FL_NOTARGET				= 128;	// player cheat
float	FL_ITEM					= 256;	// extra wide size for bonus items
float	FL_ONGROUND				= 512;	// standing on something
float	FL_PARTIALGROUND		= 1024;	// not all corners are valid
float	FL_WATERJUMP			= 2048;	// player jumping out of water
float	FL_JUMPRELEASED			= 4096;	// for jump debouncing

// edict.movetype values
float	MOVETYPE_NONE			= 0;	// never moves
float   MOVETYPE_ANGLENOCLIP    = 1;
float   MOVETYPE_ANGLECLIP              = 2;
float	MOVETYPE_WALK			= 3;	// players only
float	MOVETYPE_STEP			= 4;	// discrete, not real time unless fall
float	MOVETYPE_FLY			= 5;
float	MOVETYPE_TOSS			= 6;	// gravity
float	MOVETYPE_PUSH			= 7;	// no clip to world, push and crush
float	MOVETYPE_NOCLIP			= 8;
float	MOVETYPE_FLYMISSILE		= 9;	// fly with extra size against monsters
float	MOVETYPE_BOUNCE			= 10;
float	MOVETYPE_BOUNCEMISSILE	= 11;	// bounce with extra size

// edict.solid values
float	SOLID_NOT				= 0;	// no interaction with other objects
float	SOLID_TRIGGER			= 1;	// touch on edge, but not blocking
float	SOLID_BBOX				= 2;	// touch on edge, block
float	SOLID_SLIDEBOX			= 3;	// touch on edge, but not an onground
float	SOLID_BSP				= 4;	// bsp clip, touch on edge, block

// range values
float	RANGE_MELEE				= 0;
float	RANGE_NEAR				= 1;
float	RANGE_MID				= 2;
float	RANGE_FAR				= 3;

// deadflag values

float	DEAD_NO					= 0;
float	DEAD_DYING				= 1;
float	DEAD_DEAD				= 2;
float	DEAD_RESPAWNABLE		= 3;

// takedamage values

float	DAMAGE_NO				= 0;
float	DAMAGE_YES				= 1;
float	DAMAGE_AIM				= 2;

.void()		th_stand;
.void()		th_walk;
.void()		th_run;
.void(entity attacker, float damage)		th_pain;
.void()		th_die;
.void()         th_missile;
.void()         th_melee;

// point content values

float	CONTENT_EMPTY			= -1;
float	CONTENT_SOLID			= -2;
float	CONTENT_WATER			= -3;
float	CONTENT_SLIME			= -4;
float	CONTENT_LAVA			= -5;
float   CONTENT_SKY                     = -6;

float   STATE_RAISED            = 0;
float   STATE_LOWERED           = 1;
float	STATE_UP		= 2;
float	STATE_DOWN		= 3;

vector	VEC_ORIGIN = '0 0 0';
vector	VEC_HULL_MIN = '-16 -16 -24';
vector	VEC_HULL_MAX = '16 16 32';

vector	VEC_HULL2_MIN = '-32 -32 -24';
vector	VEC_HULL2_MAX = '32 32 64';

// protocol bytes
float	SVC_BAD			= 0;
float	SVC_NOP			= 1;
float	SVC_DISCONNECT		= 2;
float	SVC_UPDATESTAT		= 3;
float	SVC_VERSION		= 4;
float	SVC_SETVIEW		= 5;
float	SVC_SOUND		= 6;
float	SVC_TIME		= 7;
float	SVC_PRINT		= 8;
float	SVC_STUFFTEXT		= 9;
float	SVC_SETANGLE		= 10;
float	SVC_SERVERINFO		= 11;
float	SVC_LIGHTSTYLE		= 12;
float	SVC_UPDATENAME		= 13;
float	SVC_UPDATEFRAGS		= 14;
float	SVC_CLIENTDATA		= 15;
float	SVC_STOPSOUND		= 16;
float	SVC_UPDATECOLORS	= 17;
float	SVC_PARTICLE		= 18;
float	SVC_DAMAGE		= 19;
float	SVC_SPAWNSTATIC		= 20;
float	SVC_SPAWNBINARY		= 21;
float	SVC_SPAWNBASELINE	= 22;
float	SVC_TEMPENTITY		= 23;
float	SVC_SETPAUSE		= 24;
float	SVC_SIGNONNUM		= 25;
float	SVC_CENTERPRINT		= 26;
float	SVC_KILLEDMONSTER	= 27;
float	SVC_FOUNDSECRET		= 28;
float	SVC_SPAWNSTATICSOUND	= 29;	// 1998-08-08 Complete SVC list by Zhenga
float	SVC_INTERMISSION	= 30;
float	SVC_FINALE		= 31;
float	SVC_CDTRACK		= 32;
float	SVC_SELLSCREEN		= 33;
float	SVC_CUTSCENE		= 34;	// 1998-08-08 Complete SVC list by Zhenga

float	TE_SPIKE		= 0;
float	TE_SUPERSPIKE	= 1;
float	TE_GUNSHOT		= 2;
float	TE_EXPLOSION	= 3;
float	TE_TAREXPLOSION	= 4;
float	TE_LIGHTNING1	= 5;
float	TE_LIGHTNING2	= 6;
float	TE_WIZSPIKE		= 7;
float	TE_KNIGHTSPIKE	= 8;
float	TE_LIGHTNING3	= 9;
float	TE_LAVASPLASH	= 10;
float	TE_TELEPORT		= 11;

// sound channels
// channel 0 never willingly overrides
// other channels (1-7) allways override a playing sound on that channel
float	CHAN_AUTO		= 0;
float	CHAN_WEAPON		= 1;
float	CHAN_VOICE		= 2;
float	CHAN_ITEM		= 3;
float	CHAN_BODY		= 4;

float	ATTN_NONE		= 0;
float	ATTN_NORM		= 1;
float	ATTN_IDLE		= 2;
float	ATTN_STATIC		= 3;

// update types

float	UPDATE_GENERAL	= 0;
float	UPDATE_STATIC	= 1;
float	UPDATE_BINARY	= 2;
float	UPDATE_TEMP		= 3;

// entity effects

float	EF_BRIGHTFIELD	= 1;
float	EF_MUZZLEFLASH 	= 2;
float	EF_BRIGHTLIGHT 	= 4;
float	EF_DIMLIGHT 	= 8;


// messages
float	MSG_BROADCAST	= 0;		        // unreliable to all
float	MSG_ONE			= 1;		// reliable to one (msg_entity)
float	MSG_ALL			= 2;		// reliable to all
float	MSG_INIT		= 3;		// write to the init string

float	AS_STRAIGHT		= 1;
float	AS_SLIDING		= 2;
float	AS_MELEE		= 3;
float	AS_MISSILE		= 4;

void() SUB_Null = {};
void() SUB_Null2 = {};
void() SUB_UseTargets;
void() SUB_CalcMoveDone;
// Quake assumes these are defined.
entity activator;
string string_null;    // null string, nothing should be held here

.string         wad, map;
.float worldtype, delay, wait, lip, light_lev, speed, style; // skill is a global, see below
.string killtarget;
.vector pos1, pos2, mangle;

void(vector o, vector d, float color, float count) particle = #48;// start a particle effect
void(string s) bprint				= #23;
void(entity client, string s) sprint		= #24;
void() SUB_Remove = {remove(self);};

//
// Shared gameplay definitions
// Every gameplay file (rules, movement, world, weapons, monsters) builds on these names,
// so they live here once instead of being redeclared per file.
//

// items bits: the engine status bar reads these exact values from .items
float	IT_SUPER_SHOTGUN		= 2;
float	IT_NAILGUN			= 4;
float	IT_SUPER_NAILGUN		= 8;
float	IT_GRENADE_LAUNCHER		= 16;
float	IT_ROCKET_LAUNCHER		= 32;
float	IT_LIGHTNING			= 64;
float	IT_EXTRA_WEAPON			= 128;
float	IT_SHELLS			= 256;
float	IT_NAILS			= 512;
float	IT_ROCKETS			= 1024;
float	IT_CELLS			= 2048;
float	IT_SUPERHEALTH			= 65536;
float	IT_KEY1				= 131072;	// silver key
float	IT_KEY2				= 262144;	// gold key
float	IT_INVISIBILITY			= 524288;
float	IT_INVULNERABILITY		= 1048576;
float	IT_SUIT				= 2097152;
float	IT_QUAD				= 4194304;

// serverflags bits, kept across level changes by the engine
float	SFL_EPISODE_1			= 1;
float	SFL_EPISODE_2			= 2;
float	SFL_EPISODE_3			= 4;
float	SFL_EPISODE_4			= 8;
float	SFL_NEW_UNIT			= 16;
float	SFL_NEW_EPISODE			= 32;
float	SFL_CROSS_TRIGGERS		= 65280;

// world.worldtype, picks key models and sounds
float	WORLDTYPE_MEDIEVAL		= 0;
float	WORLDTYPE_METAL			= 1;
float	WORLDTYPE_BASE			= 2;

// spawnflags
float	SPAWNFLAG_AMBUSH		= 1;	// monsters wait until they see the player
float	DOOR_GOLD_KEY			= 8;	// needs IT_KEY2
float	DOOR_SILVER_KEY			= 16;	// needs IT_KEY1

// shared globals
float	skill;				// copy of the skill cvar, refreshed every frame in StartFrame
float	framecount;
entity	newmis;				// last projectile spawned, so callers can adjust it
float	intermission_running;
float	intermission_exittime;
string	nextmap;
float	gameover;		// a deathmatch limit ended the game, quitting players are not announced
entity	sight_entity;			// a monster that just saw a player wakes up the others
float	sight_entity_time;
entity	bullets_hit_ent;			// Bullets_Fire damage accumulation target
float	bullets_hit_damage;

// powerups: end times, then expiry warning bookkeeping
.float	super_damage_finished, invincible_finished, invisible_finished, radsuit_finished;
.float	super_time, invincible_time, invisible_time, rad_time;
.float	super_sound, invincible_sound, invisible_sound;

// monsters
.entity	oldenemy;
.entity	movetarget;
.float	show_hostile;
.float	search_time;
.float	attack_state;
.float	lefty;
.float	axhitme;
.float	walkframe;

// items
.float	healamount, healtype;
.float	aflag;

// misc
.float	fly_sound;
.float	gravity;			// read by the engine when set, 0 means normal gravity
.vector	movement;			// player move input: x forward, y side, z up
.entity	trigger_field;
.string	noise4;
.float	distance;

//
// Shared functions, defined by the file that owns them.
// Declared here so any file may call them regardless of compile order.
//

// damage.qc
void(entity targ, entity inflictor, entity attacker, float damage) T_Damage;
void(entity targ, entity attacker) Killed;
void(entity inflictor, entity attacker, float damage, entity ignore) Damage_Radius;
float(entity targ, entity inflictor) Damage_CanReach;
void(string gibname, float dm) Gib_Throw;
void(string gibname, float dm) Gib_Head;
vector(float dm) Gib_Velocity;
void(entity targ, entity attacker) ClientObituary;
void() DecodeLevelParms;
entity() SelectSpawnPoint;
void() NextLevel;
void() execute_changelevel;
void() IntermissionThink;

// movement.qc
void() PM_PlayerSpawn;
void() PM_PlayerPreThink;

// subs.qc / triggers.qc
void(vector tdest, float tspeed, void() func) SUB_CalcMove;
void(entity ent, vector tdest, float tspeed, void() func) SUB_CalcMoveEnt;
void(vector destangle, float tspeed, void() func) SUB_CalcAngleMove;
void(float normal) SUB_AttackFinished;
void(void() thinkst) SUB_CheckRefire;
void(vector org, entity death_owner) spawn_tdeath;
void(vector org) spawn_tfog;

// weapons.qc / items.qc / powerups.qc
void(vector org, vector dir) launch_spike;
void() spike_touch;
void() superspike_touch;
void(float shotcount, vector dir, vector spread) Bullets_Fire;
void(vector p1, vector p2, entity from, float damage) LightningDamage;
void(vector org, vector vel, float damage) Blood_Spray;
void(float damage) Impact_SpawnBlood;
void() BecomeExplosion;
void() T_MissileTouch;
void() DropBackpack;
void() CheckPowerups;
float() W_BestWeapon;
void() W_Precache;
void() W_Attack;
void(float weap) W_ChangeWeapon;
void() W_SetCurrentAmmo;
void() CheckImpulses;

// ai.qc / fight.qc / monster_enforcer.qc
void() walkmonster_start;
void() flymonster_start;
void() swimmonster_start;
void() FoundTarget;
float() FindTarget;
float(entity targ) visible;
float(entity targ) infront;
float(entity targ) range;
void(entity attacker) AI_DamageReact;
void() t_movetarget;
void(vector org, vector vec) LaunchLaser;
void() ai_stand;
void(float dist) ai_walk;
void(float dist) ai_run;
void(float dist) ai_charge;
void() ai_face;
void(float dist) ai_pain;
void(float dist) ai_forward;
void() ai_melee;
// End