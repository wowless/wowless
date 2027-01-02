#include "wowless/stubs.h"

#include "lauxlib.h"
#include "wowless/bubblewrap.h"
#include "wowless/luaobject.h"
#include "wowless/uiobject.h"

/*
 * Runs f, the body of a UI object method, in this frame, then raises the
 * pending error if there is one. The client prefixes the error with the
 * object and method, except for the few methods which pass NULL here.
 */
int wowless_call_method(lua_State *L, lua_CFunction f, const char *method) {
  int id = 0;
  if (lua_type(L, 1) == LUA_TTABLE) {
    lua_rawgeti(L, 1, 0);
    id = wowless_uiobject_getid(L, -1);
    lua_pop(L, 1);
  }
  int n = f(L);
  luaL_checkstack(L, 3, method);
  lua_rawgeti(L, lua_upvalueindex(1), 2);
  lua_rawgeti(L, -1, 1);
  if (lua_isnil(L, -1)) {
    lua_pop(L, 2);
    return n;
  }
  if (method) {
    lua_getfield(L, lua_upvalueindex(1), "RaisePendingMethodError");
    lua_pushinteger(L, id);
    lua_pushstring(L, method);
    lua_call(L, 2, 0);
  } else {
    lua_getfield(L, lua_upvalueindex(1), "RaiseUnprefixedPendingError");
    lua_call(L, 0, 0);
  }
  return luaL_error(L, "wowless bug: pending error not raised");
}

int wowless_impl_stub(lua_State *L) {
  lua_pushvalue(L, lua_upvalueindex(2));
  lua_insert(L, 1);
  if (wowless_bubblewrap_pcall(L) == 0) {
    return lua_gettop(L);
  }
  /* The function's own error replaces the pending one (client-verified). */
  lua_settaintmode(L, LUA_TAINTDISABLED);
  lua_rawgeti(L, lua_upvalueindex(1), 2);
  lua_pushnil(L);
  lua_rawseti(L, -2, 1);
  lua_pop(L, 1);
  lua_settaintmode(L, LUA_TAINTRDRW);
  return lua_error(L);
}

int wowless_impl_stub_nobubblewrap(lua_State *L) {
  lua_pushvalue(L, lua_upvalueindex(2));
  lua_insert(L, 1);
  lua_call(L, lua_gettop(L) - 1, LUA_MULTRET);
  return lua_gettop(L);
}

/*
 * Runs a nowrap impl (upvalue 2) after its genusage checks: a direct C call,
 * in this frame. Only valid for a C function that uses no upvalues, since
 * lua_upvalueindex would see this closure's upvalues instead of its own.
 */
int wowless_stdlib_stub(lua_State *L) {
  lua_CFunction f = lua_tocfunction(L, lua_upvalueindex(2));
  if (f == NULL || lua_getupvalue(L, lua_upvalueindex(2), 1) != NULL) {
    return luaL_error(
        L, "wowless_stdlib_stub: impl is not a C function without upvalues");
  }
  return f(L);
}

static void load_impl_data(lua_State *L, const struct wowless_impl_data *d) {
  if (luaL_loadbuffer(L, d->impl, d->impl_len, d->chunkname) != 0) {
    lua_error(L);
  }
  int nargs = 0;
  if (d->modules) {
    for (const char *const *m = d->modules; *m; m++, nargs++) {
      lua_getfield(L, 2, *m);
    }
  }
  if (d->sqls) {
    lua_getfield(L, 2, "sqls");
    int sqls_idx = lua_gettop(L);
    for (const char *const *s = d->sqls; *s; s++, nargs++) {
      lua_getfield(L, sqls_idx, *s);
    }
    lua_remove(L, sqls_idx);
  }
  lua_call(L, nargs, 1);
}

static void load_entry(lua_State *L, const struct wowless_stub_entry *e) {
  if (e->impldata) {
    load_impl_data(L, e->impldata);
    if (e->func) {
      lua_pushvalue(L, 1);
      lua_insert(L, -2);
      lua_pushcclosure(L, e->func, 2);
    }
  } else {
    lua_pushvalue(L, 1);
    lua_pushcclosure(L, e->func, 1);
  }
}

static void load_entries(lua_State *L, const struct wowless_stub_entry *e) {
  lua_newtable(L);
  lua_newtable(L);
  for (; e->name; e++) {
    load_entry(L, e);
    if (!e->secureonly) {
      lua_pushvalue(L, -1);
      lua_setfield(L, -4, e->name);
    }
    lua_setfield(L, -2, e->name);
  }
}

int wowless_outputtyperror(lua_State *L, int idx, const char *tname) {
  return wowless_outputerror(
      L, idx,
      lua_pushfstring(L, "%s expected, got %s", tname,
                      lua_typename(L, lua_type(L, idx))));
}

int wowless_outputerror(lua_State *L, int idx, const char *extramsg) {
  lua_Debug ar;
  const char *fname = "?";
  if (lua_getstack(L, 0, &ar)) {
    lua_getinfo(L, "n", &ar);
    if (ar.name) {
      fname = ar.name;
    }
  }
  return luaL_error(L, "bad return #%d from '%s' (%s)", idx, fname, extramsg);
}

void wowless_stub_log_extra_args(lua_State *L, const char *fname) {
  lua_Debug ar;
  const char *src = "?";
  int line = 0;
  if (lua_getstack(L, 1, &ar) && lua_getinfo(L, "Sl", &ar)) {
    src = ar.source + (ar.source[0] == '@' || ar.source[0] == '=');
    line = ar.currentline;
  }
  lua_getfield(L, lua_upvalueindex(1), "log");
  lua_pushinteger(L, 1);
  lua_pushfstring(L, "warning: too many arguments passed to %s at %s:%d", fname,
                  src, line);
  lua_call(L, 2, 0);
}

/*
 * Variant of load_entries that deduplicates closures via a func-ptr-keyed table
 * so that inherited methods share the same Lua function object across types.
 */
static void load_entries_dedup(lua_State *L, const struct wowless_stub_entry *e,
                               int dedup_idx) {
  lua_newtable(L); /* sandbox */
  for (; e->name; e++) {
    lua_pushlightuserdata(L, (void *)e->func);
    lua_rawget(L, dedup_idx);
    if (lua_isnil(L, -1)) {
      lua_pop(L, 1);
      load_entry(L, e);
      lua_pushlightuserdata(L, (void *)e->func);
      lua_pushvalue(L, -2); /* dup closure */
      lua_rawset(L, dedup_idx);
    }
    lua_setfield(L, -2, e->name); /* into sandbox */
  }
}

int wowless_load_luaobject_stubs(lua_State *L) {
  const struct wowless_luaobject_type_entry *spec =
      lua_touserdata(L, lua_upvalueindex(1));
  /* arg 1: modules, arg 2: luaobject module */
  lua_getfield(L, 1, "cgencode");
  lua_insert(L, 1);
  /* Stack: [cgencode=1, modules=2, luaobject=3] */
  lua_getfield(L, 3, "metatables");
  /* Stack: [cgencode=1, modules=2, luaobject=3, metatables=4] */
  lua_newtable(L); /* dedup=5 */
  lua_newtable(L); /* result=6 */
  for (const struct wowless_luaobject_type_entry *t = spec; t->type_name; t++) {
    load_entries_dedup(L, t->methods, 5); /* pushes methods=7 */
    wowless_luaobject_make_mt(L, 7, t->type_name);
    lua_rawseti(L, 4, t->type_id);
    lua_pop(L, 1); /* pop methods=7 */
    lua_newtable(L);
    lua_pushinteger(L, t->type_id);
    lua_setfield(L, -2, "typeid");
    lua_setfield(L, 6, t->type_name);
  }
  lua_remove(L, 5); /* remove dedup */
  return 1;
}

static int make_uiobject_method_stub(lua_State *L) {
  lua_CFunction fn = (lua_CFunction)lua_touserdata(L, lua_upvalueindex(1));
  lua_pushvalue(L, lua_upvalueindex(2)); /* cgencode */
  lua_pushcclosure(L, fn, 1);
  return 1;
}

static int make_uiobject_impl_stub(lua_State *L) {
  /* upvalues: 1=cgencode, 2=luafn, 3=fn ptr */
  lua_CFunction fn = (lua_CFunction)lua_touserdata(L, lua_upvalueindex(3));
  lua_pushvalue(L, lua_upvalueindex(1)); /* cgencode */
  lua_pushvalue(L, lua_upvalueindex(2)); /* luafn */
  lua_pushcclosure(L, fn, 2);
  return 1;
}

int wowless_load_uiobject_method_stubs(lua_State *L) {
  const struct wowless_uiobject_type_entry *spec =
      lua_touserdata(L, lua_upvalueindex(1));
  /* arg 1 is modules */
  lua_getfield(L, 1, "cgencode");
  lua_insert(L, 1);
  /* Stack: [cgencode=1, modules=2] */
  lua_newtable(L); /* sandbox result: [type][method] = factory */
  lua_newtable(L); /* host result: [type][method] = fn */
  for (const struct wowless_uiobject_type_entry *t = spec; t->type; t++) {
    lua_newtable(L); /* sandbox subtable at 5 */
    lua_newtable(L); /* host subtable at 6 */
    for (const struct wowless_uiobject_method_entry *e = t->methods; e->method;
         e++) {
      load_impl_data(L, e->host);
      if (e->sandbox_delegates_to_host) {
        lua_pushvalue(L, -1); /* dup luafn for host */
        lua_setfield(L, 6, e->method);
        lua_pushvalue(L, 1); /* cgencode */
        lua_insert(L, -2);   /* cgencode, luafn */
        lua_pushlightuserdata(L, (void *)e->func);
        lua_pushcclosure(L, make_uiobject_impl_stub, 3);
      } else {
        lua_setfield(L, 6, e->method);
        lua_pushlightuserdata(L, (void *)e->func);
        lua_pushvalue(L, 1); /* cgencode */
        lua_pushcclosure(L, make_uiobject_method_stub, 2);
      }
      lua_setfield(L, 5, e->method);
    }
    lua_setfield(L, 4, t->type); /* host[type] = host subtable */
    lua_setfield(L, 3, t->type); /* sandbox[type] = sandbox subtable */
  }
  return 2;
}

int wowless_load_eventcheck_stubs(lua_State *L) {
  const luaL_Reg *reg = lua_touserdata(L, lua_upvalueindex(1));
  /* arg 1 is modules; extract cgencode from it */
  lua_getfield(L, 1, "cgencode");
  lua_newtable(L);
  for (const luaL_Reg *r = reg; r->name; r++) {
    lua_pushvalue(L, 2);
    lua_pushcclosure(L, r->func, 1);
    lua_setfield(L, -2, r->name);
  }
  return 1;
}

int wowless_load_stubs(lua_State *L) {
  const struct wowless_stubs_spec *spec =
      lua_touserdata(L, lua_upvalueindex(1));
  lua_getfield(L, 1, "cgencode");
  lua_insert(L, 1);
  load_entries(L, spec->global);
  for (const struct wowless_ns_entry *ns = spec->ns; ns->ns; ns++) {
    load_entries(L, ns->entries);
    lua_setfield(L, -3, ns->ns);
    lua_pushnil(L);
    if (lua_next(L, -2)) {
      lua_pop(L, 2);
      lua_setfield(L, -3, ns->ns);
    } else {
      lua_pop(L, 1);
    }
  }
  return 2;
}
