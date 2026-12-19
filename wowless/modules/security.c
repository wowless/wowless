#include "lauxlib.h"
#include "lua.h"

static void assert_host_mode(lua_State *L) {
  int tm = lua_gettaintmode(L);
  if (tm != LUA_TAINTDISABLED) {
    luaL_error(L, "wowless bug: host taint mode %d", tm);
  }
  const char *st = lua_getstacktaint(L);
  if (st != NULL) {
    luaL_error(L, "wowless bug: host stack taint %s", st);
  }
}

static int call_safely(lua_State *L) {
  assert_host_mode(L);
  lua_getfenv(L, 1);
  if (!lua_rawequal(L, -1, LUA_ENVIRONINDEX)) {
    return luaL_error(L, "wowless bug: expected framework function");
  }
  lua_pop(L, 1);
  lua_pushvalue(L, lua_upvalueindex(1));
  lua_insert(L, 1);
  lua_pcall(L, lua_gettop(L) - 2, 0, 1);
  assert_host_mode(L);
  return 0;
}

/*
 * Calls the function at index base in sandbox taint mode with the given stack
 * taint, with errfunc as lua_pcall's error function, then returns to host
 * mode. Leaves lua_pcall's results in place of the function and its args.
 *
 * With readargs, reads the args in order first, so the function runs with the
 * taint of the last tainted one, if any, instead of the given taint.
 */
static int sandbox_pcall(lua_State *L, int base, const char *taint, int errfunc,
                         int readargs) {
  assert_host_mode(L);
  lua_getfenv(L, base);
  if (lua_rawequal(L, -1, LUA_ENVIRONINDEX) && !lua_iscfunction(L, base)) {
    return luaL_error(L, "wowless bug: expected sandbox function");
  }
  lua_pop(L, 1);
  lua_setstacktaint(L, taint);
  lua_settaintmode(L, LUA_TAINTRDRW);
  if (readargs) {
    int top = lua_gettop(L);
    for (int i = base + 1; i <= top; ++i) {
      lua_pushvalue(L, i);
      lua_pop(L, 1);
    }
  }
  int err = lua_pcall(L, lua_gettop(L) - base, LUA_MULTRET, errfunc);
  int tm = lua_gettaintmode(L);
  lua_settaintmode(L, LUA_TAINTDISABLED);
  lua_setstacktaint(L, NULL);
  if (tm != LUA_TAINTRDRW) {
    return luaL_error(L, "wowless bug: sandbox taint mode %d", tm);
  }
  return err;
}

static int call_sandbox(lua_State *L) {
  /* Errors in sandbox code go to the in-game error handler. */
  int err = sandbox_pcall(L, 1, NULL, LUA_ERRORHANDLERINDEX, 0);
  lua_pushboolean(L, !err);
  lua_insert(L, 1);
  return lua_gettop(L);
}

/*
 * CallSandboxAs(taint, fn, ...) is pcall(fn, ...) run in the sandbox with the
 * given stack taint (nil for secure): host code calling back into the
 * sandbox, the reverse of bubblewrap.
 */
static int call_sandbox_as(lua_State *L) {
  const char *taint = luaL_optstring(L, 1, NULL);
  int err = sandbox_pcall(L, 2, taint, 0, 0);
  lua_pushboolean(L, !err);
  lua_replace(L, 1);
  return lua_gettop(L);
}

/*
 * CallSandboxReadingArgs(taint, fn, ...) is CallSandboxAs, except that fn runs
 * with the taint of its last tainted argument, if any.
 */
static int call_sandbox_reading_args(lua_State *L) {
  const char *taint = luaL_optstring(L, 1, NULL);
  int err = sandbox_pcall(L, 2, taint, 0, 1);
  lua_pushboolean(L, !err);
  lua_replace(L, 1);
  return lua_gettop(L);
}

static int make_module(lua_State *L) {
  lua_getfield(L, 1, "ErrorHandler");
  lua_newtable(L);
  lua_pushvalue(L, 2);
  lua_pushcclosure(L, call_safely, 1);
  lua_setfield(L, 3, "CallSafely");
  lua_pushcfunction(L, call_sandbox);
  lua_setfield(L, 3, "CallSandbox");
  lua_pushcfunction(L, call_sandbox_as);
  lua_setfield(L, 3, "CallSandboxAs");
  lua_pushcfunction(L, call_sandbox_reading_args);
  lua_setfield(L, 3, "CallSandboxReadingArgs");
  return 1;
}

int luaopen_wowless_modules_security(lua_State *L) {
  lua_pushcfunction(L, make_module);
  return 1;
}
