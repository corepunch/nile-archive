/* Private bindings for Bellmere's iOS target. Swift copies text before it suspends. */
#include <stdbool.h>
#include <stdint.h>

void bellmere_store_start(void);
bool bellmere_store_owns(int32_t sku);
int32_t bellmere_store_balance(void);
bool bellmere_store_spend(void);
void bellmere_store_offer(int32_t sku, const char *const *labels);

static int lbellmere_store_owns(lua_State *state)
{
    lua_pushboolean(state, bellmere_store_owns((int32_t)luaL_checkinteger(state, 1)));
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
    int32_t sku = (int32_t)luaL_checkinteger(state, 1);
    luaL_checktype(state, 2, LUA_TTABLE);
    const char *labels[8];
    for (int index = 0; index < 8; ++index) {
        lua_rawgeti(state, 2, index + 1);
        labels[index] = luaL_checkstring(state, -1);
    }
    bellmere_store_offer(sku, labels);
    return 0;
}

static void bellmere_store_open(lua_State *state)
{
    static const luaL_Reg methods[] = {
        {"owns", lbellmere_store_owns}, {"balance", lbellmere_store_balance},
        {"spend", lbellmere_store_spend}, {"offer", lbellmere_store_offer}, {NULL, NULL},
    };
    luaL_newlib(state, methods);
    script_modules_register(state, "bellmere.store");
    bellmere_store_start();
}
