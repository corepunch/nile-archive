/* Private bindings for Bellmere's iOS target. Swift copies text before it suspends. */
#include <stdbool.h>
#include <stdint.h>

void bellmere_store_start(void);
int32_t bellmere_store_balance(void);
bool bellmere_store_spend(void);
void bellmere_store_offer(const char *const *labels);
int32_t bellmere_share_status(void);
bool bellmere_share_invite(const char *message, const char *artwork);

static int lbellmere_share_status(lua_State *state)
{
    lua_pushinteger(state, bellmere_share_status());
    return 1;
}

static int lbellmere_share_invite(lua_State *state)
{
    const char *message = luaL_checkstring(state, 1);
    const char *artwork = luaL_checkstring(state, 2);
    lua_pushboolean(state, bellmere_share_invite(message, artwork));
    return 1;
}

static int lbellmere_store_balance(lua_State *state)
{
    lua_pushinteger(state, bellmere_store_balance());
    return 1;
}

static int lbellmere_store_spend(lua_State *state)
{
    lua_pushboolean(state, bellmere_store_spend());
    return 1;
}

static int lbellmere_store_offer(lua_State *state)
{
    luaL_checktype(state, 1, LUA_TTABLE);
    const char *labels[5];
    for (int index = 0; index < 5; ++index) {
        lua_rawgeti(state, 1, index + 1);
        labels[index] = luaL_checkstring(state, -1);
    }
    bellmere_store_offer(labels);
    return 0;
}

static void bellmere_store_open(lua_State *state)
{
    static const luaL_Reg methods[] = {
        {"balance", lbellmere_store_balance},
        {"spend", lbellmere_store_spend}, {"offer", lbellmere_store_offer},
        {"share", lbellmere_share_invite}, {"share_status", lbellmere_share_status}, {NULL, NULL},
    };
    luaL_newlib(state, methods);
    script_modules_register(state, "bellmere.store");
    bellmere_store_start();
}
