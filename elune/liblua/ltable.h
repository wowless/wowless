/* Licensed under the terms of the MIT License; see full copyright information
 * in the "LICENSE" file or at <http://www.lua.org/license.html> */

#ifndef ltable_h
#define ltable_h

#include "lobject.h"

#define gnode(t, i) (&(t)->node[i])
#define gkey(n) (&(n)->i_key.nk)
#define gval(n) (&(n)->i_val)
#define gnext(n) ((n)->i_key.nk.next)

#define key2tval(n) (&(n)->i_key.tvk)

/* Whether the running code may access the contents of `t'. */
#define luaH_canaccess(L, t) (!(t)->disallowtainted || (L)->stacktaint == NULL)

/* Raises an error saying what `op' was if it may not. */
#define luaH_checkaccess(L, t, op) \
  do {                             \
    if (!luaH_canaccess(L, t)) {   \
      luaH_accesserror(L, op);     \
    }                              \
  } while (0)

LUAI_FUNC const TValue *luaH_getnum(Table *t, int key);
LUAI_FUNC TValue *luaH_setnum(lua_State *L, Table *t, int key);
LUAI_FUNC const TValue *luaH_getstr(Table *t, TString *key);
LUAI_FUNC TValue *luaH_setstr(lua_State *L, Table *t, TString *key);
LUAI_FUNC const TValue *luaH_get(Table *t, const TValue *key);
LUAI_FUNC TValue *luaH_set(lua_State *L, Table *t, const TValue *key);
LUAI_FUNC Table *luaH_new(lua_State *L, int narray, int lnhash);
LUAI_FUNC void luaH_checkmutable(lua_State *L, const Table *t);
LUAI_FUNC void luaH_accesserror(lua_State *L, const char *op);
LUAI_FUNC void luaH_resizearray(lua_State *L, Table *t, int nasize);
LUAI_FUNC void luaH_free(lua_State *L, Table *t);
LUAI_FUNC int luaH_next(lua_State *L, Table *t, StkId key);
LUAI_FUNC int luaH_getn(Table *t);

#if defined(LUA_DEBUG)
LUAI_FUNC Node *luaH_mainposition(const Table *t, const TValue *key);
LUAI_FUNC int luaH_isdummy(Node *n);
#endif

#endif
