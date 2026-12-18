// Temporary bodies for shared functions owned by other gameplay files.
// defs.qc already declares them; without a body a call would abort the server
// (NULL function), so the world entities get minimal stand-ins until the real
// files are merged. This whole file is deleted at integration.

// monster_enforcer.qc
void(vector org, vector vec) LaunchLaser =
{
	launch_spike (org, normalize (vec));
	newmis.classname = "laser";
	newmis.velocity = normalize (vec) * 600;
	setmodel (newmis, "progs/laser.mdl");
	setsize (newmis, VEC_ORIGIN, VEC_ORIGIN);
};

// ai.qc
void() t_movetarget = {};

float(entity targ) visible =
{
	traceline (self.origin + self.view_ofs, targ.origin + targ.view_ofs, TRUE, self);
	return (trace_fraction == 1);
};
