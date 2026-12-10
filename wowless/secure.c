#include "lauxlib.h"
#include "lua.h"
#include "luaconf.h"
#include "lualib.h"

/*
 * securecallfunction(fn, ...) calls fn(...) securely.
 * Stack on entry: fn(1), args(2..n)
 */
static int wowless_secure_securecallfunction(lua_State *L) {
  if (lua_gettop(L) == 0) {
    lua_pushnil(L);
  }
  luaL_securecall(L, lua_gettop(L) - 1, LUA_MULTRET, LUA_ERRORHANDLERINDEX);
  return lua_gettop(L);
}

/*
 * securecallmethod(obj, method, ...) calls obj:method(...) securely.
 * Stack on entry: obj(1), method(2), args(3..n)
 */
static int wowless_secure_securecallmethod(lua_State *L) {
  lua_getfield(L, 1, luaL_checkstring(L, 2)); /* push obj[method] */
  lua_insert(L, 1); /* move fn to index 1: fn, obj, method, args */
  lua_remove(L, 3); /* remove method: fn, obj, args */
  luaL_securecall(L, (lua_gettop(L) - 1), LUA_MULTRET, LUA_ERRORHANDLERINDEX);
  return lua_gettop(L);
}

static int wowless_secure_rawget(lua_State *L) {
  lua_settop(L, 2);
  lua_rawget(L, 1);
  return 1;
}

/*
 * secureget(table, key) returns rawget(table, key), called securely.
 * Stack on entry: table(1), key(2)
 */
static int wowless_secure_secureget(lua_State *L) {
  lua_settop(L, 2);
  lua_pushcfunction(L, wowless_secure_rawget);
  lua_insert(L, 1);
  luaL_securecall(L, 2, 1, LUA_ERRORHANDLERINDEX);
  return 1;
}

static struct luaL_Reg securelib[] = {
    {"securecallfunction", wowless_secure_securecallfunction},
    {"securecallmethod",   wowless_secure_securecallmethod  },
    {"secureget",          wowless_secure_secureget         },
    {NULL,                 NULL                             }
};

int luaopen_wowless_secure(lua_State *L) {
  lua_newtable(L);
  luaL_register(L, NULL, securelib);
  return 1;
}
