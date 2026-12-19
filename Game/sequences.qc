// sequences.qc - Self-contained scripted_sequence implementation for Quake / LibreQuake

// --- External / Mod hook prototypes (remove if already declared earlier in progs.src) ---
void() SUB_Null;
void() SUB_UseTargets;
void(entity targ, entity inflictor, entity attacker, float damage) T_Damage;

// --- Standalone entity fields ---
.entity script_owner;
.entity script_actor;
.float  script_state;
.float  script_saved_takedamage;
.void() script_saved_th_stand;
.void() script_saved_th_walk;
.void() script_saved_th_run;
.void(entity attacker, float damage) script_saved_th_pain;
.float  script_sound_played;
.float  script_action_fired;
.float  script_post_end_time;
.float  script_muzzle_clear_time;

// --- Map / sequence key-value fields ---
.string m_iszEntity;
.float  m_fMoveTo;
.string m_iszNextScript;

.string seq_sound;
.float  seq_sound_frame;

.string seq_action;        // "hitscan", "ai_missile", or "release_combat"
.float  seq_action_frame;  // offset from seq_play_start
.string seq_target;        // targetname or "player" to aim at
.float  seq_damage;        // defaults to 12 if <= 0
.float  seq_spread;        // XY aim jitter in units (e.g. 16)

.float  seq_idle_start;
.float  seq_idle_end;
.float  seq_idle_fps;

.float  seq_play_start;
.float  seq_play_end;
.float  seq_play_fps;

.float  seq_post_start;
.float  seq_post_end;
.float  seq_post_fps;
.float  seq_post_time;

.float  seq_has_idle;
.float  seq_has_play;
.float  seq_has_post;

// --- Sequence states ---
float SS_IDLE   = 1;
float SS_MOVETO = 2;
float SS_PLAY   = 3;
float SS_POST   = 4;

// --- Constants / fallbacks (match your defs.qc if already defined) ---
float SEQ_DAMAGE_NO      = 0;
float SEQ_CHAN_VOICE     = 2;
float SEQ_CHAN_WEAPON    = 1;
float SEQ_ATTN_NORM      = 1;
float SEQ_EF_MUZZLEFLASH = 2;
float SEQ_SVC_TEMPENTITY = 23;
float SEQ_TE_GUNSHOT     = 2;
float SEQ_TE_BLOOD       = 12;

void(entity attacker, float damage) Seq_NullPain = {};

// Resolve aim target: seq_target (targetname), "player", or straight ahead from actor angles
vector(entity actor, entity ctrl) Seq_ResolveAimPoint =
{
    local entity targ;
    local vector fwd;

    if (ctrl.seq_target != "")
    {
        if (ctrl.seq_target == "player")
            targ = find(world, classname, "player");
        else
            targ = find(world, targetname, ctrl.seq_target);

        if (targ)
            return targ.origin + '0 0 16';
    }

    makevectors(actor.angles);
    fwd = v_forward;
    return (actor.origin + '0 0 16') + fwd * 1024;
};

// Cleanly restore actor back to normal Quake AI
void(entity actor) Seq_ReleaseActor =
{
    if (!actor || !actor.script_owner) return;

    actor.effects = actor.effects - (actor.effects & SEQ_EF_MUZZLEFLASH);
    actor.script_owner = world;
    actor.script_state = 0;
    actor.script_post_end_time = 0;
    actor.script_muzzle_clear_time = 0;

    if (actor.health > 0)
    {
        actor.takedamage = actor.script_saved_takedamage;
        actor.th_stand   = actor.script_saved_th_stand;
        actor.th_walk    = actor.script_saved_th_walk;
        actor.th_run     = actor.script_saved_th_run;
        actor.th_pain    = actor.script_saved_th_pain;
        actor.think      = actor.th_stand;
        actor.nextthink  = time + 0.1;
    }
};

// Self-contained real shot: muzzle flash, sound, traceline, impact particles, damage
void(entity actor, entity ctrl) Seq_FireHitscan =
{
    local vector start, aim_pt, dir, spread_vec;
    local float  dmg, spread;

    aim_pt = Seq_ResolveAimPoint(actor, ctrl);

    // Face the target for the shot
    dir = aim_pt - actor.origin;
    dir_z = 0;
    if (vlen(dir) > 1)
        actor.angles_y = vectoyaw(dir);

    spread = (ctrl.seq_spread > 0) ? ctrl.seq_spread : 12;
    spread_vec_x = (random() - 0.5) * 2 * spread;
    spread_vec_y = (random() - 0.5) * 2 * spread;
    spread_vec_z = (random() - 0.5) * spread;
    aim_pt = aim_pt + spread_vec;

    makevectors(actor.angles);
    start = actor.origin + v_forward * 24 + '0 0 16';
    dir = normalize(aim_pt - start);

    traceline(start, start + dir * 2048, FALSE, actor);

    // Muzzle flash + gunfire audio
    actor.effects = actor.effects | SEQ_EF_MUZZLEFLASH;
    actor.script_muzzle_clear_time = time + 0.08;
    sound(actor, SEQ_CHAN_WEAPON, "weapons/guncock.wav", 1, SEQ_ATTN_NORM);

    // Impact effect & damage
    dmg = (ctrl.seq_damage > 0) ? ctrl.seq_damage : 12;
    if (trace_fraction < 1.0)
    {
        WriteByte(MSG_BROADCAST, SEQ_SVC_TEMPENTITY);
        if (trace_ent && trace_ent.takedamage)
        {
            WriteByte(MSG_BROADCAST, SEQ_TE_BLOOD);
            WriteCoord(MSG_BROADCAST, trace_endpos_x);
            WriteCoord(MSG_BROADCAST, trace_endpos_y);
            WriteCoord(MSG_BROADCAST, trace_endpos_z);
            T_Damage(trace_ent, actor, actor, dmg);
        }
        else
        {
            WriteByte(MSG_BROADCAST, SEQ_TE_GUNSHOT);
            WriteCoord(MSG_BROADCAST, trace_endpos_x);
            WriteCoord(MSG_BROADCAST, trace_endpos_y);
            WriteCoord(MSG_BROADCAST, trace_endpos_z);
        }
    }
};

void(entity actor, entity ctrl) Seq_RunAction =
{
    local entity targ;

    if (ctrl.seq_action == "" || ctrl.seq_action == "none")
        return;

    if (ctrl.seq_action == "hitscan" || ctrl.seq_action == "fire_rifle")
    {
        Seq_FireHitscan(actor, ctrl);
        return;
    }

    if (ctrl.seq_action == "ai_missile")
    {
        if (ctrl.seq_target == "player")
            targ = find(world, classname, "player");
        else if (ctrl.seq_target != "")
            targ = find(world, targetname, ctrl.seq_target);
        else
            targ = find(world, classname, "player");

        if (targ && actor.th_missile)
        {
            actor.enemy = targ;
            actor.th_missile();
            actor.enemy = world;
        }
        return;
    }

    if (ctrl.seq_action == "release_combat")
    {
        if (ctrl.seq_target == "player")
            targ = find(world, classname, "player");
        else if (ctrl.seq_target != "")
            targ = find(world, targetname, ctrl.seq_target);
        else
            targ = find(world, classname, "player");

        Seq_ReleaseActor(actor);
        if (targ && actor.health > 0)
        {
            actor.enemy = targ;
            actor.think = actor.th_run;
            actor.nextthink = time + 0.05;
        }
    }
};

// Helper: advance actor animation frame within [start..end]
float(entity actor, float f_start, float f_end, float fps, float loop) Seq_AdvanceFrame =
{
    local float dir;
    if (f_start < 0) return TRUE;

    dir = 1;
    if (f_end < f_start) dir = -1;

    actor.frame = actor.frame + dir;

    if ((dir == 1 && actor.frame > f_end) || (dir == -1 && actor.frame < f_end))
    {
        if (loop)
        {
            actor.frame = f_start;
            return FALSE;
        }
        actor.frame = f_end;
        return TRUE;
    }
    return FALSE;
};

void(entity ctrl) Seq_TriggerNext =
{
    local entity next_ent, oself, actor;

    actor = ctrl.script_actor;

    oself = self;
    self = ctrl;
    SUB_UseTargets();
    self = oself;

    if (ctrl.m_iszNextScript != "")
    {
        next_ent = find(world, targetname, ctrl.m_iszNextScript);
        if (next_ent && next_ent.classname == "scripted_sequence")
        {
            oself = self;
            self = next_ent;
            activator = actor;
            self.use();
            self = oself;
        }
    }
};

void() Seq_ActorThink =
{
    local entity ctrl;
    local vector delta;
    local float  dist, move_spd, step_time, done;
    local float  play_start, play_end, post_start;

    ctrl = self.script_owner;
    if (!ctrl || self.health <= 0)
    {
        Seq_ReleaseActor(self);
        return;
    }

    // Clear previous tick's muzzle flash cleanly
    if (self.script_muzzle_clear_time > 0 && time >= self.script_muzzle_clear_time)
    {
        self.effects = self.effects - (self.effects & SEQ_EF_MUZZLEFLASH);
        self.script_muzzle_clear_time = 0;
    }

    // Suppress normal AI while controlled
    self.enemy = world;
    self.goalentity = world;
    self.th_stand = SUB_Null;
    self.th_walk = SUB_Null;
    self.th_run = SUB_Null;
    self.th_pain = Seq_NullPain;

    play_start = ctrl.seq_has_play ? ctrl.seq_play_start : -1;
    play_end   = ctrl.seq_has_play ? ctrl.seq_play_end   : -1;
    post_start = ctrl.seq_has_post ? ctrl.seq_post_start : -1;

    if (self.script_state == SS_IDLE)
    {
        step_time = (ctrl.seq_idle_fps > 0) ? (1 / ctrl.seq_idle_fps) : 0.1;
        if (ctrl.seq_has_idle)
            Seq_AdvanceFrame(self, ctrl.seq_idle_start, ctrl.seq_idle_end, ctrl.seq_idle_fps, TRUE);
        self.nextthink = time + step_time;
        return;
    }

    if (self.script_state == SS_MOVETO)
    {
        delta = ctrl.origin - self.origin;
        delta_z = 0;
        dist = vlen(delta);

        if (ctrl.m_fMoveTo == 4 || dist < 16 || ctrl.m_fMoveTo == 0)
        {
            if (ctrl.m_fMoveTo == 4)
                setorigin(self, ctrl.origin);

            self.angles_y = ctrl.angles_y;
            self.script_state = SS_PLAY;
            self.script_sound_played = FALSE;
            self.script_action_fired = FALSE;
            self.frame = (play_start >= 0) ? play_start : self.frame;
            self.nextthink = time + 0.05;
            return;
        }

        self.ideal_yaw = vectoyaw(delta);
        ChangeYaw();
        move_spd = (ctrl.m_fMoveTo == 2) ? 18 : 8;
        walkmove(self.ideal_yaw, move_spd);
        self.nextthink = time + 0.1;
        return;
    }

    if (self.script_state == SS_PLAY)
    {
        step_time = (ctrl.seq_play_fps > 0) ? (1 / ctrl.seq_play_fps) : 0.1;

        if (!self.script_sound_played && ctrl.seq_sound != "" && play_start >= 0)
        {
            if (self.frame >= (play_start + ctrl.seq_sound_frame))
            {
                sound(self, SEQ_CHAN_VOICE, ctrl.seq_sound, 1, SEQ_ATTN_NORM);
                self.script_sound_played = TRUE;
            }
        }

        if (!self.script_action_fired && ctrl.seq_action != "" && play_start >= 0)
        {
            if (self.frame >= (play_start + ctrl.seq_action_frame))
            {
                Seq_RunAction(self, ctrl);
                self.script_action_fired = TRUE;
                if (!self.script_owner) // released to combat mid-sequence
                    return;
            }
        }

        done = Seq_AdvanceFrame(self, play_start, play_end, ctrl.seq_play_fps, FALSE);
        if (done)
        {
            if (post_start >= 0)
            {
                self.takedamage = self.script_saved_takedamage;
                self.script_state = SS_POST;
                self.frame = post_start;
                self.script_post_end_time = (ctrl.seq_post_time > 0) ? (time + ctrl.seq_post_time) : 0;
                self.nextthink = time + step_time;
            }
            else
            {
                Seq_ReleaseActor(self);
                Seq_TriggerNext(ctrl);
            }
            return;
        }

        self.nextthink = time + step_time;
        return;
    }

    if (self.script_state == SS_POST)
    {
        step_time = (ctrl.seq_post_fps > 0) ? (1 / ctrl.seq_post_fps) : 0.1;
        Seq_AdvanceFrame(self, post_start, ctrl.seq_post_end, ctrl.seq_post_fps, TRUE);

        if (self.script_post_end_time > 0 && time >= self.script_post_end_time)
        {
            Seq_ReleaseActor(self);
            Seq_TriggerNext(ctrl);
            return;
        }

        self.nextthink = time + step_time;
    }
};

void() scripted_sequence_use =
{
    local entity actor;

    actor = find(world, targetname, self.m_iszEntity);
    if (!actor)
        actor = find(world, classname, self.m_iszEntity);

    if (!actor || actor.health <= 0)
        return;

    if (!actor.script_owner)
    {
        actor.script_saved_takedamage = actor.takedamage;
        actor.script_saved_th_stand   = actor.th_stand;
        actor.script_saved_th_walk    = actor.th_walk;
        actor.script_saved_th_run     = actor.th_run;
        actor.script_saved_th_pain    = actor.th_pain;
    }

    if (self.spawnflags & 8)
        actor.takedamage = SEQ_DAMAGE_NO;

    actor.enemy        = world;
    actor.goalentity   = world;
    actor.th_stand     = SUB_Null;
    actor.th_walk      = SUB_Null;
    actor.th_run       = SUB_Null;
    actor.th_pain      = Seq_NullPain;

    actor.script_owner             = self;
    actor.script_sound_played      = FALSE;
    actor.script_action_fired      = FALSE;
    actor.script_post_end_time     = 0;
    actor.script_muzzle_clear_time = 0;
    self.script_actor              = actor;

    actor.script_state = SS_MOVETO;
    actor.think        = Seq_ActorThink;
    actor.nextthink    = time + 0.05;
};

void() scripted_sequence =
{
    self.seq_has_idle = (self.seq_idle_start >= 0 && self.seq_idle_end >= 0);
    self.seq_has_play = (self.seq_play_start >= 0 && self.seq_play_end >= 0);
    self.seq_has_post = (self.seq_post_start >= 0 && self.seq_post_end >= 0);

    self.use = scripted_sequence_use;

    if (self.spawnflags & 4)
    {
        self.think = scripted_sequence_use;
        self.nextthink = time + 0.2;
    }
};