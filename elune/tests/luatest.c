/*
** elune tests
**
** Licensed under the terms of the MIT License; see full copyright information
** in the "LICENSE" file or at <http://www.lua.org/license.html>
*/

#include <acutest.h>
#include <string.h>

#include "lauxlib.h"
#include "lua.h"
#include "lualib.h"

static int luatest_panichandler(lua_State *L) {
  acutest_check_(0, __FILE__, __LINE__, "lua panic");
  acutest_message_("%s", luaL_optstring(L, -1, "<unknown error>"));
  lua_close(L);
  acutest_abort_();
  return 0; /* unreachable */
}

static lua_State *luatest_newstate(void) {
  lua_State *L = luaL_newstate();
  lua_setprofilingenabled(L, 1);
  lua_settaintmode(L, LUA_TAINTRDRW);
  lua_atpanic(L, luatest_panichandler);
  return L;
}

/*
** C API Test Cases
*/

static void f_protecttaint_normal(lua_State *L, void *ud) {
  lua_setstacktaint(L, (const char *)ud);
  lua_pushliteral(L, "test");
}

static void test_protecttaint_secure_normal(void) {
  lua_State *L = luatest_newstate();
  lua_protecttaint(L, &f_protecttaint_normal, NULL);
  TEST_CHECK((luaL_issecure(L)));
  TEST_CHECK((luaL_issecurevalue(L, -1)));
  lua_close(L);
}

static void test_protecttaint_tainted_normal(void) {
  lua_State *L = luatest_newstate();
  lua_protecttaint(L, &f_protecttaint_normal, LUA_FORCEINSECURE_TAINT);
  TEST_CHECK((!luaL_issecure(L)));
  TEST_CHECK((!luaL_issecurevalue(L, -1)));
  lua_close(L);
}

static void f_protecttaint_error(lua_State *L, void *ud) {
  lua_setstacktaint(L, (const char *)ud);
  lua_pushliteral(L, "error");
  lua_error(L);
}

static int f_protecttaint_inner(lua_State *L) {
  lua_protecttaint(L, &f_protecttaint_error, lua_touserdata(L, 1));
  return 0;
}

static void test_protecttaint_secure_error(void) {
  int status;

  lua_State *L = luatest_newstate(); /* start secure */
  status = lua_cpcall(L, &f_protecttaint_inner, LUA_FORCEINSECURE_TAINT);
  TEST_CHECK((status != 0));
  TEST_CHECK((luaL_issecure(L)));
  lua_close(L);
}

static void test_protecttaint_tainted_error(void) {
  int status;

  lua_State *L = luatest_newstate();
  lua_setstacktaint(L, LUA_FORCEINSECURE_TAINT); /* start tainted */
  status = lua_cpcall(L, &f_protecttaint_inner, NULL);
  TEST_CHECK((status != 0));
  TEST_CHECK((!luaL_issecure(L)));
  lua_close(L);
}

/*
 * The test_taint_* tests are wowless additions. They give each source of taint
 * its own name, to tell which one wins. Those that upstream fails are marked as
 * divergences.
 */

static int sametaint(const char *a, const char *b) {
  return a == NULL || b == NULL ? a == b : strcmp(a, b) == 0;
}

static void test_taint_last_read_wins(void) {
  lua_State *L = luatest_newstate();
  lua_pushliteral(L, "a");
  lua_setvaluetaint(L, 1, "AddonA");
  lua_pushliteral(L, "b");
  lua_setvaluetaint(L, 2, "AddonB");
  lua_pushvalue(L, 1);
  TEST_CHECK((sametaint(lua_getstacktaint(L), "AddonA")));
  lua_pushvalue(L, 2);
  TEST_CHECK((sametaint(lua_getstacktaint(L), "AddonB")));
  lua_close(L);
}

static int f_getstacktaint(lua_State *L) {
  lua_pushstring(L, lua_getstacktaint(L));
  return 1;
}

/*
 * WOWLESS DIVERGENCE FROM UPSTREAM ELUNE -- keep when merging upstream.
 *
 * Upstream's closure takes the taint of the value it reads after calling a C
 * function or a metamethod. See restorefixedtaint in ldo.c.
 */
static void test_taint_closure_keeps_own(void) {
  /* Each reads a value with another taint after a call. */
  static const char *const calls[] = {
      "",
      "cfunction()",
      "pcall(cfunction)",
      "luafunction()",
      "local _ = setmetatable({}, {__index = cfunction}).x",
      "local _ = setmetatable({}, {__index = luafunction}).x",
  };
  for (size_t i = 0; i < sizeof(calls) / sizeof(*calls); ++i) {
    lua_State *L = luatest_newstate();
    luaL_openlibs(L);
    lua_pushcfunction(L, f_getstacktaint);
    lua_setglobal(L, "cfunction");
    TEST_ASSERT((luaL_loadstring(L, "local x = {}") == 0));
    lua_setobjecttaint(L, 1, "Other");
    lua_setglobal(L, "luafunction");
    lua_pushfstring(L,
                    "local value = ... %s local copy = value "
                    "return cfunction()",
                    calls[i]);
    TEST_ASSERT((luaL_loadstring(L, lua_tostring(L, 1)) == 0));
    lua_setobjecttaint(L, 2, "Owner");
    lua_pushliteral(L, "value");
    lua_setvaluetaint(L, 3, "Value");
    lua_setstacktaint(L, "Caller");
    TEST_ASSERT((lua_pcall(L, 1, 1, 0) == LUA_OK));
    TEST_CHECK((sametaint(lua_tostring(L, 2), "Owner")));
    TEST_MSG("%s: %s", calls[i], luaL_optstring(L, 2, "secure"));
    lua_close(L);
  }
}

static void test_taint_secure_takes_last_read(void) {
  /* A secure closure called by Caller, with a callback owned by Callback. */
  static const struct {
    const char *code;
    const char *expected;
  } cases[] = {
      {"",                                          "Caller"  },
      {"local copy = value",                        "Value"   },
      {"callback() local copy = value",             "Value"   },
      {"if callback() then end",                    "Callback"},
      {"local copy = value if callback() then end", "Callback"},
  };
  for (size_t i = 0; i < sizeof(cases) / sizeof(*cases); ++i) {
    lua_State *L = luatest_newstate();
    luaL_openlibs(L);
    lua_pushcfunction(L, f_getstacktaint);
    lua_setglobal(L, "cfunction");
    TEST_ASSERT((luaL_loadstring(L, "return {}") == 0));
    lua_setobjecttaint(L, 1, "Callback");
    lua_setglobal(L, "callback");
    lua_pushliteral(L, "value");
    lua_setvaluetaint(L, 1, "Value");
    lua_setglobal(L, "value");
    lua_pushfstring(L, "%s return cfunction()", cases[i].code);
    TEST_ASSERT((luaL_loadstring(L, lua_tostring(L, 1)) == 0));
    lua_setstacktaint(L, "Caller");
    TEST_ASSERT((lua_pcall(L, 0, 1, 0) == LUA_OK));
    TEST_CHECK((sametaint(lua_tostring(L, 2), cases[i].expected)));
    TEST_MSG("%s: %s", cases[i].code, luaL_optstring(L, 2, "secure"));
    lua_close(L);
  }
}

/* Stores the taint it runs with in the global named by its upvalue. */
static int f_recordstacktaint(lua_State *L) {
  lua_pushstring(L, lua_getstacktaint(L));
  lua_setglobal(L, lua_tostring(L, lua_upvalueindex(1)));
  return 0;
}

static void pushrecorder(lua_State *L, const char *name, const char *taint) {
  lua_pushstring(L, name);
  lua_pushcclosure(L, f_recordstacktaint, 1);
  lua_setvaluetaint(L, -1, taint);
}

/*
 * WOWLESS DIVERGENCE FROM UPSTREAM ELUNE -- keep when merging upstream.
 *
 * Upstream lets the last argument's taint win over a tainted function's, and
 * gives the hook the installer's taint even if it has its own. See
 * pushhookcall in lauxlib.c and luaB_hooksecurefunc in lbaselib.c.
 *
 * Every case is confirmed by the client. What it does when secure code hooks a
 * tainted original is unknown, so there is no case for that.
 */
static void test_taint_hooksecurefunc(void) {
  static const struct {
    const char *installer;
    const char *originaltaint; /* of the function value */
    const char *hooktaint;     /* of the function value */
    int nargs;
    const char *original;
    const char *hook;
  } cases[] = {
      {NULL,        NULL,       NULL,   0, "Caller",   "Caller"   },
      {NULL,        NULL,       NULL,   2, "Arg2",     "Arg2"     },
      {"Installer", NULL,       "Hook", 0, "Caller",   "Hook"     },
      {"Installer", NULL,       "Hook", 2, "Arg2",     "Hook"     },
      {"Installer", "Original", NULL,   0, "Original", "Installer"},
      {"Installer", "Original", NULL,   2, "Original", "Installer"},
      {"Installer", "Original", "Hook", 0, "Original", "Hook"     },
      {"Installer", "Original", "Hook", 2, "Original", "Hook"     },
  };
  for (size_t i = 0; i < sizeof(cases) / sizeof(*cases); ++i) {
    lua_State *L = luatest_newstate();
    luaL_openlibs(L);
    pushrecorder(L, "original", cases[i].originaltaint);
    lua_setglobal(L, "f");
    lua_getglobal(L, "hooksecurefunc");
    /* Without a table, making room for one taints a clean hook. */
    lua_pushvalue(L, LUA_GLOBALSINDEX);
    lua_pushliteral(L, "f");
    pushrecorder(L, "hook", cases[i].hooktaint);
    lua_setstacktaint(L, cases[i].installer);
    TEST_ASSERT((lua_pcall(L, 3, 0, 0) == LUA_OK));
    lua_setstacktaint(L, NULL);
    lua_getglobal(L, "f");
    lua_newtable(L);
    lua_setvaluetaint(L, -1, "Arg1");
    lua_newtable(L);
    lua_setvaluetaint(L, -1, "Arg2");
    lua_settop(L, 1 + cases[i].nargs);
    lua_setstacktaint(L, "Caller");
    TEST_ASSERT((lua_pcall(L, cases[i].nargs, 0, 0) == LUA_OK));
    /* The caller ends up with the original's taint, never the hook's. */
    TEST_CHECK((sametaint(lua_getstacktaint(L), cases[i].original)));
    TEST_MSG("case %d: caller %s", (int)i,
             lua_getstacktaint(L) ? lua_getstacktaint(L) : "secure");
    lua_setstacktaint(L, NULL);
    lua_getglobal(L, "original");
    TEST_CHECK((sametaint(lua_tostring(L, 1), cases[i].original)));
    TEST_MSG("case %d: original %s", (int)i, luaL_optstring(L, 1, "secure"));
    lua_getglobal(L, "hook");
    TEST_CHECK((sametaint(lua_tostring(L, 2), cases[i].hook)));
    TEST_MSG("case %d: hook %s", (int)i, luaL_optstring(L, 2, "secure"));
    lua_close(L);
  }
}

/*
 * WOWLESS DIVERGENCE FROM UPSTREAM ELUNE -- keep when merging upstream.
 *
 * Upstream has no lua_taintstackfrom.
 */
static void test_taintstackfrom(void) {
  static const struct {
    const char *label;
    const char *stack;
    const char *value;
    const char *expected;
  } cases[] = {
      {"secure stack, secure value",   NULL,    NULL,    NULL   },
      {"secure stack, tainted value",  NULL,    "Value", "Value"},
      {"tainted stack, secure value",  "Stack", NULL,    "Stack"},
      {"tainted stack, tainted value", "Stack", "Value", "Value"},
  };
  for (size_t i = 0; i < sizeof(cases) / sizeof(*cases); ++i) {
    lua_State *L = luatest_newstate();
    lua_pushnil(L);
    lua_setvaluetaint(L, -1, cases[i].value);
    lua_pushnil(L); /* not read */
    lua_setvaluetaint(L, -1, "Top");
    lua_setstacktaint(L, cases[i].stack);
    lua_taintstackfrom(L, 1);
    TEST_CHECK((sametaint(lua_getstacktaint(L), cases[i].expected)));
    TEST_MSG("%s: %s", cases[i].label,
             lua_getstacktaint(L) ? lua_getstacktaint(L) : "secure");
    TEST_CHECK((lua_gettop(L) == 2));
    TEST_MSG("%s: top %d", cases[i].label, lua_gettop(L));
    lua_close(L);
  }
}

/* Pushes the numbers from 1 to n. */
static void pushrange(lua_State *L, int n) {
  lua_growstack(L, n);
  for (int i = 1; i <= n; ++i) {
    lua_pushinteger(L, i);
  }
}

static int isrange(lua_State *L, int n) {
  if (lua_gettop(L) != n) {
    return 0;
  }
  for (int i = 1; i <= n; ++i) {
    if (lua_tointeger(L, i) != i) {
      return 0;
    }
  }
  return 1;
}

/* Upvalues: a table to count good calls in, expected arguments, results. */
static int f_manyvalues(lua_State *L) {
  int nresults = (int)lua_tointeger(L, lua_upvalueindex(3));
  if (isrange(L, (int)lua_tointeger(L, lua_upvalueindex(2)))) {
    lua_pushinteger(L, (int)lua_objlen(L, lua_upvalueindex(1)) + 1);
    lua_pushboolean(L, 1);
    lua_rawset(L, lua_upvalueindex(1));
  }
  pushrange(L, nresults);
  return nresults;
}

/*
 * WOWLESS DIVERGENCE FROM UPSTREAM ELUNE -- keep when merging upstream.
 *
 * Upstream's hooks write past the end of the stack when their values don't fit
 * in LUAI_MAXCSTACK. The client's pass every value on.
 */
static void test_securehook_many_values(void) {
  static const struct {
    int nargs;
    int nresults;
  } cases[] = {
      {4000,  0    },
      {5000,  7990 },
      {20000, 20000},
  };
  for (size_t i = 0; i < sizeof(cases) / sizeof(*cases); ++i) {
    lua_State *L = luatest_newstate();
    lua_newtable(L);
    lua_setglobal(L, "calls");
    for (int hook = 0; hook <= 1; ++hook) {
      lua_getglobal(L, "calls");
      lua_pushinteger(L, cases[i].nargs);
      lua_pushinteger(L, hook ? 0 : cases[i].nresults);
      lua_pushcclosure(L, f_manyvalues, 3);
    }
    luaL_createsecurehook(L);
    pushrange(L, cases[i].nargs);
    TEST_CHECK((lua_pcall(L, cases[i].nargs, LUA_MULTRET, 0) == LUA_OK));
    TEST_CHECK((isrange(L, cases[i].nresults)));
    TEST_MSG("case %d: %d results", (int)i, lua_gettop(L));
    lua_settop(L, 0);
    lua_getglobal(L, "calls");
    TEST_CHECK((lua_objlen(L, 1) == 2));
    TEST_MSG("case %d: %d good calls", (int)i, (int)lua_objlen(L, 1));
    lua_close(L);
  }
}

static int f_freezetable(lua_State *L) {
  lua_freezetable(L, 1);
  return 0;
}

static void test_freezetable_secure_table(void) {
  lua_State *L = luatest_newstate();
  lua_newtable(L);
  TEST_CHECK((!lua_isfrozen(L, 1)));
  lua_freezetable(L, 1);
  TEST_CHECK((lua_isfrozen(L, 1)));
  lua_close(L);
}

static void test_freezetable_secure_caller(void) {
  lua_State *L = luatest_newstate();
  lua_setnewobjecttaint(L, "AddonA");
  lua_newtable(L);
  lua_setnewobjecttaint(L, NULL);
  lua_freezetable(L, 1);
  TEST_CHECK((lua_isfrozen(L, 1)));
  lua_close(L);
}

static void test_freezetable_same_owner(void) {
  lua_State *L = luatest_newstate();
  lua_setnewobjecttaint(L, "AddonA");
  lua_newtable(L);
  lua_setnewobjecttaint(L, NULL);
  lua_setstacktaint(L, "AddonA");
  lua_freezetable(L, 1);
  TEST_CHECK((lua_isfrozen(L, 1)));
  lua_close(L);
}

static void test_freezetable_tainted_caller_secure_table(void) {
  lua_State *L = luatest_newstate();
  lua_newtable(L);
  lua_pushcfunction(L, &f_freezetable);
  lua_pushvalue(L, 1);
  lua_setstacktaint(L, "AddonA");
  const int status = lua_pcall(L, 1, 0, 0);
  TEST_CHECK((status != 0));
  TEST_CHECK((!lua_isfrozen(L, 1)));
  lua_close(L);
}

static void test_freezetable_different_owner(void) {
  lua_State *L = luatest_newstate();
  lua_setnewobjecttaint(L, "AddonA");
  lua_newtable(L);
  lua_setnewobjecttaint(L, NULL);
  lua_pushcfunction(L, &f_freezetable);
  lua_pushvalue(L, 1);
  lua_setstacktaint(L, "AddonB");
  const int status = lua_pcall(L, 1, 0, 0);
  TEST_CHECK((status != 0));
  TEST_CHECK((!lua_isfrozen(L, 1)));
  lua_close(L);
}

static void test_securecopy_taint_isolation(void) {
  for (int insecure = 0; insecure <= 1; ++insecure) {
    lua_State *L = luatest_newstate();

    /* Mix secure entries, different addon taints, a nested table and a
     * tainted hash key so traversal cannot rely on one uniform owner. */
    lua_newtable(L);
    lua_pushliteral(L, "secure");
    lua_rawseti(L, 1, 1);
    lua_setstacktaint(L, "AddonA");
    lua_pushliteral(L, "first");
    lua_rawseti(L, 1, 2);
    lua_setstacktaint(L, "AddonB");
    lua_newtable(L);
    lua_pushliteral(L, "nested");
    lua_rawseti(L, 2, 1);
    lua_rawseti(L, 1, 3);
    lua_pushliteral(L, "key");
    lua_pushboolean(L, 1);
    lua_rawset(L, 1);
    lua_setstacktaint(L, insecure ? "Caller" : NULL);

    /* Copying preserves the entry context and pushes one new table. */
    luaL_securecopy(L, 1, NULL);
    TEST_CHECK((lua_gettop(L) == 2));
    TEST_CHECK((luaL_issecure(L) == !insecure));
    TEST_CHECK((luaL_issecureobject(L, 2) == !insecure));

    /* Every copied value and nested allocation receives caller taint,
     * regardless of taint encountered while reading another entry. */
    for (int index = 1; index <= 3; ++index) {
      lua_rawgeti(L, 2, index);
      const char *taint = lua_getvaluetaint(L, -1);
      TEST_CHECK(
          (insecure ? taint && strcmp(taint, "Caller") == 0 : taint == NULL));
      if (index == 3) {
        TEST_CHECK((luaL_issecureobject(L, -1) == !insecure));
        lua_rawgeti(L, -1, 1);
        taint = lua_getvaluetaint(L, -1);
        TEST_CHECK(
            (insecure ? taint && strcmp(taint, "Caller") == 0 : taint == NULL));
        lua_pop(L, 1);
      }
      lua_pop(L, 1);
    }

    /* Keys follow the same rule, and reading the completed copy must
     * not expose any of the original addon taints. */
    lua_pushnil(L);
    while (lua_next(L, 2)) {
      const char *taint = lua_getvaluetaint(L, -2);
      TEST_CHECK(
          (insecure ? taint && strcmp(taint, "Caller") == 0 : taint == NULL));
      lua_pop(L, 1);
    }
    TEST_CHECK((luaL_issecure(L) == !insecure));
    lua_close(L);
  }
}

static int f_securecopy_callback(lua_State *L) {
  /* The captured value taint, not function ownership, controls entry.
   * A different taint acquired during execution must propagate out. */
  const char *taint = lua_getstacktaint(L);
  TEST_CHECK((taint && strcmp(taint, "AddonA") == 0));
  lua_setstacktaint(L, "AddonB");
  if (lua_toboolean(L, 1)) {
    lua_pushliteral(L, "callback error");
    return lua_error(L);
  }
  lua_pushboolean(L, 1);
  return 1;
}

static void test_securecopy_function_taint(void) {
  lua_State *L = luatest_newstate();

  /* Deliberately separate value taint from function ownership. */
  lua_setstacktaint(L, "AddonA");
  lua_pushcfunction(L, f_securecopy_callback);
  lua_setobjecttaint(L, 1, "DifferentOwner");
  lua_setstacktaint(L, NULL);

  /* Copying creates an unowned wrapper with a secure result value. */
  luaL_securecopy(L, 1, NULL);
  TEST_CHECK((luaL_issecureobject(L, 2)));
  TEST_CHECK((luaL_issecurevalue(L, 2)));
  TEST_CHECK((!lua_rawequal(L, 1, 2)));

  /* A normal return retains the callee's taint on both execution and
   * the returned value; the wrapper is not a secure call barrier. */
  const int status = lua_pcall(L, 0, 1, 0);
  TEST_CHECK((status == LUA_OK));
  TEST_CHECK((!luaL_issecure(L)));
  TEST_CHECK((lua_toboolean(L, -1)));
  const char *taint = lua_getvaluetaint(L, -1);
  TEST_CHECK((taint && strcmp(taint, "AddonB") == 0));
  lua_pop(L, 1);

  /* Errors also retain callee taint rather than being retagged by the
   * wrapper. Reset the caller before creating a fresh wrapper. */
  lua_setstacktaint(L, NULL);
  luaL_securecopy(L, 1, NULL);
  lua_pushboolean(L, 1);
  TEST_CHECK((lua_pcall(L, 1, 1, 0) == LUA_ERRRUN));
  TEST_CHECK((!luaL_issecure(L)));
  taint = lua_getvaluetaint(L, -1);
  TEST_CHECK((taint && strcmp(taint, "AddonB") == 0));
  lua_close(L);
}

static void test_securecopy_trusted_function(void) {
  lua_State *L = luatest_newstate();

  /* An untainted function value stays identical even for an insecure
   * caller; only the copied value receives caller taint. */
  lua_pushcfunction(L, f_securecopy_callback);
  lua_setstacktaint(L, "Caller");
  luaL_securecopy(L, 1, NULL);
  TEST_CHECK((lua_rawequal(L, 1, 2)));
  TEST_CHECK((luaL_issecureobject(L, 2)));
  const char *taint = lua_getvaluetaint(L, 2);
  TEST_CHECK((taint && strcmp(taint, "Caller") == 0));
  lua_pop(L, 1);

  /* Object ownership alone must not cause an untainted value to wrap. */
  lua_setobjecttaint(L, 1, "OwnedFunction");
  luaL_securecopy(L, 1, NULL);
  TEST_CHECK((lua_rawequal(L, 1, 2)));
  TEST_CHECK((strcmp(lua_getobjecttaint(L, 2), "OwnedFunction") == 0));
  lua_close(L);
}

static int f_securecopy_default(lua_State *L) {
  luaL_securecopy(L, 1, NULL);
  return 1;
}

static void test_securecopy_script_objects(void) {
  lua_State *L = luatest_newstate();

  /* A raw light userdata at key 0 marks an opaque script object.
   * Default copying rejects it; permission preserves its identity. */
  lua_newtable(L);
  lua_pushlightuserdata(L, L);
  lua_rawseti(L, 1, 0);
  lua_pushcfunction(L, f_securecopy_default);
  lua_pushvalue(L, 1);
  TEST_CHECK((lua_pcall(L, 1, 1, 0) == LUA_ERRRUN));
  lua_pop(L, 1);
  const luaL_SecureCopyOptions options = {100, 1, 1};
  luaL_securecopy(L, 1, &options);
  TEST_CHECK((lua_rawequal(L, 1, 2)));
  lua_pop(L, 1);

  /* The same permission applies when the object occurs as both a key
   * and a value inside an otherwise ordinary copied table. */
  lua_newtable(L);
  lua_pushvalue(L, 1);
  lua_pushvalue(L, 1);
  lua_rawset(L, 2);
  luaL_securecopy(L, 2, &options);
  lua_pushvalue(L, 1);
  lua_rawget(L, 3);
  TEST_CHECK((lua_rawequal(L, 1, -1)));
  lua_pop(L, 1);
  lua_pushcfunction(L, f_securecopy_default);
  lua_pushvalue(L, 2);
  TEST_CHECK((lua_pcall(L, 1, 1, 0) == LUA_ERRRUN));
  lua_pop(L, 1);

  /*
   * WOWLESS DIVERGENCE FROM UPSTREAM ELUNE -- keep when merging upstream.
   *
   * Full userdata at key 0 marks a script object too, because that is what
   * wowless frames hold there. See aux_securecopyvalue in lauxlib.c.
   * Upstream instead copies the enclosing table normally.
   */
  lua_newtable(L);
  lua_newuserdata(L, 1);
  lua_rawseti(L, -2, 0);
  const int source = lua_gettop(L);
  lua_pushcfunction(L, f_securecopy_default);
  lua_pushvalue(L, source);
  TEST_CHECK((lua_pcall(L, 1, 1, 0) == LUA_ERRRUN));
  lua_pop(L, 1);
  luaL_securecopy(L, source, &options);
  TEST_CHECK((lua_rawequal(L, source, -1)));
  lua_close(L);
}

static void test_securecopy_error_taint(void) {
  lua_State *L = luatest_newstate();

  /* Traversal reads a tainted entry before rejecting its script object. */
  lua_setstacktaint(L, "AddonA");
  lua_newtable(L);
  lua_newtable(L);
  lua_pushlightuserdata(L, L);
  lua_rawseti(L, 2, 0);
  lua_rawseti(L, 1, 1);
  lua_setstacktaint(L, NULL);
  lua_pushcfunction(L, f_securecopy_default);
  lua_pushvalue(L, 1);

  /* Pushing the tainted source already taints setup. Clear that taint
   * immediately before calling to isolate the traversal error path. */
  lua_setstacktaint(L, NULL);
  TEST_CHECK((lua_pcall(L, 1, 1, 0) == LUA_ERRRUN));
  TEST_CHECK((luaL_issecure(L)));
  lua_close(L);
}

static void test_securecopy_deep_graph(void) {
  lua_State *L = luatest_newstate();

  /* Build the documented 100-table boundary without recursive setup.
   * These deep-copy probes are native-only: they crashed the client. */
  lua_newtable(L);
  lua_pushvalue(L, 1);
  for (int depth = 1; depth < 100; ++depth) {
    lua_newtable(L);
    lua_pushvalue(L, -1);
    lua_rawseti(L, -3, 1);
    lua_remove(L, -2);
  }
  lua_pop(L, 1);

  /* The boundary copy succeeds and contains every nested table. */
  luaL_securecopy(L, 1, NULL);
  TEST_CHECK((lua_gettop(L) == 2));
  TEST_CHECK((!lua_rawequal(L, 1, 2)));
  lua_pushvalue(L, 2);
  for (int depth = 1; depth < 100; ++depth) {
    lua_rawgeti(L, -1, 1);
    lua_remove(L, -2);
    TEST_CHECK((lua_istable(L, -1)));
  }
  lua_pop(L, 2);

  /* Adding one enclosing table exceeds the default limit and must
   * produce a Lua error rather than a native stack assertion. */
  lua_newtable(L);
  lua_pushvalue(L, 1);
  lua_rawseti(L, 2, 1);
  lua_pushcfunction(L, f_securecopy_default);
  lua_pushvalue(L, 2);
  TEST_CHECK((lua_pcall(L, 1, 1, 0) == LUA_ERRRUN));
  lua_close(L);
}

static void test_objectname_stack(void) {
  /* Naming consumes only the name; lookup pushes only registered names.
   * Negative indices must continue to identify the original userdata. */

  lua_State *L = luatest_newstate();
  lua_newuserdata(L, 1);
  TEST_CHECK((luaL_getobjectname(L, -1) == 0));
  TEST_CHECK((lua_gettop(L) == 1));

  lua_pushnil(L);
  luaL_setobjectname(L, -2);
  TEST_CHECK((lua_gettop(L) == 1));

  lua_pushliteral(L, "TestFrame");
  luaL_setobjectname(L, -2);
  TEST_CHECK((lua_gettop(L) == 1));
  TEST_ASSERT((luaL_getobjectname(L, -1) == 1));
  TEST_CHECK((lua_gettop(L) == 2));
  TEST_CHECK((strcmp(lua_tostring(L, -1), "TestFrame") == 0));

  lua_pop(L, 1);
  lua_pushnil(L);
  luaL_setobjectname(L, -2);
  TEST_CHECK((luaL_getobjectname(L, -1) == 0));
  TEST_CHECK((lua_gettop(L) == 1));

  lua_close(L);
}

/*
** Scripted Test Cases
*/

static int luatest_errorhandler(lua_State *L) {
  acutest_check_(0, __FILE__, __LINE__, "error handler");
  luaL_traceback(L, L, lua_tostring(L, 1), 2);
  acutest_message_("%s", lua_tostring(L, -1));
  return 0;
}

static int luatest_case(lua_State *L) {
  acutest_case_("%s", luaL_checkstring(L, 1));
  lua_pushcclosure(L, &luatest_errorhandler, 0);
  lua_replace(L, LUA_ERRORHANDLERINDEX);
  luaL_securecall(L, 0, 0, LUA_ERRORHANDLERINDEX);
  return 0;
}

static void test_scriptcases(void) {
  lua_State *L = luatest_newstate();
  luaL_openlibs(L);

  /* Register the synthetic frame's userdata before exposing it to Lua.
   * Setting its name consumes the string, leaving the userdata to publish. */
  lua_newuserdata(L, 0);
  lua_pushliteral(L, "TestFrame");
  luaL_setobjectname(L, -2);
  lua_setglobal(L, "TestFrameUserdata");

  /* Add custom test case registration function to environment. */
  lua_pushcclosure(L, &luatest_case, 0);
  lua_setfield(L, LUA_GLOBALSINDEX, "case");

  if (!TEST_CHECK((luaL_dofile(L, "luatest_scriptcases.lua") == 0))) {
    TEST_MSG("%s", (luaL_optstring(L, -1, "<unknown script error>")));
  }

  lua_close(L);
}

static void test_coroutinescriptcases(void) {
  lua_State *L = luatest_newstate();
  luaL_openlibs(L);

  /* Add custom test case registration function to environment. */
  lua_pushcclosure(L, &luatest_case, 0);
  lua_setfield(L, LUA_GLOBALSINDEX, "case");

  if (!TEST_CHECK((luaL_dofile(L, "luatest_coroutine.lua") == 0))) {
    TEST_MSG("%s", (luaL_optstring(L, -1, "<unknown script error>")));
  }

  lua_close(L);
}

static void test_objectnamescriptcases(void) {
  /* Elune-only naming tests also exercise native pointers as table keys. */
  lua_State *L = luatest_newstate();
  luaL_openlibs(L);
  lua_pushcfunction(L, luatest_case);
  lua_setglobal(L, "case");
  lua_pushlightuserdata(L, L);
  lua_setglobal(L, "testlightuserdata");

  if (!TEST_CHECK((luaL_dofile(L, "luatest_objectnames.lua") == 0))) {
    TEST_MSG("%s", (luaL_optstring(L, -1, "<unknown script error>")));
  }
  lua_close(L);
}

/*
** Test Case Registration
*/

TEST_LIST = {
    {"object names: C API stack effects",                                   test_objectname_stack     },
    {"object name script tests",                                            test_objectnamescriptcases},
    {"luaL_securecopy: table visits preserve caller taint independently",
     test_securecopy_taint_isolation                                                                  },
    {"luaL_securecopy: wrappers propagate original value and call taint",
     test_securecopy_function_taint                                                                   },
    {"luaL_securecopy: trusted functions retain identity",
     test_securecopy_trusted_function                                                                 },
    {"luaL_securecopy: synthetic script objects require permission",
     test_securecopy_script_objects                                                                   },
    {"luaL_securecopy: traversal errors restore caller taint",
     test_securecopy_error_taint                                                                      },
    {"luaL_securecopy: deep graphs respect the default depth limit safely",
     test_securecopy_deep_graph                                                                       },
    {"lua_freezetable: secure table can be frozen",
     test_freezetable_secure_table                                                                    },
    {"lua_freezetable: secure caller can freeze addon table",
     test_freezetable_secure_caller                                                                   },
    {"lua_freezetable: addon can freeze its own table",
     test_freezetable_same_owner                                                                      },
    {"lua_freezetable: tainted caller cannot freeze secure table",
     test_freezetable_tainted_caller_secure_table                                                     },
    {"lua_freezetable: addon cannot freeze another addon's table",
     test_freezetable_different_owner                                                                 },
    {"lua_protecttaint: stack remains secure after call",
     test_protecttaint_secure_normal                                                                  },
    {"lua_protecttaint: stack remains tainted after call",
     test_protecttaint_tainted_normal                                                                 },
    {"lua_protecttaint: stack restored to secure on error",
     test_protecttaint_secure_error                                                                   },
    {"lua_protecttaint: stack restored to tainted on error",
     test_protecttaint_tainted_error                                                                  },
    {"taint: the last tainted read wins",                                   test_taint_last_read_wins },
    {"taint: a secure closure takes the last taint it reads",
     test_taint_secure_takes_last_read                                                                },
    {"taint: a tainted closure keeps its own taint",
     test_taint_closure_keeps_own                                                                     },
    {"taint: hooksecurefunc calls functions with their own taint",
     test_taint_hooksecurefunc                                                                        },
    {"lua_taintstackfrom",                                                  test_taintstackfrom       },
    {"hooks: every argument and result is passed on",
     test_securehook_many_values                                                                      },
    {"scripted test cases",                                                 test_scriptcases          },
    {"coroutine script tests",                                              test_coroutinescriptcases },
    /* clang-format off */
    { NULL, NULL },
    /* clang-format on */
};
