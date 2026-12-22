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
 * Enters sandbox taint mode with the given stack taint, to call the function
 * at index func.
 */
static void enter_sandbox(lua_State *L, int func, const char *taint) {
  assert_host_mode(L);
  lua_getfenv(L, func);
  if (lua_rawequal(L, -1, LUA_ENVIRONINDEX) && !lua_iscfunction(L, func)) {
    luaL_error(L, "wowless bug: expected sandbox function");
  }
  lua_pop(L, 1);
  lua_setstacktaint(L, taint);
  lua_settaintmode(L, LUA_TAINTRDRW);
}

static void leave_sandbox(lua_State *L) {
  int tm = lua_gettaintmode(L);
  lua_settaintmode(L, LUA_TAINTDISABLED);
  lua_setstacktaint(L, NULL);
  if (tm != LUA_TAINTRDRW) {
    luaL_error(L, "wowless bug: sandbox taint mode %d", tm);
  }
}

/*
 * Calls the function at index base in sandbox taint mode with the given stack
 * taint, with errfunc as lua_pcall's error function, then returns to host
 * mode. Leaves lua_pcall's results in place of the function and its args.
 */
static int sandbox_pcall(lua_State *L, int base, const char *taint,
                         int errfunc) {
  enter_sandbox(L, base, taint);
  int err = lua_pcall(L, lua_gettop(L) - base, LUA_MULTRET, errfunc);
  leave_sandbox(L);
  return err;
}

static int call_sandbox(lua_State *L) {
  /* Errors in sandbox code go to the in-game error handler. */
  int err = sandbox_pcall(L, 1, NULL, LUA_ERRORHANDLERINDEX);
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
  int err = sandbox_pcall(L, 2, taint, 0);
  lua_pushboolean(L, !err);
  lua_replace(L, 1);
  return lua_gettop(L);
}

/*
 * CallSandboxWithArgTaint(taint, fn, ...) is CallSandboxAs, except that the
 * call is made up in the sandbox, so fn runs with the taint of its last
 * tainted argument, if any, as a hooked function does.
 */
static int call_sandbox_with_arg_taint(lua_State *L) {
  const char *taint = luaL_optstring(L, 1, NULL);
  int top = lua_gettop(L);
  enter_sandbox(L, 2, taint);
  lua_checkstack(L, top - 1); /* issue #944 */
  lua_pushvalue(L, 2);
  for (int i = 3; i <= top; ++i) {
    lua_pushvalue(L, i); /* the last tainted argument wins, as copies do */
  }
  lua_taintstackfrom(L, 2); /* a tainted function beats its arguments */
  int err = lua_pcall(L, top - 2, LUA_MULTRET, 0);
  leave_sandbox(L);
  lua_pushboolean(L, !err);
  lua_replace(L, top);
  return lua_gettop(L) - top + 1;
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
  lua_pushcfunction(L, call_sandbox_with_arg_taint);
  lua_setfield(L, 3, "CallSandboxWithArgTaint");
  return 1;
}

int luaopen_wowless_modules_security(lua_State *L) {
  lua_pushcfunction(L, make_module);
  return 1;
}
