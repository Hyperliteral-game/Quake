/*
Copyright (C) 1996-2001 Id Software, Inc.
Copyright (C) 2002-2009 John Fitzgibbons and others
Copyright (C) 2010-2014 QuakeSpasm developers

This program is free software; you can redistribute it and/or
modify it under the terms of the GNU General Public License
as published by the Free Software Foundation; either version 2
of the License, or (at your option) any later version.

This program is distributed in the hope that it will be useful,
but WITHOUT ANY WARRANTY; without even the implied warranty of
MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.

See the GNU General Public License for more details.

You should have received a copy of the GNU General Public License
along with this program; if not, write to the Free Software
Foundation, Inc., 59 Temple Place - Suite 330, Boston, MA  02111-1307, USA.

*/

#include "quakedef.h"
#include "load.h"
#include "skin.h"

/*
=================================================================
MD5 Models, for compat with the rerelease and NOT doom3.
=================================================================
md5mesh:
MD5Version 10
commandline ""
numJoints N
numMeshes N
joints {
	"name" ParentIdx ( Pos_X Y Z ) ( Quat_X Y Z )
}
mesh {
	shader "name"	//file-relative path, with _%02d_%02d postfixed for skin/framegroup support. unlike doom3.
	numverts N
	vert # ( S T ) FirstWeight count
	numtris N
	tri # A B C
	numweights N
	weight # JointIdx Scale ( X Y Z )
}

md5anim:
MD5Version 10
commandline ""
numFrames N
numJoints N
frameRate FPS
numAnimatedComponents N	//joints*6ish
hierachy {
	"name" ParentIdx Flags DataStart
}
bounds {
	( X Y Z ) ( X Y Z )
}
baseframe {
	( pos_X Y Z ) ( quad_X Y Z )
}
frame # {
	RAW ...
}

We'll unpack the animation to separate framegroups (one-pose per, for consistency with most q1 models).

Besides <model>.md5anim, <model>_anim1.md5anim, <model>_anim2.md5anim... are loaded in that order
until one is missing, their frames following the previous ones: .frame is the absolute frame across
all of them ("developer 1" lists where each one starts). A mesh without any animation shows its
bind pose as frame 0, so a .md5mesh can be used on its own as a static model.
*/

/*
================
MD5_ParseCheck
================
*/
static qboolean MD5_ParseCheck (const char *s, const void **buffer)
{
	if (strcmp (com_token, s))
		return false;
	*buffer = COM_Parse (*buffer);
	return true;
}

/*
================
MD5_ParseUInt
================
*/
static size_t MD5_ParseUInt (const void **buffer)
{
	size_t i = strtoull (com_token, NULL, 0);
	*buffer = COM_Parse (*buffer);
	return i;
}

/*
================
MD5_ParseSInt
================
*/
static long MD5_ParseSInt (const void **buffer)
{
	long i = strtol (com_token, NULL, 0);
	*buffer = COM_Parse (*buffer);
	return i;
}

/*
================
MD5_ParseFloat
================
*/
static double MD5_ParseFloat (const void **buffer)
{
	double i = strtod (com_token, NULL);
	*buffer = COM_Parse (*buffer);
	return i;
}

static size_t MD5_CountAnimatedComponents (unsigned int flags)
{
	size_t count = 0;
	for (unsigned int bit = 1; bit <= 32; bit <<= 1)
		if (flags & bit)
			count++;
	return count;
}

#define MD5ERROR(...)              \
	do                             \
	{                              \
		Con_Warning (__VA_ARGS__); \
		goto error;                \
	} while (0)

#define MD5EXPECT(s)                                                                                     \
	do                                                                                                   \
	{                                                                                                    \
		if (strcmp (com_token, s))                                                                       \
			MD5ERROR ("Mod_LoadMD5MeshModel(%s): expected \"%s\", found \"%s\"\n", fname, s, com_token); \
		buffer = COM_Parse (buffer);                                                                     \
	} while (0)
#define MD5UINT()	MD5_ParseUInt (&buffer)
#define MD5SINT()	MD5_ParseSInt (&buffer)
#define MD5FLOAT()	MD5_ParseFloat (&buffer)
#define MD5CHECK(s) MD5_ParseCheck (s, &buffer)
#define MD5IGNORE() buffer = COM_Parse (buffer)

/*
================
md5vertinfo_s
================
*/
typedef struct md5vertinfo_s
{
	size_t		 firstweight;
	unsigned int count;
	float		 st[2];
} md5vertinfo_t;

/*
================
md5weightinfo_s
================
*/
typedef struct md5weightinfo_s
{
	size_t joint_index;
	vec4_t pos;
} md5weightinfo_t;

/*
================
jointinfo_s
================
*/
typedef struct jointinfo_s
{
	ssize_t		parent; //-1 for a root joint
	ssize_t		poseparent;
	char		name[32];
	jointpose_t inverse;
} jointinfo_t;

typedef struct md5animjoint_s
{
	unsigned int flags, offset;
	ssize_t		 parent;
	ssize_t		 mesh_index;
	vec3_t		 basepos;
	vec4_t		 basequat;
} md5animjoint_t;

static qboolean MD5_ResolveMappedMeshParent (
	jointinfo_t *joints, size_t numjoints, const ssize_t *mesh_to_anim, ssize_t *mapped_mesh_parent, byte *mapped_mesh_parent_state, size_t mesh_index)
{
	ssize_t parent;

	if (mapped_mesh_parent_state[mesh_index] == 2)
		return true;
	if (mapped_mesh_parent_state[mesh_index] == 1)
		return false;

	mapped_mesh_parent_state[mesh_index] = 1;
	parent = joints[mesh_index].parent;
	if (parent < 0)
		mapped_mesh_parent[mesh_index] = -1;
	else if ((size_t)parent >= numjoints)
		return false;
	else if (mesh_to_anim[parent] >= 0)
		mapped_mesh_parent[mesh_index] = parent;
	else
	{
		if (!MD5_ResolveMappedMeshParent (joints, numjoints, mesh_to_anim, mapped_mesh_parent, mapped_mesh_parent_state, (size_t)parent))
			return false;
		mapped_mesh_parent[mesh_index] = mapped_mesh_parent[parent];
	}

	mapped_mesh_parent_state[mesh_index] = 2;
	return true;
}

/*
================
Matrix3x4_RM_Transform4
================
*/
static void Matrix3x4_RM_Transform4 (const float *matrix, const float *vector, float *product)
{
	product[0] = matrix[0] * vector[0] + matrix[1] * vector[1] + matrix[2] * vector[2] + matrix[3] * vector[3];
	product[1] = matrix[4] * vector[0] + matrix[5] * vector[1] + matrix[6] * vector[2] + matrix[7] * vector[3];
	product[2] = matrix[8] * vector[0] + matrix[9] * vector[1] + matrix[10] * vector[2] + matrix[11] * vector[3];
}

/*
================
GenMatrixPosQuat4Scale
================
*/
static void GenMatrixPosQuat4Scale (const vec3_t pos, const vec4_t quat, const vec3_t scale, float result[12])
{
	const float x2 = quat[0] + quat[0];
	const float y2 = quat[1] + quat[1];
	const float z2 = quat[2] + quat[2];

	const float xx = quat[0] * x2;
	const float xy = quat[0] * y2;
	const float xz = quat[0] * z2;
	const float yy = quat[1] * y2;
	const float yz = quat[1] * z2;
	const float zz = quat[2] * z2;
	const float xw = quat[3] * x2;
	const float yw = quat[3] * y2;
	const float zw = quat[3] * z2;

	result[0 * 4 + 0] = scale[0] * (1.0f - (yy + zz));
	result[1 * 4 + 0] = scale[0] * (xy + zw);
	result[2 * 4 + 0] = scale[0] * (xz - yw);

	result[0 * 4 + 1] = scale[1] * (xy - zw);
	result[1 * 4 + 1] = scale[1] * (1.0f - (xx + zz));
	result[2 * 4 + 1] = scale[1] * (yz + xw);

	result[0 * 4 + 2] = scale[2] * (xz + yw);
	result[1 * 4 + 2] = scale[2] * (yz - xw);
	result[2 * 4 + 2] = scale[2] * (1.0f - (xx + yy));

	result[0 * 4 + 3] = pos[0];
	result[1 * 4 + 3] = pos[1];
	result[2 * 4 + 3] = pos[2];
}

/*
================
Matrix3x4_Invert_Simple
================
*/
static void Matrix3x4_Invert_Simple (const float *in1, float *out)
{
	// we only support uniform scaling, so assume the first row is enough
	// (note the lack of sqrt here, because we're trying to undo the scaling,
	// this means multiplying by the inverse scale twice - squaring it, which
	// makes the sqrt a waste of time)
	const double scale = 1.0 / ((double)in1[0] * (double)in1[0] + (double)in1[1] * (double)in1[1] + (double)in1[2] * (double)in1[2]);

	// invert the rotation by transposing and multiplying by the squared
	// reciprocal of the input matrix scale as described above
	double temp[12];
	temp[0] = in1[0] * scale;
	temp[1] = in1[4] * scale;
	temp[2] = in1[8] * scale;
	temp[4] = in1[1] * scale;
	temp[5] = in1[5] * scale;
	temp[6] = in1[9] * scale;
	temp[8] = in1[2] * scale;
	temp[9] = in1[6] * scale;
	temp[10] = in1[10] * scale;

	// invert the translate
	temp[3] = -(in1[3] * temp[0] + in1[7] * temp[1] + in1[11] * temp[2]);
	temp[7] = -(in1[3] * temp[4] + in1[7] * temp[5] + in1[11] * temp[6]);
	temp[11] = -(in1[3] * temp[8] + in1[7] * temp[9] + in1[11] * temp[10]);

	for (int i = 0; i < 12; ++i)
		out[i] = (float)temp[i];
}

/*
================
Matrix3x4_Invert_General

Full inverse, for bind poses that may carry a non-uniform scale (IQM joints have a scale per axis,
which Matrix3x4_Invert_Simple does not handle). Returns false for a degenerate matrix.
The determinant is compared with the product of the row lengths, the largest it can be, so the
test does not depend on the scale: a rig built at 0.0001 units is as valid as one at 100.
================
*/
static qboolean Matrix3x4_Invert_General (const float *in1, float *out)
{
	const double a = in1[0], b = in1[1], c = in1[2];
	const double d = in1[4], e = in1[5], f = in1[6];
	const double g = in1[8], h = in1[9], i = in1[10];
	const double det = a * (e * i - f * h) - b * (d * i - f * g) + c * (d * h - e * g);
	const double row_lengths = sqrt ((a * a + b * b + c * c) * (d * d + e * e + f * f) * (g * g + h * h + i * i));
	if (!isfinite (det) || !isfinite (row_lengths) || !(fabs (det) > 1e-6 * row_lengths))
		return false;

	const double inv_det = 1.0 / det;
	double		 temp[12];
	temp[0] = (e * i - f * h) * inv_det;
	temp[1] = (c * h - b * i) * inv_det;
	temp[2] = (b * f - c * e) * inv_det;
	temp[4] = (f * g - d * i) * inv_det;
	temp[5] = (a * i - c * g) * inv_det;
	temp[6] = (c * d - a * f) * inv_det;
	temp[8] = (d * h - e * g) * inv_det;
	temp[9] = (b * g - a * h) * inv_det;
	temp[10] = (a * e - b * d) * inv_det;

	temp[3] = -(in1[3] * temp[0] + in1[7] * temp[1] + in1[11] * temp[2]);
	temp[7] = -(in1[3] * temp[4] + in1[7] * temp[5] + in1[11] * temp[6]);
	temp[11] = -(in1[3] * temp[8] + in1[7] * temp[9] + in1[11] * temp[10]);

	for (int k = 0; k < 12; ++k)
		out[k] = (float)temp[k];
	return true;
}

/*
=================================================================
Shared skeletal model code

MD5 and IQM end up in the same data: one aliashdr_t per mesh, chained by nextsurface, md5vert_t or
md5vert8_t vertices holding each influence's joint-local position premultiplied by its weight, and
a joints buffer with one absolute matrix per joint and frame followed by the inverse bind pose.
Both formats are stored in mod->extradata[PV_MD5] and draw through the same pipelines.
=================================================================
*/

/*
================
Skel_StoreVertexInfluences

Writes the influences of one vertex in the layout the skeletal shaders read. Influences beyond
the stored count may have been dropped, so the weights are normalized again; the joint-local
positions are premultiplied by their weight and scale with them. Returns the weight sum before
normalization.
================
*/
static float Skel_StoreVertexInfluences (
	byte *vertex, poseverttype_t poseverttype, float weights[NUM_JOINT_INFLUENCES_8_WEIGHT], const size_t joint_indices[NUM_JOINT_INFLUENCES_8_WEIGHT],
	vec4_t joint_positions[NUM_JOINT_INFLUENCES_8_WEIGHT])
{
	const int	stored_influences = (poseverttype == PV_MD5_8) ? NUM_JOINT_INFLUENCES_8_WEIGHT : NUM_JOINT_INFLUENCES_4_WEIGHT;
	md5vert_t  *vert = (md5vert_t *)vertex;
	md5vert8_t *vert8 = (md5vert8_t *)vertex;
	float		weight_sum = 0;

	for (int k = 0; k < stored_influences; ++k)
		weight_sum += weights[k];
	if (weight_sum > 0)
	{
		const float scale = 1 / weight_sum;
		for (int k = 0; k < stored_influences; ++k)
		{
			weights[k] *= scale;
			for (int c = 0; c < 4; ++c)
				joint_positions[k][c] *= scale;
		}
	}
	else // something bad...
	{
		weights[0] = 1;
		for (int k = 1; k < stored_influences; ++k)
			weights[k] = 0;
		joint_positions[0][3] = 1;
	}

	for (int j = 0; j < stored_influences; ++j)
	{
		if (poseverttype == PV_MD5_8)
		{
			vert8->joint_weights[j] = (byte)(CLAMP (0.0f, weights[j], 1.0f) * 255.0f);
			vert8->joint_indices[j] = joint_indices[j];
			vert8->joint_position_x[j] = joint_positions[j][0];
			vert8->joint_position_y[j] = joint_positions[j][1];
			vert8->joint_position_z[j] = joint_positions[j][2];
		}
		else
		{
			vert->joint_weights[j] = (byte)(CLAMP (0.0f, weights[j], 1.0f) * 255.0f);
			vert->joint_indices[j] = joint_indices[j];
			vert->joint_position_x[j] = joint_positions[j][0];
			vert->joint_position_y[j] = joint_positions[j][1];
			vert->joint_position_z[j] = joint_positions[j][2];
		}
	}
	return weight_sum;
}

/*
================
MD5_BakeInfluences
================
*/
static qboolean MD5_BakeInfluences (
	const char *fname, jointpose_t *outposes, byte *vertexes, poseverttype_t poseverttype, struct md5vertinfo_s *vinfo, struct md5weightinfo_s *weight,
	size_t numverts, size_t numweights)
{
	struct md5weightinfo_s *w;
	vec3_t					pos;
	float					scale;
	unsigned int			maxinfluences = 0;
	float					scaleimprecision = 1;
	const size_t			vertex_size = (poseverttype == PV_MD5_8) ? sizeof (md5vert8_t) : sizeof (md5vert_t);

	for (size_t v = 0; v < numverts; v++, vinfo++)
	{
		byte	  *vertex = vertexes + v * vertex_size;
		md5vert_t *vert = (md5vert_t *)vertex;
		float	   weights[NUM_JOINT_INFLUENCES_8_WEIGHT] = {0.0f};
		size_t		joint_indices[NUM_JOINT_INFLUENCES_8_WEIGHT] = {0};
		vec4_t		joint_positions[NUM_JOINT_INFLUENCES_8_WEIGHT] = {{0.0f}};

		memset (vertex, 0, vertex_size);
		vert->st[0] = vinfo->st[0];
		vert->st[1] = vinfo->st[1];

		if (vinfo->firstweight + vinfo->count > numweights)
		{
			Con_Warning ("%s: weight index out of bounds\n", fname);
			return false;
		}
		if (maxinfluences < vinfo->count)
			maxinfluences = vinfo->count;
		w = weight + vinfo->firstweight;
		for (unsigned int i = 0; i < vinfo->count; i++, w++)
		{
			Matrix3x4_RM_Transform4 (outposes[w->joint_index].mat, w->pos, pos);
			VectorAdd (vert->xyz, pos, vert->xyz);

			if (i < NUM_JOINT_INFLUENCES_4_WEIGHT)
			{
				weights[i] = w->pos[3];
				joint_indices[i] = w->joint_index;
				Vector4Copy (w->pos, joint_positions[i]);
			}
			else if (i < NUM_JOINT_INFLUENCES_8_WEIGHT)
			{
				weights[i] = w->pos[3];
				joint_indices[i] = w->joint_index;
				Vector4Copy (w->pos, joint_positions[i]);
			}
			else
			{
				// obnoxious code to find the lowest of the current possible joint indexes.
				float  lowval = weights[0];
				size_t lowidx = 0;
				for (size_t k = 1; k < NUM_JOINT_INFLUENCES_8_WEIGHT; ++k)
				{
					if (weights[k] < lowval)
					{
						lowval = weights[k];
						lowidx = k;
					}
				}
				if (weights[lowidx] < w->pos[3])
				{ // found a lower/unset weight, replace it.
					weights[lowidx] = w->pos[3];
					joint_indices[lowidx] = w->joint_index;
					Vector4Copy (w->pos, joint_positions[lowidx]);
				}
			}
		}

		// normalize in case we dropped some weights.
		scale = Skel_StoreVertexInfluences (vertex, poseverttype, weights, joint_indices, joint_positions);
		if (scaleimprecision < scale)
			scaleimprecision = scale;
	}
	if (maxinfluences > NUM_JOINT_INFLUENCES_8_WEIGHT)
		Con_DWarning ("%s uses up to %u influences per vertex (weakest: %g)\n", fname, maxinfluences, scaleimprecision);
	return true;
}

/*
================
MD5_ComputeNormals
================
*/
static void MD5_ComputeNormals (byte *vertexes, size_t vertex_size, size_t numverts, unsigned short *indexes, size_t numindexes)
{
	hash_map_t *pos_to_normal_map = HashMap_Create (vec3_t, vec3_t, &HashVec3, NULL);
	HashMap_Reserve (pos_to_normal_map, numverts);

	for (size_t v = 0; v < numverts; v++)
	{
		md5vert_t *vert = (md5vert_t *)(vertexes + v * vertex_size);
		vert->norm[0] = vert->norm[1] = vert->norm[2] = 0;
	}
	for (size_t t = 0; t < numindexes; t += 3)
	{
		md5vert_t *verts[3] = {
			(md5vert_t *)(vertexes + indexes[t + 0] * vertex_size), (md5vert_t *)(vertexes + indexes[t + 1] * vertex_size),
			(md5vert_t *)(vertexes + indexes[t + 2] * vertex_size)};

		vec3_t d1, d2;
		VectorSubtract (verts[2]->xyz, verts[0]->xyz, d1);
		VectorSubtract (verts[1]->xyz, verts[0]->xyz, d2);
		VectorNormalize (d1);
		VectorNormalize (d2);

		vec3_t norm;
		CrossProduct (d1, d2, norm);
		VectorNormalize (norm);

		const float angle = acos (DotProduct (d1, d2));
		VectorScale (norm, angle, norm);

		vec3_t *found_normal;
		for (int i = 0; i < 3; ++i)
		{
			if ((found_normal = HashMap_Lookup (vec3_t, pos_to_normal_map, &verts[i]->xyz)))
				VectorAdd (norm, *found_normal, *found_normal);
			else
				HashMap_Insert (pos_to_normal_map, &verts[i]->xyz, &norm);
		}
	}

	const uint32_t map_size = HashMap_Size (pos_to_normal_map);
	for (uint32_t i = 0; i < map_size; ++i)
	{
		vec3_t *norm = HashMap_GetValue (vec3_t, pos_to_normal_map, i);
		VectorNormalize (*norm);
	}

	for (size_t v = 0; v < numverts; v++)
	{
		md5vert_t *vert = (md5vert_t *)(vertexes + v * vertex_size);
		vec3_t	  *norm = HashMap_Lookup (vec3_t, pos_to_normal_map, &vert->xyz);
		if (norm)
			VectorCopy (*norm, vert->norm);
	}

	HashMap_Destroy (pos_to_normal_map);
}

/*
================
MD5_HackyModelFlags
================
*/
static unsigned int MD5_HackyModelFlags (const char *name)
{
	unsigned int ret = 0;
	char		 oldmodel[MAX_QPATH];
	mdl_t		*f;
	COM_StripExtension (name, oldmodel, sizeof (oldmodel));
	COM_AddExtension (oldmodel, ".mdl", sizeof (oldmodel));

	qfilesize_t size;
	f = (mdl_t *)COM_LoadFileWithSize (oldmodel, NULL, &size);
	if (f)
	{
		if (size >= (qfilesize_t)sizeof (*f) && LittleLong (f->ident) == IDPOLYHEADER && LittleLong (f->version) == ALIAS_VERSION)
			ret = f->flags;
		Mem_Free (f);
	}
	return ret;
}

/*
================
Skel_PlainSkinName

Material names used as they are, for exporters that do not follow the _00_00 skin convention.
Only one skin and framegroup.
================
*/
static void Skel_PlainSkinName (
	qmodel_t *mod, aliashdr_t *surf, all_surfaces_def_t *surf_defs, int surf_index, size_t numsurfaces, int skin_index, int framegroup_index,
	const char *basename, char output_name[MAX_QPATH])
{
	output_name[0] = 0;
	if (skin_index == 0 && framegroup_index == 0)
		COM_StripExtension (basename, output_name, MAX_QPATH);
}

/*
================
Skel_ModelFolderSkinName

Material name next to the model: exporters usually write the bare texture name, while the model
sits in models/ or progs/ with its textures.
================
*/
static void Skel_ModelFolderSkinName (
	qmodel_t *mod, aliashdr_t *surf, all_surfaces_def_t *surf_defs, int surf_index, size_t numsurfaces, int skin_index, int framegroup_index,
	const char *basename, char output_name[MAX_QPATH])
{
	char  folder[MAX_QPATH];
	char  material[MAX_QPATH];
	char *slash;

	output_name[0] = 0;
	if (skin_index != 0 || framegroup_index != 0)
		return;
	q_strlcpy (folder, mod->name, sizeof (folder));
	slash = strrchr (folder, '/');
	if (!slash)
		return; // model at the root: the plain name was already tried
	*slash = 0;
	COM_StripExtension (basename, material, sizeof (material));
	q_snprintf (output_name, MAX_QPATH, "%s/%s", folder, material);
}

/*
================
Skel_LoadSurfaceSkins

The rerelease convention first ("<material>_00_00", several skins and framegroups), then the
material name as it is, then the material next to the model. Each name is also looked up under
progs/ and textures/ by Mod_LoadMDXSkinTask.
================
*/
static int Skel_LoadSurfaceSkins (qmodel_t *mod, aliashdr_t *surf, int surf_index, size_t numsurfaces, const char *material)
{
	size_t numskins = Mod_LoadMDXSkinsByIndex (mod, surf, NULL, surf_index, numsurfaces, MAX_SKINS, material, Mod_MD5SkinName);
	if (numskins == 0 && material[0])
		numskins = Mod_LoadMDXSkinsByIndex (mod, surf, NULL, surf_index, numsurfaces, 1, material, Skel_PlainSkinName);
	if (numskins == 0 && material[0])
		numskins = Mod_LoadMDXSkinsByIndex (mod, surf, NULL, surf_index, numsurfaces, 1, material, Skel_ModelFolderSkinName);
	return (int)numskins;
}

/*
================
skelframeinfo_s
================
*/
typedef struct skelframeinfo_s
{
	float interval;
	char  name[16];
} skelframeinfo_t;

/*
================
Skel_DescribeFrames

framerate 0 keeps the 0.1 second interval MD5 always had (frameduration() reports it). So does a
rate whose interval would be infinite or zero (a denormal or infinite rate written by an exporter),
as QC scheduling nextthink from it would stall or run every frame.
================
*/
static void Skel_DescribeFrames (skelframeinfo_t *frames, size_t numframes, float framerate, const char *name)
{
	float interval = 0.1f;
	if (framerate > 0 && isfinite (framerate))
	{
		const float rate_interval = 1.0f / framerate;
		if (isfinite (rate_interval) && rate_interval > 0)
			interval = rate_interval;
	}
	for (size_t i = 0; i < numframes; i++)
	{
		frames[i].interval = interval;
		q_strlcpy (frames[i].name, name, sizeof (frames[i].name));
	}
}

/*
================
Skel_SetupSurfaceFrames

One pose per frame: the frame index is the joints block the shader reads.
================
*/
static void Skel_SetupSurfaceFrames (aliashdr_t *surf, const skelframeinfo_t *frames, size_t numframes)
{
	for (size_t j = 0; j < numframes; j++)
	{
		surf->frames[j].firstpose = j;
		surf->frames[j].numposes = 1;
		surf->frames[j].interval = frames[j].interval;
		q_strlcpy (surf->frames[j].name, frames[j].name, sizeof (surf->frames[j].name));
	}
	surf->numframes = numframes;
	// skeletal meshes have a single vertex pose: the animation is in the joints
	surf->numposes = 1;
	for (size_t j = 0; j < 3; j++)
	{
		surf->scale_origin[j] = 0;
		surf->scale[j] = 1.0;
	}
}

/*
================
skelbounds_s
================
*/
typedef struct skelbounds_s
{
	float radius_sq;
	float yawradius_sq;
} skelbounds_t;

static void Skel_BeginBounds (qmodel_t *mod, skelbounds_t *bounds)
{
	for (size_t j = 0; j < 3; j++)
	{
		mod->mins[j] = mod->ymins[j] = mod->rmins[j] = FLT_MAX;
		mod->maxs[j] = mod->ymaxs[j] = mod->rmaxs[j] = -FLT_MAX;
	}
	bounds->radius_sq = 0;
	bounds->yawradius_sq = 0;
}

static void Skel_AddBoundsPoint (qmodel_t *mod, skelbounds_t *bounds, const float *xyz)
{
	float dist;
	for (size_t k = 0; k < 3; k++)
	{
		mod->mins[k] = q_min (mod->mins[k], xyz[k]);
		mod->maxs[k] = q_max (mod->maxs[k], xyz[k]);
	}
	dist = xyz[0] * xyz[0] + xyz[1] * xyz[1];
	if (bounds->yawradius_sq < dist)
		bounds->yawradius_sq = dist;
	dist += xyz[2] * xyz[2];
	if (bounds->radius_sq < dist)
		bounds->radius_sq = dist;
}

/*
================
Skel_FinishModel
================
*/
static void Skel_FinishModel (qmodel_t *mod, aliashdr_t *outhdr, const skelbounds_t *bounds)
{
	// the MD5 format does not have its own modelflags, yet we still need to know about trails and rotating etc
	mod->flags = MD5_HackyModelFlags (mod->name);

	mod->synctype = ST_FRAMETIME; // keep MD5 animations synced to when .frame is changed. framegroups are otherwise not very useful.
	mod->type = mod_alias;
	mod->extradata[PV_MD5] = (byte *)outhdr;
	// a .mdl being replaced sets its own count afterwards; a model loaded by its own path needs it
	// for viewframe and frame clamping
	mod->numframes = outhdr->numframes;

	const float radius = sqrtf (bounds->radius_sq);
	mod->rmins[0] = mod->rmins[1] = mod->rmins[2] = -radius;
	mod->rmaxs[0] = mod->rmaxs[1] = mod->rmaxs[2] = radius;

	const float yawradius = sqrtf (bounds->yawradius_sq);
	mod->ymins[0] = mod->ymins[1] = -yawradius;
	mod->ymaxs[0] = mod->ymaxs[1] = yawradius;
	mod->ymins[2] = mod->mins[2];
	mod->ymaxs[2] = mod->maxs[2];
}

/*
================
Skel_FreeSurfaces

Releases a partly built model, so a rejected file leaves nothing behind. That includes the skins
of the surfaces loaded before the failure: they belong to the model, which stays registered, so
they would otherwise only go when the model is cleared, and each new attempt would load them again.
================
*/
static void Skel_FreeSurfaceTexture (struct gltexture_s *(*textures)[MAX_FRAMEGROUPS], int skin_index, int framegroup_index)
{
	struct gltexture_s *texture = textures[skin_index][framegroup_index];
	if (!texture)
		return;
	// Mod_LoadMDXSkinsByIndex fills the missing framegroups of a skin with its other textures
	for (int earlier = 0; earlier < framegroup_index; earlier++)
		if (textures[skin_index][earlier] == texture)
			return;
	TexMgr_FreeTexture (texture);
}

static void Skel_FreeSurfaces (aliashdr_t *outhdr, size_t nummeshes, size_t hdrsize)
{
	if (!outhdr)
		return;
	for (size_t surface_index = 0; surface_index < nummeshes; surface_index++)
	{
		aliashdr_t *hdr = (aliashdr_t *)((byte *)outhdr + surface_index * hdrsize);
		for (int skin_index = 0; skin_index < MAX_SKINS; skin_index++)
		{
			SAFE_FREE (hdr->texels[skin_index]);
			for (int framegroup_index = 0; framegroup_index < MAX_FRAMEGROUPS; framegroup_index++)
			{
				Skel_FreeSurfaceTexture (hdr->gltextures, skin_index, framegroup_index);
				Skel_FreeSurfaceTexture (hdr->fbtextures, skin_index, framegroup_index);
			}
		}
	}
	GLMesh_DeleteMeshBuffers (outhdr);
	Mem_Free (outhdr);
}

/*
================
Skel_UploadSurface

The joints are the same for every surface of a model, and their buffer holds every frame of every
joint: the first surface uploads it and the others use the same buffer and descriptor set, so a
model split into many meshes does not keep one copy per mesh. Shared surfaces have no joints
allocation, which tells GLMesh_DeleteMeshBuffers they do not own the buffer.
================
*/
static void Skel_UploadSurface (
	qmodel_t *mod, aliashdr_t *outhdr, aliashdr_t *surf, unsigned short *indexes, byte *vertexes, jointpose_t *joints, unsigned short *skeleton_indexes,
	int num_skeleton_indexes)
{
	if (surf == outhdr)
	{
		GLMesh_UploadBuffers (mod, surf, indexes, vertexes, NULL, joints, skeleton_indexes, num_skeleton_indexes);
		return;
	}
	GLMesh_UploadBuffers (mod, surf, indexes, vertexes, NULL, NULL, NULL, 0);
	surf->joints_buffer = outhdr->joints_buffer;
	surf->joints_buffer_address = outhdr->joints_buffer_address;
	surf->joints_set = outhdr->joints_set;
	surf->joints_allocation = NULL;
}

/*
================
Skel_ReportAnimation
================
*/
static void Skel_ReportAnimation (const char *fname, const char *name, size_t first_frame, size_t numframes, float framerate, qboolean loop)
{
	Con_DPrintf (
		"%s: animation \"%s\" is .frame %u to %u, %g fps%s\n", fname, name, (unsigned int)first_frame, (unsigned int)(first_frame + numframes - 1), framerate,
		loop ? ", looping" : "");
}

/*
================
md5animctx_s
================
*/
typedef struct md5animctx_s
{
	void		*animfile;
	const void	*buffer;
	char		 fname[MAX_QPATH];
	size_t		 numposes;
	size_t		 numjoints;
	float		 framerate;
	jointpose_t *posedata;
} md5animctx_t;

/*
================
MD5Anim_Begin
This is split into two because aliashdr_t has silly trailing framegroup info.
================
*/
static qboolean MD5Anim_Begin (md5animctx_t *ctx, const char *fname, const char *suffix)
{
	// Load an md5anim into it, if we can.
	COM_StripExtension (fname, ctx->fname, sizeof (ctx->fname));
	q_strlcat (ctx->fname, suffix, sizeof (ctx->fname));
	COM_AddExtension (ctx->fname, ".md5anim", sizeof (ctx->fname));
	fname = ctx->fname;
	ctx->animfile = COM_LoadFile (fname, NULL);
	ctx->numposes = 0;

	if (ctx->animfile)
	{
		const void *buffer = COM_Parse (ctx->animfile);
		MD5EXPECT ("MD5Version");
		MD5EXPECT ("10");
		if (MD5CHECK ("commandline"))
			buffer = COM_Parse (buffer);
		MD5EXPECT ("numFrames");
		ctx->numposes = MD5UINT ();
		MD5EXPECT ("numJoints");
		ctx->numjoints = MD5UINT ();
		MD5EXPECT ("frameRate");
		ctx->framerate = (float)strtod (com_token, NULL); // only reported: .frame drives the animation

		if (ctx->numposes <= 0)
			MD5ERROR ("%s has no poses\n", fname);
		// checked before the poses are allocated: a corrupt count must not ask for gigabytes
		if (ctx->numposes > MAXALIASFRAMES)
			MD5ERROR ("%s has %u frames (%d supported)\n", fname, (unsigned int)q_min (ctx->numposes, (size_t)UINT_MAX), MAXALIASFRAMES);

		ctx->buffer = buffer;
	}
	return true;

error:
	SAFE_FREE (ctx->animfile);
	ctx->buffer = NULL;
	ctx->numposes = 0;
	ctx->numjoints = 0;
	return false;
}

/*
================
MD5Anim_Load
================
*/
static qboolean MD5Anim_Load (md5animctx_t *ctx, jointinfo_t *joints, jointpose_t *joint_poses, size_t numjoints)
{
	const char	*fname = ctx->fname;
	size_t		 rawcount;
	float		*r;
	jointpose_t *outposes = NULL;
	const void	*buffer = COM_Parse (ctx->buffer);
	size_t		 animjoints = ctx->numjoints;
	size_t		 j;
	TEMP_ALLOC_DECL (md5animjoint_t, ab);
	TEMP_ALLOC_DECL (ssize_t, mesh_to_anim);
	TEMP_ALLOC_DECL (ssize_t, mapped_mesh_parent);
	TEMP_ALLOC_DECL (byte, mapped_mesh_parent_state);
	TEMP_ALLOC_DECL (jointpose_t, bindposes);
	TEMP_ALLOC_DECL (float, raw);

	if (!buffer)
	{
		SAFE_FREE (ctx->animfile);
		return true;
	}

	MD5EXPECT ("numAnimatedComponents");
	rawcount = MD5UINT ();

	TEMP_ALLOC_ASSIGN_ZEROED (raw, rawcount + 6);
	TEMP_ALLOC_ASSIGN_ZEROED (ab, animjoints);
	TEMP_ALLOC_ASSIGN (mesh_to_anim, numjoints);
	TEMP_ALLOC_ASSIGN (mapped_mesh_parent, numjoints);
	TEMP_ALLOC_ASSIGN_ZEROED (mapped_mesh_parent_state, numjoints);
	TEMP_ALLOC_ASSIGN (bindposes, numjoints);

	for (j = 0; j < numjoints; j++)
	{
		mesh_to_anim[j] = -1;
		joints[j].poseparent = joints[j].parent;
	}

	for (j = 0; j < numjoints; j++)
	{
		if (joints[j].parent < 0)
			memcpy (bindposes[j].mat, joint_poses[j].mat, sizeof (bindposes[j].mat));
		else
			R_ConcatTransforms ((void *)joints[joints[j].parent].inverse.mat, (void *)joint_poses[j].mat, (void *)bindposes[j].mat);
	}

	ctx->posedata = outposes = Mem_Alloc (sizeof (*outposes) * numjoints * ctx->numposes);
	for (j = 0; j < ctx->numposes; j++)
		memcpy (outposes + j * numjoints, bindposes, sizeof (*bindposes) * numjoints);

	MD5EXPECT ("hierarchy");
	MD5EXPECT ("{");
	for (j = 0; j < animjoints; j++)
	{
		char		anim_name[sizeof (joints[0].name)];
		ssize_t		mesh_index = -1;
		const char *name = com_token;

		q_strlcpy (anim_name, name, sizeof (anim_name));
		buffer = COM_Parse (buffer);
		ab[j].parent = MD5SINT ();
		if (ab[j].parent < -1 || ab[j].parent >= (ssize_t)j)
			MD5ERROR ("%s: joint has bad parent order\n", fname);
		// new info
		ab[j].flags = MD5UINT ();
		if (ab[j].flags & ~63)
			MD5ERROR ("%s: joint has unsupported flags\n", fname);
		ab[j].offset = MD5UINT ();
		if (ab[j].offset + MD5_CountAnimatedComponents (ab[j].flags) > rawcount)
			MD5ERROR ("%s: joint has bad offset\n", fname);
		ab[j].mesh_index = -1;

		for (size_t k = 0; k < numjoints; k++)
		{
			if (!strcmp (joints[k].name, anim_name))
			{
				mesh_index = (ssize_t)k;
				break;
			}
		}

		if (mesh_index < 0)
			continue;
		if (mesh_to_anim[mesh_index] >= 0)
			MD5ERROR ("%s: duplicate joint \"%s\"\n", fname, anim_name);

		ab[j].mesh_index = mesh_index;
		mesh_to_anim[mesh_index] = (ssize_t)j;
	}
	MD5EXPECT ("}");

	for (j = 0; j < numjoints; j++)
	{
		if (!MD5_ResolveMappedMeshParent (joints, numjoints, mesh_to_anim, mapped_mesh_parent, mapped_mesh_parent_state, j))
			MD5ERROR ("%s: joint \"%s\" has bad parent chain\n", fname, joints[j].name);
	}

	for (j = 0; j < animjoints; j++)
	{
		ssize_t mesh_index = ab[j].mesh_index;
		ssize_t mesh_parent, anim_parent;

		if (mesh_index < 0)
			continue;

		mesh_parent = mapped_mesh_parent[mesh_index];
		if (ab[j].parent >= 0)
		{
			anim_parent = ab[ab[j].parent].mesh_index;
			if (anim_parent < 0)
				MD5ERROR ("%s: joint \"%s\" has unmapped parent\n", fname, joints[mesh_index].name);
		}
		else
			anim_parent = -1;
		if (mesh_parent != anim_parent)
			MD5ERROR ("%s: joint \"%s\" has wrong parent\n", fname, joints[mesh_index].name);
		joints[mesh_index].poseparent = anim_parent;
	}

	MD5EXPECT ("bounds");
	MD5EXPECT ("{");
	while (MD5CHECK ("("))
	{
		MD5IGNORE ();
		MD5IGNORE ();
		MD5IGNORE ();
		MD5EXPECT (")");

		MD5EXPECT ("(");
		MD5IGNORE ();
		MD5IGNORE ();
		MD5IGNORE ();
		MD5EXPECT (")");
	}
	MD5EXPECT ("}");

	MD5EXPECT ("baseframe");
	MD5EXPECT ("{");
	for (j = 0; j < animjoints; j++)
	{
		MD5EXPECT ("(");
		ab[j].basepos[0] = MD5FLOAT ();
		ab[j].basepos[1] = MD5FLOAT ();
		ab[j].basepos[2] = MD5FLOAT ();
		MD5EXPECT (")");

		MD5EXPECT ("(");
		ab[j].basequat[0] = MD5FLOAT ();
		ab[j].basequat[1] = MD5FLOAT ();
		ab[j].basequat[2] = MD5FLOAT ();
		ab[j].basequat[3] = 1 - DotProduct (ab[j].basequat, ab[j].basequat);
		if (ab[j].basequat[3] < 0)
			ab[j].basequat[3] = 0;
		ab[j].basequat[3] = -sqrtf (ab[j].basequat[3]);
		MD5EXPECT (")");
	}
	MD5EXPECT ("}");

	while (MD5CHECK ("frame"))
	{
		size_t idx = MD5UINT ();
		if (idx >= ctx->numposes)
			MD5ERROR ("%s: invalid pose index\n", fname);
		MD5EXPECT ("{");
		for (j = 0; j < rawcount; j++)
			raw[j] = MD5FLOAT ();
		MD5EXPECT ("}");

		// okay, we have our raw info, unpack the actual joint info.
		for (j = 0; j < animjoints; j++)
		{
			vec3_t		  pos;
			static vec3_t scale = {1, 1, 1};
			vec4_t		  quat;
			ssize_t		  mesh_index = ab[j].mesh_index;

			if (mesh_index < 0)
				continue;
			VectorCopy (ab[j].basepos, pos);
			Vector4Copy (ab[j].basequat, quat);
			r = raw + ab[j].offset;
			if (ab[j].flags & 1)
				pos[0] = *r++;
			if (ab[j].flags & 2)
				pos[1] = *r++;
			if (ab[j].flags & 4)
				pos[2] = *r++;

			if (ab[j].flags & 8)
				quat[0] = *r++;
			if (ab[j].flags & 16)
				quat[1] = *r++;
			if (ab[j].flags & 32)
				quat[2] = *r++;

			quat[3] = 1 - DotProduct (quat, quat);
			if (quat[3] < 0)
				quat[3] = 0; // we have no imagination.
			quat[3] = -sqrtf (quat[3]);

			GenMatrixPosQuat4Scale (pos, quat, scale, outposes[idx * numjoints + mesh_index].mat);
		}
	}
	TEMP_FREE (raw);
	TEMP_FREE (ab);
	TEMP_FREE (mesh_to_anim);
	TEMP_FREE (mapped_mesh_parent);
	TEMP_FREE (mapped_mesh_parent_state);
	TEMP_FREE (bindposes);
	SAFE_FREE (ctx->animfile);
	ctx->numjoints = numjoints;
	return true;

error:
	TEMP_FREE (raw);
	TEMP_FREE (ab);
	TEMP_FREE (mesh_to_anim);
	TEMP_FREE (mapped_mesh_parent);
	TEMP_FREE (mapped_mesh_parent_state);
	TEMP_FREE (bindposes);
	SAFE_FREE (ctx->posedata);
	SAFE_FREE (ctx->animfile);
	return false;
}

// enough for a model's main animation and the numbered ones that follow it
#define MD5_MAX_ANIMS 32

static qboolean Mod_LoadMD5MeshModelData (qmodel_t *mod, const void *buffer, size_t numjoints, size_t nummeshes)
{
	const char *fname = mod->name;

	aliashdr_t *outhdr = NULL, *surf;
	size_t		hdrsize = 0;

	md5animctx_t anims[MD5_MAX_ANIMS];
	size_t		 numanims = 0;
	size_t		 numanimframes = 0;
	size_t		 numframes;
	skelbounds_t bounds;
	TEMP_ALLOC_DECL (md5vertinfo_t, vinfo);
	TEMP_ALLOC_DECL (byte, poutvertexes);
	TEMP_ALLOC_DECL (unsigned short, poutindexes);
	TEMP_ALLOC_DECL (unsigned short, skeleton_indexes);
	TEMP_ALLOC_DECL (md5weightinfo_t, weight);
	TEMP_ALLOC_DECL (skelframeinfo_t, frameinfos);

	memset (anims, 0, sizeof (anims));
	if (!MD5Anim_Begin (&anims[0], fname, ""))
		return false;
	numanims = 1;
	// the numbered animations follow the main one; a broken one ends the list (it was reported)
	while (numanims < MD5_MAX_ANIMS)
	{
		char suffix[16];
		q_snprintf (suffix, sizeof (suffix), "_anim%u", (unsigned int)numanims);
		if (!MD5Anim_Begin (&anims[numanims], fname, suffix) || !anims[numanims].animfile)
			break;
		numanims++;
	}
	for (size_t a = 0; a < numanims; a++)
	{
		// all the animations share one frame table, with the same limit as any alias model
		if (numanimframes + anims[a].numposes > MAXALIASFRAMES)
		{
			Con_Warning (
				"%s: more than %d frames in all, it and the animations after it are left out\n", anims[a].fname, MAXALIASFRAMES);
			for (size_t dropped = a; dropped < numanims; dropped++)
				SAFE_FREE (anims[dropped].animfile);
			numanims = a;
			break;
		}
		numanimframes += anims[a].numposes;
	}
	// a mesh without animation still gets one frame: its bind pose
	numframes = numanimframes ? numanimframes : 1;
	buffer = COM_Parse (buffer);

	hdrsize = sizeof (*outhdr) - sizeof (outhdr->frames);
	hdrsize += sizeof (outhdr->frames) * numframes;

	// alloc all aliashdr_t and their chained nextsurface, a.k.a nummeshes, in one array
	// all aliashdr_t are zero-initialized by Mem_Alloc
	outhdr = (aliashdr_t *)Mem_Alloc (hdrsize * nummeshes);

	TEMP_ALLOC_ZEROED (jointinfo_t, joint_infos, numjoints);
	TEMP_ALLOC_ZEROED (jointpose_t, joint_poses, numjoints);
	// the animation poses, then one block with the inverse bind pose (see MD5_SkinFrames)
	TEMP_ALLOC_ZEROED (jointpose_t, skinning_joints, numjoints * (numframes + 1));
	TEMP_ALLOC_ZEROED (jointpose_t, concat_joints, numjoints);
	TEMP_ALLOC_ASSIGN_ZEROED (frameinfos, numframes);

	Skel_BeginBounds (mod, &bounds);

	// 1. Load joints
	MD5EXPECT ("{");
	for (size_t j = 0; j < numjoints; j++)
	{
		vec3_t		  pos;
		static vec3_t scale = {1, 1, 1};
		vec4_t		  quat;
		q_strlcpy (joint_infos[j].name, com_token, sizeof (joint_infos[j].name));
		buffer = COM_Parse (buffer);
		joint_infos[j].parent = MD5SINT ();
		if (joint_infos[j].parent < -1 || joint_infos[j].parent >= (ssize_t)numjoints)
			MD5ERROR ("%s: joint index out of bounds\n", fname);
		joint_infos[j].poseparent = joint_infos[j].parent;
		MD5EXPECT ("(");
		pos[0] = MD5FLOAT ();
		pos[1] = MD5FLOAT ();
		pos[2] = MD5FLOAT ();
		MD5EXPECT (")");
		MD5EXPECT ("(");
		quat[0] = MD5FLOAT ();
		quat[1] = MD5FLOAT ();
		quat[2] = MD5FLOAT ();
		quat[3] = 1 - DotProduct (quat, quat);
		if (quat[3] < 0)
			quat[3] = 0; // we have no imagination.
		quat[3] = -sqrtf (quat[3]);
		MD5EXPECT (")");

		GenMatrixPosQuat4Scale (pos, quat, scale, joint_poses[j].mat);
		Matrix3x4_Invert_Simple (joint_poses[j].mat, joint_infos[j].inverse.mat); // absolute, so we can just invert now.
	}

	if (strcmp (com_token, "}"))
		MD5ERROR ("Mod_LoadMD5MeshModel(%s): expected \"%s\", found \"%s\"\n", fname, "}", com_token);

	// 2. Load each animation and compute its absolute joints, one block per frame:
	size_t first_frame = 0;
	for (size_t a = 0; a < numanims; a++)
	{
		md5animctx_t *anim = &anims[a];
		const size_t  anim_frames = anim->numposes;
		char		  anim_name[sizeof (frameinfos[0].name)];

		if (!anim_frames)
			continue;
		if (!MD5Anim_Load (anim, joint_infos, joint_poses, numjoints))
		{
			if (a == 0)
				goto error; // the main animation must be valid, as it always had to
			Con_Warning ("%s: frames %u to %u show the bind pose\n", anim->fname, (unsigned int)first_frame, (unsigned int)(first_frame + anim_frames - 1));
			for (size_t pose_index = 0; pose_index < anim_frames; ++pose_index)
				memcpy (skinning_joints + (first_frame + pose_index) * numjoints, joint_poses, sizeof (jointpose_t) * numjoints);
		}
		else
		{
			for (size_t pose_index = 0; pose_index < anim_frames; ++pose_index)
			{
				const jointpose_t *in_pose = anim->posedata + (pose_index * numjoints);
				jointpose_t		  *out_pose = skinning_joints + ((first_frame + pose_index) * numjoints);
				for (size_t joint_index = 0; joint_index < numjoints; ++joint_index)
				{
					ssize_t poseparent = joint_infos[joint_index].poseparent;

					if (poseparent >= (ssize_t)joint_index)
						MD5ERROR ("%s: joint has bad pose parent order\n", fname);
					// concat it onto the parent (relative->abs)
					if (poseparent < 0)
						memcpy (concat_joints[joint_index].mat, in_pose[joint_index].mat, sizeof (jointpose_t));
					else
						R_ConcatTransforms (
							(void *)concat_joints[poseparent].mat, (void *)in_pose[joint_index].mat, (void *)concat_joints[joint_index].mat);
					memcpy (out_pose[joint_index].mat, concat_joints[joint_index].mat, sizeof (jointpose_t));
				}
			}
			SAFE_FREE (anim->posedata);
		}
		COM_FileBase (anim->fname, anim_name, sizeof (anim_name));
		Skel_DescribeFrames (frameinfos + first_frame, anim_frames, 0, anim_name);
		Skel_ReportAnimation (fname, anim_name, first_frame, anim_frames, anim->framerate, false);
		first_frame += anim_frames;
	}
	if (numanimframes == 0)
	{
		// the mesh joints are absolute already
		memcpy (skinning_joints, joint_poses, sizeof (jointpose_t) * numjoints);
		Skel_DescribeFrames (frameinfos, 1, 0, "bindpose");
	}
	buffer = COM_Parse (buffer);

	int num_skeleton_indexes = 0;
	if (numjoints > (size_t)UINT16_MAX + 1)
		MD5ERROR ("%s has too many joints for skeleton debug\n", fname);
	for (size_t j = 0; j < numjoints; j++)
		if (joint_infos[j].parent >= 0)
			num_skeleton_indexes += 2;
	TEMP_ALLOC_ASSIGN_COND (skeleton_indexes, num_skeleton_indexes, num_skeleton_indexes > 0);
	for (size_t j = 0, out_index = 0; j < numjoints; j++)
	{
		if (joint_infos[j].parent < 0)
			continue;
		skeleton_indexes[out_index++] = (unsigned short)joint_infos[j].parent;
		skeleton_indexes[out_index++] = (unsigned short)j;
	}

	// The weights' positions are joint-local and the poses absolute (bind space -> model space),
	// but MD5_ComputeNormals makes the normals from the bind pose mesh, in model space: the
	// shader takes them into each joint's space with the inverse bind pose before the pose turns
	// them back. Without it a normal is turned by the joint's whole bind orientation and points
	// anywhere, which shows as wrongly lit limbs and bodies.
	for (size_t joint_index = 0; joint_index < numjoints; ++joint_index)
		memcpy (skinning_joints[numframes * numjoints + joint_index].mat, joint_infos[joint_index].inverse.mat, sizeof (jointpose_t));

	// 3. each mesh has its own aliashdr_t : load vertices, triangles, textures...etc. and upload to GPU each surface:

	for (int m = 0; m < nummeshes; m++)
	{
		MD5EXPECT ("mesh");
		MD5EXPECT ("{");

		// go to the  surf, a.k.a mesh, chaining the next nextsurface
		surf = (aliashdr_t *)((byte *)outhdr + m * hdrsize);
		if (m + 1 < nummeshes)
			surf->nextsurface = (aliashdr_t *)((byte *)outhdr + (m + 1) * hdrsize);
		else
			surf->nextsurface = NULL;

		surf->numjoints = numjoints;
		Skel_SetupSurfaceFrames (surf, frameinfos, numframes);

		//"shader" is the texture of the surf
		MD5EXPECT ("shader");
		char shader_name[MAX_QPATH];
		q_strlcpy (shader_name, (const char *)com_token, sizeof (shader_name));

		buffer = COM_Parse (buffer);
		MD5EXPECT ("numverts");
		surf->numverts_vbo = surf->numverts = MD5UINT ();

		TEMP_ALLOC_ASSIGN_ZEROED (vinfo, surf->numverts);
		unsigned int max_mesh_influences = 0;

		while (MD5CHECK ("vert"))
		{
			size_t idx = MD5UINT ();
			if (idx >= (size_t)surf->numverts)
				MD5ERROR ("%s: vertex index out of bounds\n", fname);
			MD5EXPECT ("(");
			vinfo[idx].st[0] = MD5FLOAT ();
			vinfo[idx].st[1] = MD5FLOAT ();
			MD5EXPECT (")");
			vinfo[idx].firstweight = MD5UINT ();
			vinfo[idx].count = MD5UINT ();
			max_mesh_influences = q_max (max_mesh_influences, vinfo[idx].count);
		}

		surf->poseverttype = (max_mesh_influences > NUM_JOINT_INFLUENCES_4_WEIGHT) ? PV_MD5_8 : PV_MD5;
		const size_t md5_vertex_size = (surf->poseverttype == PV_MD5_8) ? sizeof (md5vert8_t) : sizeof (md5vert_t);
		TEMP_ALLOC_ASSIGN_ZEROED (poutvertexes, surf->numverts * md5_vertex_size);

		// MD5 violation: the skin is a single material. adding prefixes/postfixes here is the wrong thing to do.
		// but we do so anyway, because rerelease compat. The plain shader name is only a fallback.
		surf->numskins = Skel_LoadSurfaceSkins (mod, surf, m, nummeshes, shader_name);

		if (surf->numskins == 0)
			Con_Warning ("MD5: %s, no skins found for surf '%s' (%d)\n", fname, shader_name, m);

		MD5EXPECT ("numtris");
		surf->numtris = MD5UINT ();
		surf->numindexes = surf->numtris * 3;
		TEMP_ALLOC_ASSIGN_ZEROED (poutindexes, surf->numindexes);

		while (MD5CHECK ("tri"))
		{
			size_t idx = MD5UINT ();
			if (idx >= (size_t)surf->numtris)
				MD5ERROR ("%s: triangle index out of bounds\n", fname);
			idx *= 3;
			for (size_t j = 0; j < 3; j++)
			{
				size_t t = MD5UINT ();
				if (t >= (size_t)surf->numverts)
					MD5ERROR ("%s: vertex index out of bounds\n", fname);
				poutindexes[idx + j] = t;
			}
		}

		// md5 is a gpu-unfriendly interchange format. :(
		MD5EXPECT ("numweights");
		size_t numweights = MD5UINT ();
		TEMP_ALLOC_ASSIGN_ZEROED (weight, numweights);

		while (MD5CHECK ("weight"))
		{
			size_t idx = MD5UINT ();
			if (idx >= numweights)
				MD5ERROR ("%s: weight index out of bounds\n", fname);

			weight[idx].joint_index = MD5UINT ();
			if (weight[idx].joint_index >= numjoints)
				MD5ERROR ("%s: joint index out of bounds\n", fname);
			weight[idx].pos[3] = MD5FLOAT ();
			MD5EXPECT ("(");
			weight[idx].pos[0] = MD5FLOAT () * weight[idx].pos[3];
			weight[idx].pos[1] = MD5FLOAT () * weight[idx].pos[3];
			weight[idx].pos[2] = MD5FLOAT () * weight[idx].pos[3];
			MD5EXPECT (")");
		}

		MD5EXPECT ("}");

		// so make it gpu-friendly.
		if (!MD5_BakeInfluences (fname, joint_poses, poutvertexes, surf->poseverttype, vinfo, weight, surf->numverts, numweights))
			goto error;
		// and now make up the normals that the format lacks. we'll still probably have issues from seams, but then so did qme, so at least its faithful...
		// :P
		MD5_ComputeNormals (poutvertexes, md5_vertex_size, surf->numverts, poutindexes, surf->numindexes);

		for (size_t j = 0; j < (size_t)surf->numverts; j++)
			Skel_AddBoundsPoint (mod, &bounds, ((md5vert_t *)(poutvertexes + j * md5_vertex_size))->xyz);

		TEMP_FREE (weight);
		TEMP_FREE (vinfo);

		// Upload to GPU that surface/mesh m:
		Skel_UploadSurface (mod, outhdr, surf, poutindexes, (byte *)poutvertexes, skinning_joints, skeleton_indexes, num_skeleton_indexes);

		TEMP_FREE (poutvertexes);
		TEMP_FREE (poutindexes);

	} // end foreach mesh

	Skel_FinishModel (mod, outhdr, &bounds);

	for (size_t a = 0; a < numanims; a++)
	{
		SAFE_FREE (anims[a].animfile);
		SAFE_FREE (anims[a].posedata);
	}
	TEMP_FREE (frameinfos);
	TEMP_FREE (concat_joints);
	TEMP_FREE (skinning_joints);
	TEMP_FREE (skeleton_indexes);

	TEMP_FREE (joint_poses);
	TEMP_FREE (joint_infos);

	return true;

error:
	// Recoverable replacement-model failures fall back to the MDL, so release
	// any partial MD5 state that Sys_Error used to abandon by terminating.
	TEMP_FREE (weight);
	TEMP_FREE (vinfo);
	TEMP_FREE (poutvertexes);
	TEMP_FREE (poutindexes);
	TEMP_FREE (skeleton_indexes);
	TEMP_FREE (frameinfos);
	for (size_t a = 0; a < numanims; a++)
	{
		SAFE_FREE (anims[a].animfile);
		SAFE_FREE (anims[a].posedata);
	}
	Skel_FreeSurfaces (outhdr, nummeshes, hdrsize);
	TEMP_FREE (concat_joints);
	TEMP_FREE (skinning_joints);
	TEMP_FREE (joint_poses);
	TEMP_FREE (joint_infos);
	return false;
}

qboolean Mod_LoadMD5MeshModel (qmodel_t *mod, const void *buffer)
{
	const char *fname = mod->name;
	size_t		numjoints;
	size_t		nummeshes;

	buffer = COM_Parse (buffer);

	MD5EXPECT ("MD5Version");
	MD5EXPECT (MD5_VERSION);
	if (MD5CHECK ("commandline"))
		buffer = COM_Parse (buffer);
	MD5EXPECT ("numJoints");
	numjoints = MD5UINT ();
	MD5EXPECT ("numMeshes");
	nummeshes = MD5UINT ();

	if (numjoints <= 0)
		MD5ERROR ("%s has no joints\n", mod->name);
	if (nummeshes <= 0)
		MD5ERROR ("%s has no meshes\n", mod->name);

	if (strcmp (com_token, "joints"))
		MD5ERROR ("Mod_LoadMD5MeshModel(%s): expected \"%s\", found \"%s\"\n", fname, "joints", com_token);

	return Mod_LoadMD5MeshModelData (mod, buffer, numjoints, nummeshes);

error:
	return false;
}

/*
=================================================================
IQM Models (Inter-Quake Model, version 2)
=================================================================
Binary and little-endian, read after the public IQM format description (iqm.txt and iqm.h of the
IQM SDK). The file becomes the same skeletal data as MD5, so both formats share the vertex layout,
the joints buffers, the shaders and the skinning compute path:

- each IQM mesh is one surface; its material names the skin: "<material>_00_00" first (the MD5
  convention, allowing several skins and framegroups), then "<material>", then "<material>" in
  the model's folder. Each name is also tried under progs/ and textures/, with any supported image
  extension, and with _glow / _luma fullbright layers, as for MD5.
- joints and poses are expanded into one absolute matrix per joint and frame; each vertex keeps its
  bind-pose position in the space of every joint influencing it, like MD5 weights.
- frames: .frame is the absolute frame index across all animations, in file order (an animation
  "walk" whose first frame is 10 and that has 8 frames is .frame 10 to 17). "developer 1" lists
  each animation with its frames, framerate and loop flag when the model loads. QC steps the frames
  and the renderer interpolates between them like for MD5 and MDL.
- a file without animations shows its bind pose as frame 0; a file without joints is a static mesh
  attached to a single root joint.
- bounds: the per-frame bounds of the file when it has them, otherwise the bind-pose vertices.
*/

#define IQM_MAGIC		"INTERQUAKEMODEL" // 16 bytes with the terminating zero
#define IQM_VERSION		2
#define IQM_HEADER_SIZE 124

// sanity limits, checked before any offset is used so the range checks cannot overflow
#define IQM_MAX_MESHES		 256
#define IQM_MAX_VERTEXES	 (1u << 22)
#define IQM_MAX_TRIANGLES	 (1u << 22)
#define IQM_MAX_JOINTS		 256 // md5vert_t stores joint indices as bytes
#define IQM_MAX_VERTEXARRAYS 64
#define IQM_MAX_ANIMS		 1024
#define IQM_MAX_ATTRIB_SIZE	 16

enum
{
	IQM_POSITION = 0,
	IQM_TEXCOORD = 1,
	IQM_NORMAL = 2,
	IQM_TANGENT = 3,
	IQM_BLENDINDEXES = 4,
	IQM_BLENDWEIGHTS = 5,
};

enum
{
	IQM_BYTE = 0,
	IQM_UBYTE,
	IQM_SHORT,
	IQM_USHORT,
	IQM_INT,
	IQM_UINT,
	IQM_HALF,
	IQM_FLOAT,
	IQM_DOUBLE,
	IQM_NUM_FORMATS
};

#define IQM_LOOP 1

// the header after the magic, all 32-bit little-endian words
typedef struct iqmheader_s
{
	uint32_t version, filesize, flags;
	uint32_t num_text, ofs_text;
	uint32_t num_meshes, ofs_meshes;
	uint32_t num_vertexarrays, num_vertexes, ofs_vertexarrays;
	uint32_t num_triangles, ofs_triangles, ofs_adjacency;
	uint32_t num_joints, ofs_joints;
	uint32_t num_poses, ofs_poses;
	uint32_t num_anims, ofs_anims;
	uint32_t num_frames, num_framechannels, ofs_frames, ofs_bounds;
	uint32_t num_comment, ofs_comment;
	uint32_t num_extensions, ofs_extensions;
} iqmheader_t;

typedef struct iqmmesh_s
{
	uint32_t name, material;
	uint32_t first_vertex, num_vertexes;
	uint32_t first_triangle, num_triangles;
} iqmmesh_t;

typedef struct iqmvertexarray_s
{
	uint32_t type, flags, format, size, offset;
} iqmvertexarray_t;

typedef struct iqmjoint_s
{
	uint32_t name;
	int32_t	 parent;
	float	 translate[3], rotate[4], scale[3];
} iqmjoint_t;

typedef struct iqmpose_s
{
	int32_t	 parent;
	uint32_t mask;
	float	 channeloffset[10], channelscale[10];
} iqmpose_t;

typedef struct iqmanim_s
{
	uint32_t name, first_frame, num_frames;
	float	 framerate;
	uint32_t flags;
} iqmanim_t;

typedef struct iqmbounds_s
{
	float bbmin[3], bbmax[3];
	float xyradius, radius;
} iqmbounds_t;

COMPILE_TIME_ASSERT (iqmheader_t, sizeof (iqmheader_t) == IQM_HEADER_SIZE - 16);
COMPILE_TIME_ASSERT (iqmmesh_t, sizeof (iqmmesh_t) == 24);
COMPILE_TIME_ASSERT (iqmvertexarray_t, sizeof (iqmvertexarray_t) == 20);
COMPILE_TIME_ASSERT (iqmjoint_t, sizeof (iqmjoint_t) == 48);
COMPILE_TIME_ASSERT (iqmpose_t, sizeof (iqmpose_t) == 88);
COMPILE_TIME_ASSERT (iqmanim_t, sizeof (iqmanim_t) == 20);
COMPILE_TIME_ASSERT (iqmbounds_t, sizeof (iqmbounds_t) == 32);

static const unsigned int iqm_format_sizes[IQM_NUM_FORMATS] = {1, 1, 2, 2, 4, 4, 2, 4, 8};

typedef struct iqmattrib_s
{
	const byte *data;
	uint32_t	format;
	uint32_t	size;
} iqmattrib_t;

/*
================
IQM_ReadWords

Copies a structure of 32-bit words (integers or floats) out of the file, in host byte order.
================
*/
static void IQM_ReadWords (void *out, const byte *in, size_t size)
{
	memcpy (out, in, size);
	for (size_t i = 0; i < size / 4; i++)
		((int32_t *)out)[i] = LittleLong (((int32_t *)out)[i]);
}

static qboolean IQM_InFile (uint32_t ofs, uint64_t count, uint64_t elemsize, size_t filesize)
{
	// an empty block is never read, so its offset does not matter (converters leave stale ones)
	if (count == 0)
		return true;
	return (uint64_t)ofs + count * elemsize <= (uint64_t)filesize;
}

static const char *IQM_String (const iqmheader_t *header, const byte *buffer, uint32_t ofs)
{
	// the text block was checked to end with a zero
	if (ofs >= header->num_text)
		return "";
	return (const char *)buffer + header->ofs_text + ofs;
}

static float IQM_HalfToFloat (uint16_t half)
{
	const uint32_t sign = (uint32_t)(half & 0x8000u) << 16;
	const uint32_t exponent = (half >> 10) & 0x1f;
	const uint32_t mantissa = half & 0x3ff;
	uint32_t	   bits;
	float		   result;

	if (exponent == 0)
	{
		result = ldexpf ((float)mantissa, -24);
		return sign ? -result : result;
	}
	if (exponent == 31)
		bits = sign | 0x7f800000u | (mantissa << 13);
	else
		bits = sign | ((exponent + 112) << 23) | (mantissa << 13);
	memcpy (&result, &bits, sizeof (result));
	return result;
}

/*
================
IQM_ReadAttrib

One component of a vertex attribute, whatever its storage format. normalized maps integer
formats to [0,1] (or [-1,1]), as the format defines for blend weights.
================
*/
static double IQM_ReadAttrib (const iqmattrib_t *attrib, size_t vertex, uint32_t component, qboolean normalized)
{
	if (!attrib->data || component >= attrib->size)
		return 0.0;

	const byte *p = attrib->data + (vertex * attrib->size + component) * iqm_format_sizes[attrib->format];
	switch (attrib->format)
	{
	case IQM_BYTE:
		return normalized ? (signed char)p[0] / 127.0 : (signed char)p[0];
	case IQM_UBYTE:
		return normalized ? p[0] / 255.0 : p[0];
	case IQM_SHORT:
	{
		const short value = ReadShortUnaligned (p);
		return normalized ? value / 32767.0 : value;
	}
	case IQM_USHORT:
	{
		const unsigned short value = (unsigned short)ReadShortUnaligned (p);
		return normalized ? value / 65535.0 : value;
	}
	case IQM_INT:
	{
		const int value = ReadLongUnaligned (p);
		return normalized ? value / 2147483647.0 : value;
	}
	case IQM_UINT:
	{
		const unsigned int value = (unsigned int)ReadLongUnaligned (p);
		return normalized ? value / 4294967295.0 : value;
	}
	case IQM_HALF:
		return IQM_HalfToFloat ((uint16_t)ReadShortUnaligned (p));
	case IQM_FLOAT:
		return ReadFloatUnaligned (p);
	case IQM_DOUBLE:
	{
		uint64_t bits = 0;
		double	 value;
		for (int i = 0; i < 8; i++)
			bits |= (uint64_t)p[i] << (8 * i);
		memcpy (&value, &bits, sizeof (value));
		return value;
	}
	}
	return 0.0;
}

/*
================
IQM_MakeJointMatrix

translate * rotate * scale, relative to the parent joint. Exporters do not always write unit
quaternions, so it is normalized here.
================
*/
static void IQM_MakeJointMatrix (const float translate[3], const float rotate[4], const float scale[3], float out[12])
{
	vec4_t		quat;
	const float length = sqrtf (rotate[0] * rotate[0] + rotate[1] * rotate[1] + rotate[2] * rotate[2] + rotate[3] * rotate[3]);
	if (length > 0)
	{
		for (int i = 0; i < 4; i++)
			quat[i] = rotate[i] / length;
	}
	else
	{
		quat[0] = quat[1] = quat[2] = 0;
		quat[3] = 1;
	}
	GenMatrixPosQuat4Scale (translate, quat, scale, out);
}

static unsigned int IQM_CountChannels (uint32_t mask)
{
	unsigned int count = 0;
	for (int c = 0; c < 10; c++)
		if (mask & (1u << c))
			count++;
	return count;
}

/*
================
Mod_LoadIQMModel

Returns false, with a warning, for a file it cannot use: every count and offset is checked
against the file before it is read.
================
*/
qboolean Mod_LoadIQMModel (qmodel_t *mod, const byte *buffer, size_t size)
{
	const char		*fname = mod->name;
	iqmheader_t		 header;
	aliashdr_t		*outhdr = NULL;
	size_t			 hdrsize = 0;
	size_t			 nummeshes = 0;
	size_t			 numjoints;
	size_t			 numframes;
	skelbounds_t	 bounds;
	iqmattrib_t		 position = {NULL}, texcoord = {NULL}, normal = {NULL}, blendindexes = {NULL}, blendweights = {NULL};
	jointinfo_t		*joints = NULL;
	jointpose_t		*base_poses = NULL;
	jointpose_t		*skinning_joints = NULL;
	iqmpose_t		*poses = NULL;
	skelframeinfo_t *frameinfos = NULL;
	byte			*vertexes = NULL;
	unsigned short	*indexes = NULL;
	unsigned short	*skeleton_indexes = NULL;
	int				 num_skeleton_indexes = 0;

	if (size < IQM_HEADER_SIZE || memcmp (buffer, IQM_MAGIC, sizeof (IQM_MAGIC)) != 0)
		MD5ERROR ("%s is not an IQM file\n", fname);
	IQM_ReadWords (&header, buffer + sizeof (IQM_MAGIC), sizeof (header));
	if (header.version != IQM_VERSION)
		MD5ERROR ("%s has IQM version %u, only %d is supported\n", fname, header.version, IQM_VERSION);
	if (header.filesize < IQM_HEADER_SIZE || header.filesize > size)
		MD5ERROR ("%s is truncated (%u bytes, its header says %u)\n", fname, (unsigned int)size, header.filesize);
	size = header.filesize;

	if (header.num_meshes == 0 || header.num_meshes > IQM_MAX_MESHES)
		MD5ERROR ("%s has %u meshes (1 to %d supported)\n", fname, header.num_meshes, IQM_MAX_MESHES);
	if (header.num_vertexes == 0 || header.num_vertexes > IQM_MAX_VERTEXES)
		MD5ERROR ("%s has %u vertices\n", fname, header.num_vertexes);
	if (header.num_triangles == 0 || header.num_triangles > IQM_MAX_TRIANGLES)
		MD5ERROR ("%s has %u triangles\n", fname, header.num_triangles);
	if (header.num_joints > IQM_MAX_JOINTS)
		MD5ERROR ("%s has %u joints (%d supported)\n", fname, header.num_joints, IQM_MAX_JOINTS);
	if (header.num_vertexarrays > IQM_MAX_VERTEXARRAYS)
		MD5ERROR ("%s has %u vertex arrays\n", fname, header.num_vertexarrays);
	if (header.num_frames > MAXALIASFRAMES)
		MD5ERROR ("%s has %u frames (%d supported)\n", fname, header.num_frames, MAXALIASFRAMES);
	if (header.num_anims > IQM_MAX_ANIMS)
		MD5ERROR ("%s has %u animations\n", fname, header.num_anims);
	if (header.num_frames && (header.num_joints == 0 || header.num_poses != header.num_joints))
		MD5ERROR ("%s has %u poses for %u joints\n", fname, header.num_poses, header.num_joints);
	if (header.num_poses > header.num_joints || header.num_framechannels > header.num_poses * 10)
		MD5ERROR ("%s has bad pose counts\n", fname);
	if (!IQM_InFile (header.ofs_text, header.num_text, 1, size) || (header.num_text && buffer[header.ofs_text + header.num_text - 1] != 0))
		MD5ERROR ("%s has a bad text block\n", fname);
	if (!IQM_InFile (header.ofs_meshes, header.num_meshes, sizeof (iqmmesh_t), size) ||
		!IQM_InFile (header.ofs_vertexarrays, header.num_vertexarrays, sizeof (iqmvertexarray_t), size) ||
		!IQM_InFile (header.ofs_triangles, header.num_triangles, sizeof (uint32_t) * 3, size) ||
		!IQM_InFile (header.ofs_joints, header.num_joints, sizeof (iqmjoint_t), size) ||
		!IQM_InFile (header.ofs_poses, header.num_poses, sizeof (iqmpose_t), size) ||
		!IQM_InFile (header.ofs_anims, header.num_anims, sizeof (iqmanim_t), size) ||
		!IQM_InFile (header.ofs_frames, (uint64_t)header.num_frames * header.num_framechannels, sizeof (uint16_t), size) ||
		(header.ofs_bounds && !IQM_InFile (header.ofs_bounds, header.num_frames, sizeof (iqmbounds_t), size)))
		MD5ERROR ("%s points outside the file\n", fname);

	// 1. vertex arrays: only the attributes the skeletal vertex uses
	for (uint32_t i = 0; i < header.num_vertexarrays; i++)
	{
		iqmvertexarray_t array;
		iqmattrib_t		*attrib;

		IQM_ReadWords (&array, buffer + header.ofs_vertexarrays + i * sizeof (array), sizeof (array));
		switch (array.type)
		{
		case IQM_POSITION:
			attrib = &position;
			break;
		case IQM_TEXCOORD:
			attrib = &texcoord;
			break;
		case IQM_NORMAL:
			attrib = &normal;
			break;
		case IQM_BLENDINDEXES:
			attrib = &blendindexes;
			break;
		case IQM_BLENDWEIGHTS:
			attrib = &blendweights;
			break;
		default:
			continue;
		}
		if (array.format >= IQM_NUM_FORMATS || array.size == 0 || array.size > IQM_MAX_ATTRIB_SIZE ||
			!IQM_InFile (array.offset, (uint64_t)header.num_vertexes * array.size, iqm_format_sizes[array.format], size))
			MD5ERROR ("%s has a bad vertex array (type %u)\n", fname, array.type);
		attrib->data = buffer + array.offset;
		attrib->format = array.format;
		attrib->size = array.size;
	}
	if (!position.data || position.size < 3)
		MD5ERROR ("%s has no vertex positions\n", fname);
	const qboolean blended = blendindexes.data && blendweights.data && header.num_joints > 0;
	const uint32_t numinfluences = blended ? q_min (blendindexes.size, blendweights.size) : 0;

	// 2. joints: absolute bind pose and its inverse
	// Vertices without any weight (a mesh exported without blend data, or all its weights zero)
	// stay in the bind pose, as an unskinned mesh does: they get a joint of their own after the
	// file's joints that never moves, rather than following joint 0, often an animated root or hips.
	// A file without joints is all static and has only that joint.
	qboolean static_joint_needed = (header.num_joints == 0);
	for (uint32_t v = 0; v < header.num_vertexes && !static_joint_needed; v++)
	{
		qboolean weighted = false;
		for (uint32_t k = 0; k < numinfluences && !weighted; k++)
			weighted = IQM_ReadAttrib (&blendweights, v, k, true) > 0;
		static_joint_needed = !weighted;
	}
	// the joint indices are bytes: with every index in use the unweighted vertices keep joint 0
	const qboolean has_static_joint = static_joint_needed && header.num_joints < IQM_MAX_JOINTS;
	const size_t   static_joint = has_static_joint ? header.num_joints : 0;
	if (static_joint_needed && !has_static_joint)
		Con_DWarning ("%s: unweighted vertices follow joint 0, there is no room for a static joint\n", fname);
	numjoints = header.num_joints + (has_static_joint ? 1 : 0);
	joints = (jointinfo_t *)Mem_Alloc (sizeof (*joints) * numjoints);
	base_poses = (jointpose_t *)Mem_Alloc (sizeof (*base_poses) * numjoints);
	if (has_static_joint)
	{
		static const float translate[3] = {0, 0, 0}, rotate[4] = {0, 0, 0, 1}, scale[3] = {1, 1, 1};
		joints[static_joint].parent = joints[static_joint].poseparent = -1;
		q_strlcpy (joints[static_joint].name, "static", sizeof (joints[static_joint].name));
		IQM_MakeJointMatrix (translate, rotate, scale, base_poses[static_joint].mat);
		memcpy (joints[static_joint].inverse.mat, base_poses[static_joint].mat, sizeof (jointpose_t));
	}
	for (uint32_t j = 0; j < header.num_joints; j++)
	{
		iqmjoint_t joint;
		IQM_ReadWords (&joint, buffer + header.ofs_joints + j * sizeof (joint), sizeof (joint));
		// parents come first, so each pose is built in a single pass
		if (joint.parent < -1 || joint.parent >= (int32_t)j)
			MD5ERROR ("%s: joint %u has a bad parent\n", fname, j);
		joints[j].parent = joints[j].poseparent = joint.parent;
		q_strlcpy (joints[j].name, IQM_String (&header, buffer, joint.name), sizeof (joints[j].name));

		float local[12];
		IQM_MakeJointMatrix (joint.translate, joint.rotate, joint.scale, local);
		if (joint.parent < 0)
			memcpy (base_poses[j].mat, local, sizeof (local));
		else
			R_ConcatTransforms ((void *)base_poses[joint.parent].mat, (void *)local, (void *)base_poses[j].mat);
		if (!Matrix3x4_Invert_General (base_poses[j].mat, joints[j].inverse.mat))
			MD5ERROR ("%s: joint \"%s\" has a degenerate bind pose\n", fname, joints[j].name);
	}

	// 3. frames: one block of absolute joint matrices per frame, then the inverse bind pose
	numframes = header.num_frames ? header.num_frames : 1;
	skinning_joints = (jointpose_t *)Mem_Alloc (sizeof (jointpose_t) * numjoints * (numframes + 1));
	frameinfos = (skelframeinfo_t *)Mem_Alloc (sizeof (*frameinfos) * numframes);
	if (header.num_frames == 0)
	{
		memcpy (skinning_joints, base_poses, sizeof (jointpose_t) * numjoints);
		Skel_DescribeFrames (frameinfos, 1, 0, "bindpose");
	}
	else
	{
		unsigned int channels = 0;
		poses = (iqmpose_t *)Mem_Alloc (sizeof (*poses) * numjoints);
		for (uint32_t j = 0; j < header.num_poses; j++)
		{
			IQM_ReadWords (&poses[j], buffer + header.ofs_poses + j * sizeof (iqmpose_t), sizeof (iqmpose_t));
			if (poses[j].parent < -1 || poses[j].parent >= (int32_t)j)
				MD5ERROR ("%s: pose %u has a bad parent\n", fname, j);
			channels += IQM_CountChannels (poses[j].mask);
		}
		if (channels != header.num_framechannels)
			MD5ERROR ("%s: the poses animate %u channels, the frames have %u\n", fname, channels, header.num_framechannels);

		const byte *framedata = buffer + header.ofs_frames;
		for (uint32_t f = 0; f < header.num_frames; f++)
		{
			jointpose_t *out_pose = skinning_joints + f * numjoints;
			for (uint32_t j = 0; j < header.num_poses; j++)
			{
				const iqmpose_t *pose = &poses[j];
				float			 channel[10];
				float			 local[12];
				for (int c = 0; c < 10; c++)
				{
					channel[c] = pose->channeloffset[c];
					if (pose->mask & (1u << c))
					{
						channel[c] += (unsigned short)ReadShortUnaligned (framedata) * pose->channelscale[c];
						framedata += sizeof (uint16_t);
					}
				}
				IQM_MakeJointMatrix (channel, channel + 3, channel + 7, local);
				if (pose->parent < 0)
					memcpy (out_pose[j].mat, local, sizeof (local));
				else
					R_ConcatTransforms ((void *)out_pose[pose->parent].mat, (void *)local, (void *)out_pose[j].mat);
			}
			if (has_static_joint)
				memcpy (out_pose[static_joint].mat, base_poses[static_joint].mat, sizeof (jointpose_t));
		}
		SAFE_FREE (poses);

		// frames outside any animation keep a generic name
		Skel_DescribeFrames (frameinfos, numframes, 0, "frame");
		for (uint32_t a = 0; a < header.num_anims; a++)
		{
			iqmanim_t anim;
			IQM_ReadWords (&anim, buffer + header.ofs_anims + a * sizeof (anim), sizeof (anim));
			if (anim.first_frame > numframes || anim.num_frames > numframes - anim.first_frame)
				MD5ERROR ("%s: animation %u has frames outside the file\n", fname, a);
			if (anim.num_frames == 0)
				continue;
			const char *anim_name = IQM_String (&header, buffer, anim.name);
			Skel_DescribeFrames (frameinfos + anim.first_frame, anim.num_frames, anim.framerate, anim_name);
			Skel_ReportAnimation (fname, anim_name, anim.first_frame, anim.num_frames, anim.framerate, (anim.flags & IQM_LOOP) != 0);
		}
	}
	for (size_t j = 0; j < numjoints; j++)
		memcpy (skinning_joints[numframes * numjoints + j].mat, joints[j].inverse.mat, sizeof (jointpose_t));

	// skeleton lines for r_showbones-style debugging, from each joint to its parent
	for (size_t j = 0; j < numjoints; j++)
		if (joints[j].parent >= 0)
			num_skeleton_indexes += 2;
	if (num_skeleton_indexes)
	{
		skeleton_indexes = (unsigned short *)Mem_Alloc (sizeof (*skeleton_indexes) * num_skeleton_indexes);
		for (size_t j = 0, out_index = 0; j < numjoints; j++)
		{
			if (joints[j].parent < 0)
				continue;
			skeleton_indexes[out_index++] = (unsigned short)joints[j].parent;
			skeleton_indexes[out_index++] = (unsigned short)j;
		}
	}

	// 4. meshes, each one a surface
	nummeshes = header.num_meshes;
	hdrsize = sizeof (*outhdr) - sizeof (outhdr->frames) + sizeof (outhdr->frames) * numframes;
	outhdr = (aliashdr_t *)Mem_Alloc (hdrsize * nummeshes);
	Skel_BeginBounds (mod, &bounds);

	for (uint32_t m = 0; m < nummeshes; m++)
	{
		iqmmesh_t	mesh;
		aliashdr_t *surf = (aliashdr_t *)((byte *)outhdr + m * hdrsize);

		IQM_ReadWords (&mesh, buffer + header.ofs_meshes + m * sizeof (mesh), sizeof (mesh));
		surf->nextsurface = (m + 1 < nummeshes) ? (aliashdr_t *)((byte *)outhdr + (m + 1) * hdrsize) : NULL;
		if (mesh.num_vertexes == 0 || mesh.num_vertexes > MAXALIASVERTS || mesh.first_vertex > header.num_vertexes ||
			mesh.num_vertexes > header.num_vertexes - mesh.first_vertex)
			MD5ERROR ("%s: mesh %u has bad vertices\n", fname, m);
		if (mesh.num_triangles == 0 || mesh.first_triangle > header.num_triangles || mesh.num_triangles > header.num_triangles - mesh.first_triangle)
			MD5ERROR ("%s: mesh %u has bad triangles\n", fname, m);

		surf->numjoints = numjoints;
		Skel_SetupSurfaceFrames (surf, frameinfos, numframes);
		surf->numverts_vbo = surf->numverts = mesh.num_vertexes;
		surf->numtris = mesh.num_triangles;
		surf->numindexes = mesh.num_triangles * 3;

		// the vertex layout follows the largest number of influences in the mesh
		unsigned int max_mesh_influences = 1;
		for (uint32_t v = 0; v < mesh.num_vertexes && blended; v++)
		{
			unsigned int count = 0;
			for (uint32_t k = 0; k < numinfluences; k++)
				if (IQM_ReadAttrib (&blendweights, mesh.first_vertex + v, k, true) > 0)
					count++;
			max_mesh_influences = q_max (max_mesh_influences, count);
		}
		surf->poseverttype = (max_mesh_influences > NUM_JOINT_INFLUENCES_4_WEIGHT) ? PV_MD5_8 : PV_MD5;
		const int	 max_slots = (surf->poseverttype == PV_MD5_8) ? NUM_JOINT_INFLUENCES_8_WEIGHT : NUM_JOINT_INFLUENCES_4_WEIGHT;
		const size_t vertex_size = (surf->poseverttype == PV_MD5_8) ? sizeof (md5vert8_t) : sizeof (md5vert_t);

		vertexes = (byte *)Mem_Alloc (vertex_size * surf->numverts);
		indexes = (unsigned short *)Mem_Alloc (sizeof (*indexes) * surf->numindexes);

		for (uint32_t v = 0; v < mesh.num_vertexes; v++)
		{
			const size_t source = mesh.first_vertex + v;
			byte		*vertex = vertexes + v * vertex_size;
			md5vert_t	*vert = (md5vert_t *)vertex;
			float		 weights[NUM_JOINT_INFLUENCES_8_WEIGHT] = {0.0f};
			size_t		 joint_indices[NUM_JOINT_INFLUENCES_8_WEIGHT] = {0};
			vec4_t		 joint_positions[NUM_JOINT_INFLUENCES_8_WEIGHT] = {{0.0f}};
			vec4_t		 position1;
			int			 count = 0;

			for (int k = 0; k < 3; k++)
				position1[k] = vert->xyz[k] = (float)IQM_ReadAttrib (&position, source, k, false);
			position1[3] = 1;
			vert->st[0] = (float)IQM_ReadAttrib (&texcoord, source, 0, false);
			vert->st[1] = (float)IQM_ReadAttrib (&texcoord, source, 1, false);
			for (int k = 0; k < 3; k++)
				vert->norm[k] = (float)IQM_ReadAttrib (&normal, source, k, false);

			for (uint32_t k = 0; k < numinfluences; k++)
			{
				const double weight = IQM_ReadAttrib (&blendweights, source, k, true);
				if (!(weight > 0))
					continue;
				const double joint_index = IQM_ReadAttrib (&blendindexes, source, k, false);
				if (!(joint_index >= 0 && joint_index < (double)header.num_joints))
					MD5ERROR ("%s: vertex %u uses a joint out of range\n", fname, (unsigned int)source);

				// keep the strongest influences when there are more than the layout stores
				int slot = count;
				if (count < max_slots)
					count++;
				else
				{
					slot = 0;
					for (int s = 1; s < max_slots; s++)
						if (weights[s] < weights[slot])
							slot = s;
					if (weights[slot] >= weight)
						continue;
				}
				weights[slot] = (float)weight;
				joint_indices[slot] = (size_t)joint_index;
			}
			if (count == 0)
			{
				// unweighted vertices stay in the bind pose (see the static joint above)
				weights[0] = 1;
				joint_indices[0] = static_joint;
				count = 1;
			}
			for (int k = 0; k < count; k++)
			{
				vec3_t local;
				Matrix3x4_RM_Transform4 (joints[joint_indices[k]].inverse.mat, position1, local);
				for (int c = 0; c < 3; c++)
					joint_positions[k][c] = local[c] * weights[k];
				joint_positions[k][3] = weights[k];
			}
			Skel_StoreVertexInfluences (vertex, surf->poseverttype, weights, joint_indices, joint_positions);
			if (!header.ofs_bounds || !header.num_frames)
				Skel_AddBoundsPoint (mod, &bounds, vert->xyz);
		}

		for (uint32_t t = 0; t < mesh.num_triangles; t++)
		{
			uint32_t triangle[3];
			IQM_ReadWords (triangle, buffer + header.ofs_triangles + (size_t)(mesh.first_triangle + t) * sizeof (triangle), sizeof (triangle));
			for (int k = 0; k < 3; k++)
			{
				if (triangle[k] < mesh.first_vertex || triangle[k] - mesh.first_vertex >= mesh.num_vertexes)
					MD5ERROR ("%s: mesh %u has a triangle outside its vertices\n", fname, m);
				indexes[t * 3 + k] = (unsigned short)(triangle[k] - mesh.first_vertex);
			}
		}
		if (!normal.data || normal.size < 3)
			MD5_ComputeNormals (vertexes, vertex_size, surf->numverts, indexes, surf->numindexes);

		const char *material = IQM_String (&header, buffer, mesh.material);
		surf->numskins = Skel_LoadSurfaceSkins (mod, surf, m, nummeshes, material);
		if (surf->numskins == 0)
			Con_Warning ("IQM: %s, no skins found for mesh '%s' (material '%s')\n", fname, IQM_String (&header, buffer, mesh.name), material);

		Skel_UploadSurface (mod, outhdr, surf, indexes, vertexes, skinning_joints, skeleton_indexes, num_skeleton_indexes);
		SAFE_FREE (vertexes);
		SAFE_FREE (indexes);
	}

	// animated bounds cover the whole motion, the bind pose may not
	if (header.ofs_bounds && header.num_frames)
	{
		for (uint32_t f = 0; f < header.num_frames; f++)
		{
			iqmbounds_t frame_bounds;
			IQM_ReadWords (&frame_bounds, buffer + header.ofs_bounds + f * sizeof (frame_bounds), sizeof (frame_bounds));
			for (int corner = 0; corner < 8; corner++)
			{
				const vec3_t point = {
					(corner & 1) ? frame_bounds.bbmax[0] : frame_bounds.bbmin[0], (corner & 2) ? frame_bounds.bbmax[1] : frame_bounds.bbmin[1],
					(corner & 4) ? frame_bounds.bbmax[2] : frame_bounds.bbmin[2]};
				Skel_AddBoundsPoint (mod, &bounds, point);
			}
		}
	}

	Skel_FinishModel (mod, outhdr, &bounds);

	SAFE_FREE (skeleton_indexes);
	SAFE_FREE (frameinfos);
	SAFE_FREE (skinning_joints);
	SAFE_FREE (base_poses);
	SAFE_FREE (joints);
	return true;

error:
	SAFE_FREE (vertexes);
	SAFE_FREE (indexes);
	SAFE_FREE (poses);
	SAFE_FREE (skeleton_indexes);
	SAFE_FREE (frameinfos);
	SAFE_FREE (skinning_joints);
	SAFE_FREE (base_poses);
	SAFE_FREE (joints);
	Skel_FreeSurfaces (outhdr, nummeshes, hdrsize);
	mod->extradata[PV_MD5] = NULL;
	return false;
}
