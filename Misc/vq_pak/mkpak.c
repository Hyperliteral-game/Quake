/*
Copyright (c) 2022, Axel Gneiting

Permission to use, copy, modify, and/or distribute this software for any
purpose with or without fee is hereby granted, provided that the above
copyright notice and this permission notice appear in all copies.

THE SOFTWARE IS PROVIDED "AS IS" AND THE AUTHOR DISCLAIMS ALL WARRANTIES
INCLUDING ALL IMPLIED WARRANTIES OF MERCHANTABILITY AND FITNESS FOR A
PARTICULAR PURPOSE. IN NO EVENT SHALL THE AUTHOR BE LIABLE FOR ANY SPECIAL,
DIRECT, INDIRECT, OR CONSEQUENTIAL DAMAGES OR ANY DAMAGES WHATSOEVER
RESULTING FROM LOSS OF USE, DATA OR PROFITS, WHETHER IN AN ACTION OF
CONTRACT, NEGLIGENCE OR OTHER TORTIOUS ACTION, ARISING OUT OF OR IN
CONNECTION WITH THE USE OR PERFORMANCE OF THIS SOFTWARE.

Paks are now zip archives renamed to .pak, written with miniz.
*/

#include <stdio.h>
#include <assert.h>
#include <stddef.h>
#include <stdint.h>
#include <string.h>
#include <stdlib.h>
#include <ctype.h>

#define MZ_MALLOC(x)	 malloc (x)
#define MZ_FREE(x)		 free (x)
#define MZ_REALLOC(p, x) realloc (p, x)

// include miniz stb-syle, directly in this compilation unit.
// (supported by miniz)
#include "../../Quake/core/miniz.c"

static mz_zip_archive zip;

int main (int argc, char *argv[])
{
	FILE *toc_file = NULL;

	if (argc < 4)
	{
		fprintf (stderr, "Usage: mkpak [output.pak] [root dir for files] [toc file] [depfile (optional)]\n");
		return 1;
	}

	// read as text file
	toc_file = fopen (argv[3], "r");
	if (toc_file == NULL)
	{
		fprintf (stderr, "Could not open toc_file file '%s'", argv[3]);
		return 1;
	}

	FILE *dep_file = NULL;
	if (argc >= 5)
	{
		dep_file = fopen (argv[4], "w");
		if (dep_file == NULL)
		{
			fprintf (stderr, "Could not open depfile '%s'", argv[4]);
			return 1;
		}
		// Write depfile header: target: dependencies
		// Include the TOC file itself as a dependency
		fprintf (dep_file, "%s: %s", argv[1], argv[3]);
	}

	char entry_path[1024] = {0};

	// count the number of lines = num_in_files
	int num_in_files = 0;
	while (fgets (entry_path, sizeof (entry_path), toc_file))
		num_in_files;
	// rewind
	rewind (toc_file);

	if (!mz_zip_writer_init_file (&zip, argv[1], 0))
	{
		fprintf (stderr, "Could not create output archive '%s'", argv[1]);
		return 1;
	}

	uint8_t *in_buffer = NULL;
	char input_file_path[1024] = {0};

	int file_index = -1;
	// read each line
	while (fgets (entry_path, sizeof (entry_path), toc_file))
	{
		// trim leading and trailing whitespace:
		char *entry_path_start = entry_path;

		while (isspace ((unsigned char)*entry_path_start))
			entry_path_start++;

		for (int char_index = 0; char_index < strlen (entry_path_start); char_index++)
		{
			if (isspace (entry_path_start[char_index]))
			{
				entry_path_start[char_index] = '\0';
				break;
			}
		}

		file_index++;
		// prepend the root dir
		snprintf (input_file_path, sizeof (input_file_path), "%s/%s", argv[2], entry_path_start);

		// Add this input file to the depfile
		if (dep_file)
			fprintf (dep_file, " %s", input_file_path);

		FILE *in = fopen (input_file_path, "rb");
		if (in == NULL)
		{
			fprintf (stderr, "Could not open input file '%s', index %d", input_file_path, file_index);
			return 1;
		}

		fseek (in, 0, SEEK_END);
		size_t in_size = (size_t)ftell (in);
		fseek (in, 0, SEEK_SET);
		in_buffer = realloc (in_buffer, in_size > 0 ? in_size : 1);
		if (in_size != 0 && fread (in_buffer, in_size, 1, in) != 1)
		{
			fprintf (stderr, "Could not read input file '%s', index %d", input_file_path, file_index);
			return 1;
		}
		fclose (in);

		if (!mz_zip_writer_add_mem (
				&zip, entry_path_start, in_buffer, in_size, MZ_DEFAULT_COMPRESSION))
		{
			fprintf (stderr, "Could not add '%s' to the archive", entry_path_start);
			return 1;
		}
	} // end while

	if (dep_file)
	{
		fprintf (dep_file, "\n");
		fclose (dep_file);
	}
	fclose (toc_file);

	if (!mz_zip_writer_finalize_archive (&zip))
	{
		fprintf (stderr, "Could not finalize archive '%s'", argv[1]);
		return 1;
	}
	mz_zip_writer_end (&zip);

	free (in_buffer);

	return 0;
}
