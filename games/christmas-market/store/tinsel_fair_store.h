/* Private bindings for Tinsel Fair's iOS target. Swift copies text before it suspends. */
#include <stdbool.h>
#include <stdint.h>

void tinsel_fair_store_start(void);
bool tinsel_fair_store_owns(void);
int32_t tinsel_fair_store_balance(void);
bool tinsel_fair_store_spend(void);
void tinsel_fair_store_offer(int32_t sku, const char *const *labels);

static int ltinsel_fair_store_owns(lua_State *state)
{
    lua_pushboolean(state, tinsel_fair_store_owns());
    return 1;
}

static int ltinsel_fair_store_balance(lua_State *state)
{
    lua_pushinteger(state, tinsel_fair_store_balance());
    return 1;
}

static int ltinsel_fair_store_spend(lua_State *state)
{
    lua_pushboolean(state, tinsel_fair_store_spend());
    return 1;
}

static int ltinsel_fair_store_offer(lua_State *state)
{
    int32_t sku = (int32_t)luaL_checkinteger(state, 1);
    luaL_checktype(state, 2, LUA_TTABLE);
    const char *labels[8];
    for (int index = 0; index < 8; ++index) {
        lua_rawgeti(state, 2, index + 1);
        labels[index] = luaL_checkstring(state, -1);
    }
    tinsel_fair_store_offer(sku, labels);
    return 0;
}

static void tinsel_fair_store_open(lua_State *state)
{
    static const luaL_Reg methods[] = {
        {"owns", ltinsel_fair_store_owns}, {"balance", ltinsel_fair_store_balance},
        {"spend", ltinsel_fair_store_spend}, {"offer", ltinsel_fair_store_offer}, {NULL, NULL},
    };
    luaL_newlib(state, methods);
    script_modules_register(state, "tinsel_fair.store");
    tinsel_fair_store_start();
}
