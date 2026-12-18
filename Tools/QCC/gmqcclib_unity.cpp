/*
 * Unity build for gmqcclib.
 *
 * All GMQCC library source files are included in a single translation unit so
 * that MSBuild invokes cl.exe exactly once. This avoids the PDB sharing
 * conflict (C1041) that occurs when MSBuild dispatches the sources to multiple
 * cl.exe processes, and it avoids the /Z7 parse failure in intrin.h.
 */
#include "ast.cpp"
#include "code.cpp"
#include "conout.cpp"
#include "fold.cpp"
#include "ftepp.cpp"
#include "intrin.cpp"
#include "ir.cpp"
#include "lexer.cpp"
#include "opts.cpp"
#include "parser.cpp"
#include "stat.cpp"
#include "utf8.cpp"
#include "util.cpp"
