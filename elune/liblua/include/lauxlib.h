/**
 * Lua - An Extensible Extension Language
 *
 * Licensed under the terms of the MIT License; see full copyright information
 * in the "LICENSE" file or at <http://www.lua.org/license.html>
 */

#ifndef lauxlib_h
#define lauxlib_h

#include <stddef.h>
#include <stdio.h>

#include "lua.h"

#define luaL_getn(L, i) ((int)lua_objlen(L, i))
#define luaL_setn(L, i, j) lua_nop() /* no op! */

/* extra error code for `luaL_load' */
#define LUA_ERRFILE (LUA_ERRERR + 1)

typedef struct luaL_Reg {
  const char *name;
  lua_CFunction func;
} luaL_Reg;

LUALIB_API void luaL_openlib(lua_State *L, const char *libname,
                             const luaL_Reg *l, int nup);
LUALIB_API void luaL_register(lua_State *L, const char *libname,
                              const luaL_Reg *l);
LUALIB_API int luaL_getmetafield(lua_State *L, int obj, const char *e);
LUALIB_API int luaL_callmeta(lua_State *L, int obj, const char *e);
LUALIB_API int luaL_typerror(lua_State *L, int narg, const char *tname);
LUALIB_API int luaL_argerror(lua_State *L, int numarg, const char *extramsg);
LUALIB_API const char *luaL_checklstring(lua_State *L, int narg, size_t *len);
LUALIB_API const char *luaL_optlstring(lua_State *L, int narg, const char *def,
                                       size_t *len);
LUALIB_API lua_Number luaL_checknumber(lua_State *L, int numArg);
LUALIB_API lua_Number luaL_optnumber(lua_State *L, int nArg, lua_Number def);

LUALIB_API lua_Integer luaL_checkinteger(lua_State *L, int numArg);
LUALIB_API lua_Integer luaL_optinteger(lua_State *L, int nArg, lua_Integer def);

LUALIB_API void luaL_checkstack(lua_State *L, int sz, const char *msg);
LUALIB_API void luaL_checktype(lua_State *L, int narg, int t);
LUALIB_API void luaL_checkany(lua_State *L, int narg);

LUALIB_API int luaL_newmetatable(lua_State *L, const char *tname);
LUALIB_API void *luaL_checkudata(lua_State *L, int ud, const char *tname);

LUALIB_API void luaL_where(lua_State *L, int lvl);
LUALIB_API int luaL_error(lua_State *L, const char *fmt, ...);

LUALIB_API int luaL_checkoption(lua_State *L, int narg, const char *def,
                                const char *const lst[]);

LUALIB_API int luaL_ref(lua_State *L, int t);
LUALIB_API void luaL_unref(lua_State *L, int t, int ref);

LUALIB_API int luaL_loadfile(lua_State *L, const char *filename);
LUALIB_API int luaL_loadbuffer(lua_State *L, const char *buff, size_t sz,
                               const char *name);
LUALIB_API int luaL_loadstring(lua_State *L, const char *s);

LUALIB_API lua_State *luaL_newstate(void);

LUALIB_API const char *luaL_gsub(lua_State *L, const char *s, const char *p,
                                 const char *r);

LUALIB_API const char *luaL_findtable(lua_State *L, int idx, const char *fname,
                                      int szhint);

/*
** ===============================================================
** some useful macros
** ===============================================================
*/

#define luaL_argcheck(L, cond, numarg, extramsg) \
  ((void)((cond) || luaL_argerror(L, (numarg), (extramsg))))
#define luaL_checkstring(L, n) (luaL_checklstring(L, (n), NULL))
#define luaL_optstring(L, n, d) (luaL_optlstring(L, (n), (d), NULL))

#define luaL_typename(L, i) lua_typename(L, lua_type(L, (i)))

#define luaL_dofile(L, fn) \
  (luaL_loadfile(L, fn) || lua_pcall(L, 0, LUA_MULTRET, 0))

#define luaL_dostring(L, s) \
  (luaL_loadstring(L, s) || lua_pcall(L, 0, LUA_MULTRET, 0))

#define luaL_getmetatable(L, n) (lua_getfield(L, LUA_REGISTRYINDEX, (n)))

#define luaL_opt(L, f, n, d) (lua_isnoneornil(L, (n)) ? (d) : f(L, (n)))

/*
** {======================================================
** Generic Buffer manipulation
** =======================================================
*/

typedef struct luaL_Buffer {
  char *p; /* current position in buffer */
  int lvl; /* number of strings in the stack (level) */
  lua_State *L;
  char buffer[LUAL_BUFFERSIZE];
} luaL_Buffer;

#define luaL_addchar(B, c)                                                 \
  ((void)((B)->p < ((B)->buffer + LUAL_BUFFERSIZE) || luaL_prepbuffer(B)), \
   (*(B)->p++ = (char)(c)))

/* compatibility only */
#define luaL_putchar(B, c) luaL_addchar(B, c)

#define luaL_addsize(B, n) ((B)->p += (n))

LUALIB_API void luaL_buffinit(lua_State *L, luaL_Buffer *B);
LUALIB_API char *luaL_prepbuffer(luaL_Buffer *B);
LUALIB_API void luaL_addlstring(luaL_Buffer *B, const char *s, size_t l);
LUALIB_API void luaL_addstring(luaL_Buffer *B, const char *s);
LUALIB_API void luaL_addvalue(luaL_Buffer *B);
LUALIB_API void luaL_pushresult(luaL_Buffer *B);

/* }====================================================== */

/*
** {======================================================================
** Auxilliary Library Extension APIs
** =======================================================================
*/

LUALIB_API int luaL_checkint(lua_State *L, int narg);
LUALIB_API int luaL_optint(lua_State *L, int narg, int def);
LUALIB_API long luaL_checklong(lua_State *L, int narg);
LUALIB_API long luaL_optlong(lua_State *L, int narg, long def);
LUALIB_API lua_State *luaL_checkthread(lua_State *L, int narg);
LUALIB_API lua_State *luaL_optthread(lua_State *L, int narg, lua_State *def);
LUALIB_API const char *luaL_tolstring(lua_State *L, int idx, size_t *len);

LUALIB_API int luaL_getsubtable(lua_State *L, int idx, const char *fname);
LUALIB_API void luaL_requiref(lua_State *L, const char *modname,
                              lua_CFunction openf, int glb);
LUALIB_API void luaL_setfuncs(lua_State *L, const luaL_Reg *l, int nup);

/**
 * Error reporting functions
 */

LUALIB_API void luaL_traceback(lua_State *L, lua_State *L1, const char *msg,
                               int level);

/* Object names are stored in a private weak-key table in the registry.
 * Full userdata keys are collected normally; light userdata names must be
 * cleared before their native pointer is reused.
 *
 * Getting a name pushes one string and returns 1, or returns 0 without
 * changing the stack. Setting a name consumes the top string or nil (clear).
 * Both functions require userdata at idx and never invoke metamethods. */
LUALIB_API int luaL_getobjectname(lua_State *L, int idx);
LUALIB_API void luaL_setobjectname(lua_State *L, int idx);

/**
 * Security APIs
 */

LUALIB_API int luaL_issecure(lua_State *L);
LUALIB_API int luaL_issecurevalue(lua_State *L, int idx);
LUALIB_API int luaL_issecureobject(lua_State *L, int idx);

LUALIB_API const char *luaL_gettabletaint(lua_State *L, int idx);
LUALIB_API const char *luaL_getlocaltaint(lua_State *L, const lua_Debug *ar,
                                          int n);
LUALIB_API const char *luaL_getupvaluetaint(lua_State *L, int funcindex, int n);

LUALIB_API void luaL_settabletaint(lua_State *L, int idx, const char *name);
LUALIB_API void luaL_setlocaltaint(lua_State *L, const lua_Debug *ar, int n,
                                   const char *name);
LUALIB_API void luaL_setupvaluetaint(lua_State *L, int funcindex, int n,
                                     const char *name);

LUALIB_API int luaL_securecall(lua_State *L, int nargs, int nresults,
                               int errfunc);
LUALIB_API int luaL_securepcall(lua_State *L, int nargs, int nresults,
                                int errfunc);
LUALIB_API int luaL_securecpcall(lua_State *L, lua_CFunction func, void *ud);
LUALIB_API void luaL_secureforeach(lua_State *L, int idx, int nargs,
                                   int errfunc);

typedef struct luaL_SecureCopyOptions {
  int maxTraversalDepth;      /* Table depth limit; the root counts as one. */
  int wrapUntrustedFunctions; /* Wrap tainted function values per occurrence,
                                 capturing their value taint. */
  int permitScriptObjects; /* Preserve opaque script-object references instead
                              of raising an error. */
} luaL_SecureCopyOptions;

/* Push one graph-preserving copy of idx, retaining the source and other stack
 * values. Copied values receive entry taint; traversal errors propagate
 * without changing the caller's taint state.
 *
 * Depth is checked before memo lookup. Opaque script objects do not consume
 * depth. Script objects are tables with a light userdata value at raw key 0.
 * Function wrappers propagate call taint and preserve result taint normally. */
LUALIB_API void luaL_securecopy(lua_State *L, int idx,
                                const luaL_SecureCopyOptions *options);

LUALIB_API void luaL_createdelegate(lua_State *L);
LUALIB_API void luaL_createsecuredelegate(lua_State *L);
LUALIB_API void luaL_createsecurehook(lua_State *L);
LUALIB_API void luaL_pushcall(lua_State *L, int func, int firstarg, int nargs);
LUALIB_API void luaL_forceinsecure(lua_State *L);

LUALIB_API int luaL_pcallas(lua_State *L, int nargs, int nresults, int errfunc,
                            lua_TaintState *ts);
LUALIB_API int luaL_cpcallas(lua_State *L, lua_CFunction func, void *ud,
                             lua_TaintState *ts);
LUALIB_API int luaL_loadas(lua_State *L, lua_Reader reader, void *dt,
                           const char *chunkname, lua_TaintState *ts);
LUALIB_API int luaL_loadfileas(lua_State *L, const char *filename,
                               lua_TaintState *ts);
LUALIB_API int luaL_loadbufferas(lua_State *L, const char *buff, size_t sz,
                                 const char *chunkname, lua_TaintState *ts);
LUALIB_API int luaL_loadstringas(lua_State *L, const char *s,
                                 lua_TaintState *ts);

/**
 * System utilities abstraction layer
 */

LUALIB_API lua_Number luaL_securerandom(lua_State *L);
LUALIB_API void luaL_writestring(const char *s, size_t sz);
LUALIB_API void luaL_writestringerror(const char *s, ...);
LUALIB_API void luaL_writeline(void);

/* }====================================================================== */

#endif
