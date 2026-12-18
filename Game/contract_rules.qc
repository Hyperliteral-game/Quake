// Temporary bodies for functions owned by other gameplay files.
// They only let this branch compile and run on its own; the file is deleted when the
// owning files are merged, and their real bodies take over.

// movement.qc
void() PM_PlayerSpawn = {};
void() PM_PlayerPreThink = {};

// powerups.qc
void() CheckPowerups = {};

// weapons.qc
void() W_Precache = {};

// subs.qc: moves another entity with the normal mover
void(entity ent, vector tdest, float tspeed, void() func) SUB_CalcMoveEnt =
{
	local entity oself;

	oself = self;
	self = ent;
	SUB_CalcMove (tdest, tspeed, func);
	self = oself;
};
