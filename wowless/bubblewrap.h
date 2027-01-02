#ifndef WOWLESS_BUBBLEWRAP_H
#define WOWLESS_BUBBLEWRAP_H

#include "lua.h"

/*
 * Wraps the function at the top of the stack in a bubblewrapper closure,
 * replacing it in-place. The resulting closure is a C function that handles
 * taint mode switching when called from sandbox (addon) code.
 */
void wowless_bubblewrap(lua_State *L);

/*
 * Calls the function at index 1, with the rest of the stack as its arguments,
 * in host taint mode, then restores sandbox taint mode and the stack taint.
 * While it runs, THETAINT is the caller's stack taint (nil if secure).
 * Leaves just the results on the stack and returns their count, or throws the
 * function's error. Also errors if not called from sandbox (RDRW)
 * taint mode, or if taint leaked out of the host call.
 */
int wowless_bubblewrap_call(lua_State *L);

/*
 * Like wowless_bubblewrap_call, but returns lua_pcall's status, and leaves the
 * function's error on top of the stack instead of throwing it.
 */
int wowless_bubblewrap_pcall(lua_State *L);

#endif /* WOWLESS_BUBBLEWRAP_H */
