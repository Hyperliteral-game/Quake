// Temporary bodies for functions owned by other gameplay files.
// They only let this branch compile and run on its own; the file is deleted when the
// owning files are merged, and their real bodies take over.

// powerups.qc
void() CheckPowerups = {};

// weapons.qc
void() W_Precache = {};
