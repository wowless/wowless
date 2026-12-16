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
 */
static int sandbox_pcall(lua_State *L, int base, const char *taint,
                         int errfunc) {
  assert_host_mode(L);
  lua_getfenv(L, base);
  if (lua_rawequal(L, -1, LUA_ENVIRONINDEX) && !lua_iscfunction(L, base)) {
    return luaL_error(L, "wowless bug: expected sandbox function");
  }
  lua_pop(L, 1);
  lua_setstacktaint(L, taint);
  lua_settaintmode(L, LUA_TAINTRDRW);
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
  int err = sandbox_pcall(L, 1, NULL, LUA_ERRORHANDLERINDEX);
  lua_pushboolean(L, !err);
  lua_insert(L, 1);
  return lua_gettop(L);
}

/*
 * CallSandboxTainted(taint, fn, ...) is CallSandbox(fn, ...) with the given
 * stack taint (nil for secure). The arguments carry that taint too, so even a
 * C function such as rawset writes them tainted.
 */
static int call_sandbox_tainted(lua_State *L) {
  const char *taint = luaL_optstring(L, 1, NULL);
  if (taint != NULL) {
    lua_settoptaint(L, lua_gettop(L) - 2, taint);
  }
  int err = sandbox_pcall(L, 2, taint, LUA_ERRORHANDLERINDEX);
  lua_pushboolean(L, !err);
  lua_replace(L, 1);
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
 * The function HookScript installs: calls the hooked handler (upvalue 2, if
 * upvalue 1 is true) with the caller's taint, then the hook (upvalue 3) with
 * the taint of the code that hooked it (upvalue 4, nil for secure).
 */
static int hooked_script(lua_State *L) {
  int n = lua_gettop(L);
  if (lua_toboolean(L, lua_upvalueindex(1))) {
    lua_pushvalue(L, lua_upvalueindex(2));
    for (int i = 1; i <= n; ++i) {
      lua_pushvalue(L, i);
    }
    lua_call(L, n, 0);
  }
  /* The hook's arguments carry its taint too, as CallSandboxTainted's do. */
  const char *taint = lua_tostring(L, lua_upvalueindex(4));
  lua_pushvalue(L, lua_upvalueindex(3));
  for (int i = 1; i <= n; ++i) {
    lua_pushvalue(L, i);
  }
  lua_settoptaint(L, n, taint);
  const char *saved = lua_getstacktaint(L);
  lua_setstacktaint(L, taint);
  int err = lua_pcall(L, n, 0, 0);
  lua_setstacktaint(L, saved);
  if (err) {
    return lua_error(L);
  }
  return 0;
}

/*
 * WrapHook(hasOld, old, hook, taint) returns hooked_script over them, for
 * HookScript.
 */
static int wrap_hook(lua_State *L) {
  lua_settop(L, 4);
  lua_pushcclosure(L, hooked_script, 4);
  return 1;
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
  lua_pushcfunction(L, call_sandbox_tainted);
  lua_setfield(L, 3, "CallSandboxTainted");
  lua_pushcfunction(L, wrap_hook);
  lua_setfield(L, 3, "WrapHook");
  return 1;
}

int luaopen_wowless_modules_security(lua_State *L) {
  lua_pushcfunction(L, make_module);
  return 1;
}
