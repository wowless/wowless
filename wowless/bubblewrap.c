#include "wowless/bubblewrap.h"

#include "lauxlib.h"

int wowless_bubblewrap_pcall(lua_State *L) {
  int inmode = lua_gettaintmode(L);
  if (inmode != LUA_TAINTRDRW) {
    luaL_error(L, "wowless bug: sandbox taint mode %d", inmode);
  }
  lua_settaintmode(L, LUA_TAINTDISABLED);
  const char *intaint = lua_getstacktaint(L);
  lua_setstacktaint(L, NULL);
  /*
   * Not nil if this call is nested in another. The pointer outlives the pop:
   * only this function sets THETAINT, always to a taint name, and elune's
   * newtaint fixes those so they are never collected.
   */
  lua_getfield(L, LUA_ENVIRONINDEX, "THETAINT");
  const char *outer = lua_tostring(L, -1);
  lua_pop(L, 1);
  /*
   * Set even when nil: a secure call made from within a tainted one, e.g. by
   * a secure script handler, must not see the outer caller's taint.
   */
  lua_pushstring(L, intaint);
  lua_setfield(L, LUA_ENVIRONINDEX, "THETAINT");
  int err = lua_pcall(L, lua_gettop(L) - 1, LUA_MULTRET, 0);
  int outmode = lua_gettaintmode(L);
  const char *outtaint = lua_getstacktaint(L);
  lua_settaintmode(L, LUA_TAINTDISABLED);
  lua_setstacktaint(L, NULL);
  lua_pushstring(L, outer);
  lua_setfield(L, LUA_ENVIRONINDEX, "THETAINT");
  lua_setstacktaint(L, intaint);
  lua_settaintmode(L, LUA_TAINTRDRW);
  if (outmode != LUA_TAINTDISABLED) {
    luaL_error(L, "wowless bug: host taint mode %d", outmode);
  }
  if (outtaint) {
    luaL_error(L, "wowless bug: host stack taint %s", outtaint);
  }
  return err;
}

int wowless_bubblewrap_call(lua_State *L) {
  int err = wowless_bubblewrap_pcall(L);
  return err == 0 ? lua_gettop(L) : lua_error(L);
}

static int bubblewrapper(lua_State *L) {
  lua_pushvalue(L, lua_upvalueindex(1));
  lua_insert(L, 1);
  return wowless_bubblewrap_call(L);
}

void wowless_bubblewrap(lua_State *L) { lua_pushcclosure(L, bubblewrapper, 1); }

static int bubblewrap(lua_State *L) {
  lua_settop(L, 1);
  wowless_bubblewrap(L);
  return 1;
}

int luaopen_wowless_bubblewrap(lua_State *L) {
  lua_pushcfunction(L, bubblewrap);
  return 1;
}
