#include "lauxlib.h"
#include "lua.h"
#include "luaconf.h"
#include "lualib.h"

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
    {"secureget", wowless_secure_secureget},
    {NULL,        NULL                    }
};

int luaopen_wowless_secure(lua_State *L) {
  lua_newtable(L);
  luaL_register(L, NULL, securelib);
  return 1;
}
