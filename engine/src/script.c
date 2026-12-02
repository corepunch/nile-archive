/* script.c — the Lua runtime: one Lua 5.4 state per game, the engine API
 * generated from api.xml, a sandboxed standard library, `require` from the
 * game's lua/ folder, and the handful of bindings a generator cannot write:
 * the main-loop callbacks, save visitors, the cast (which the engine keeps)
 * and the city's callback fields.
 *
 * Games never see a lua_State: main.lua returns the app descriptor and the
 * engine drives init/frame/quit from C, the way LÖVE calls love.load/draw
 * and PICO-8 calls _init/_draw. Errors print a traceback and end the process
 * with status 3, so a broken script fails a headless run loudly. */
#include "generated/api_lua.h"
#include "script_modules.h"
#ifdef ENGINE_TEST
#include "test/test.h"
static void test_lua_open(lua_State *S);
static bool test_rules_active;
#endif

#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <limits.h>

#if TINSEL_FAIR_STORE
#include "../../games/christmas-market/store/tinsel_fair_store.h"
#endif

static lua_State *L;
static app_desc desc;

/* ------------------------------------------------------------------ calls */

static int traceback(lua_State *S)
{
    const char *msg = lua_tostring(S, 1);
    luaL_traceback(S, S, msg ? msg : "(error object is not a string)", 1);
    return 1;
}

/* Call the function below its nargs arguments; a Lua error is fatal. */
static void call(int nargs, int nresults)
{
    int base = lua_gettop(L) - nargs;
    lua_pushcfunction(L, traceback);
    lua_insert(L, base);
    if (lua_pcall(L, nargs, nresults, base) != LUA_OK) {
#ifdef ENGINE_TEST
        if (test_rules_active) lua_error(L); /* enclosing named case/file catches it */
        test_abort(lua_tostring(L, -1));       /* frame callback has no outer Lua call */
#else
        fprintf(stderr, "lua: %s\n", lua_tostring(L, -1));
        exit(3);
#endif
    }
    lua_remove(L, base);
}

/* Push desc.<key> if it is a function; false otherwise. */
static bool hook(const char *key)
{
    lua_getfield(L, LUA_REGISTRYINDEX, "engine.desc");
    lua_getfield(L, -1, key);
    lua_remove(L, -2);
    if (lua_isfunction(L, -1)) return true;
    lua_pop(L, 1);
    return false;
}

static void on_init(void)
{
    if (hook("init")) call(0, 0);
}

/* The engine's tweens (engine/lua/tween.lua) advance before the game's frame, so
 * everything it draws is at this frame's value. */
static void tick_tweens(float dt)
{
    lua_getglobal(L, "tween");
    lua_getfield(L, -1, "update");
    lua_remove(L, -2);
    lua_pushnumber(L, dt);
    call(1, 0);
}

static void on_frame(float dt)
{
    tick_tweens(dt);
    if (!hook("frame")) return;
    lua_pushnumber(L, dt);
    call(1, 0);
    lua_gc(L, LUA_GCSTEP, 0);   /* a small step every frame keeps pauses short */
}

static void on_quit(void)
{
    if (hook("quit")) call(0, 0);
}

/* ---------------------------------------------------------------- sandbox */

static void open_libs(void)
{
    static const luaL_Reg libs[] = {{LUA_GNAME, luaopen_base},     {LUA_TABLIBNAME, luaopen_table}, {LUA_STRLIBNAME, luaopen_string},
                                    {LUA_MATHLIBNAME, luaopen_math}, {LUA_UTF8LIBNAME, luaopen_utf8},  {LUA_COLIBNAME, luaopen_coroutine},
                                    {NULL, NULL}};
    for (const luaL_Reg *lib = libs; lib->func; lib++) {
        luaL_requiref(L, lib->name, lib->func, 1);
        lua_pop(L, 1);
    }
    /* no io, os, debug or package: a game reads assets through the engine and
     * code through require; what it can touch is what api.xml lists */
    static const char *const dropped[] = {"dofile", "loadfile", NULL};
    for (int i = 0; dropped[i]; i++) lua_pushnil(L), lua_setglobal(L, dropped[i]);
}

/* The engine's resources live in one directory, like a share/ of the
 * application: engine/ in a checkout, the bundle's engine/ folder on a
 * device, /engine on the web. Its Lua is in lua/ and its default assets in
 * data/ under it. */
#ifndef ENGINE_DIR
#define ENGINE_DIR "engine"
#endif
static const char *engine_dir = ENGINE_DIR;
void script_engine_dir(const char *dir) { engine_dir = dir && *dir ? dir : ENGINE_DIR; }

const char *engine_path(const char *rel)
{
    static char buf[4][1024];
    static int slot;
    char *out = buf[slot++ & 3];
    snprintf(out, sizeof buf[0], "%s/%s", engine_dir, rel);
    return out;
}

void script_open(const char *dir)
{
    L = luaL_newstate();
    font_set_global_fallback(NULL);   /* the new script's l10n chooses its own */
    open_libs();
    script_modules_open(L, dir);
    api_open(L);
#if TINSEL_FAIR_STORE
    tinsel_fair_store_open(L);
#endif
    /* the engine's own Lua, from the engine's resource directory, runs before main.lua */
    static const struct { const char *file, *module; } files[] = {
        {"lua/l10n.lua", "l10n"},   /* first: the others' words resolve as they load */
        {"lua/tween.lua", NULL},
        {"lua/soundtrack.lua", "soundtrack"},
        {"lua/ui_forms.lua", NULL},
        {"lua/ui_skin.lua", NULL},
        {"lua/city_smoke.lua", NULL},
        {"lua/match3/buttons.lua", "match3.buttons"},
        {"lua/match3/bonuses.lua", "match3.bonuses"},
        {"lua/match3/bot.lua", "match3.bot"},
        {"lua/match3.lua", "match3"},
        {"lua/match3/shapes.lua", "match3.shapes"},
        {"lua/match3/specials.lua", "match3.specials"},
        {"lua/match3/elements_view.lua", "match3.elements_view"},
        {"lua/match3/screen.lua", "match3.screen"},
        {"lua/match3/tutorial.lua", "match3.tutorial"},
        {"lua/match3/frames.lua", "match3.frames"},
        {"lua/board_intro.lua", NULL},
        {"lua/town/screen.lua", "town.screen"},
        {"lua/menu/screen.lua", "menu.screen"},
        {"lua/hidden_object/screen.lua", "hidden_object.screen"},
        {"lua/screen_transition/styles.lua", "screen_transition.styles"},
        {"lua/screen_transition.lua", "screen_transition"},
        {"lua/leaderboard.lua", "leaderboard"},
        {"lua/match3/vfx.lua", "match3.vfx"},
        {"lua/match3/shatter.lua", "match3.shatter"},
        {"lua/match3/debug.lua", "match3.debug"},
        {"lua/match3/user_events.lua", "match3.user_events"},
        {"lua/match3/journey.lua", "match3.journey"},
        {"lua/match3/rating.lua", "match3.rating"},
        {"lua/match3/game.lua", "match3.game"},
    };
    for (size_t i = 0; i < sizeof files / sizeof files[0]; i++) {
        char path[1024];
        snprintf(path, sizeof path, "%s/%s", engine_dir, files[i].file);
        if (luaL_loadfile(L, path) != LUA_OK || lua_pcall(L, 0, files[i].module ? 1 : 0, 0) != LUA_OK) {
            fprintf(stderr, "%s\n", lua_tostring(L, -1));
            exit(3);
        }
        if (files[i].module) {
            script_modules_register(L, files[i].module);
        }
    }
#ifdef ENGINE_TEST
    test_lua_open(L);
#endif
    lua_gc(L, LUA_GCGEN, 0, 0);
}

void script_close(void)
{
    if (L) lua_close(L);
    L = NULL;
}

int script_dofile(const char *path)
{
#ifdef ENGINE_TEST
    test_rules_active = true;
#endif
    int top = lua_gettop(L);
    lua_pushcfunction(L, traceback);
    if (luaL_loadfile(L, path) != LUA_OK || lua_pcall(L, 0, 1, top + 1) != LUA_OK) {
#ifdef ENGINE_TEST
        test_rules_active = false;
        test_fail("", 0, "%s", lua_tostring(L, -1));
#else
        fprintf(stderr, "lua: %s\n", lua_tostring(L, -1));
#endif
        lua_settop(L, top);
        return -1;
    }
#ifdef ENGINE_TEST
    test_rules_active = false;
    if (!lua_isnil(L, -1) && (!lua_isinteger(L, -1) || lua_tointeger(L, -1) < 0 || lua_tointeger(L, -1) > INT_MAX)) {
        test_fail(path, 0, "test must return nil or a nonnegative integer failure count");
        lua_settop(L, top);
        return -1;
    }
#endif
    int result = (int)lua_tointeger(L, -1);
    lua_settop(L, top);
    return result;
}

app_desc script_boot_args(const char *dir, const char *data_dir, int argc, char **argv)
{
    app_boot_data(data_dir);   /* main.lua may read its JSON data while it loads */
    app_boot_args(argc, argv); /* the engine's Lua reads --lang as it loads */
    script_open(dir);
    const char *roots = dir ? dir : ".";
    lua_pushlstring(L, roots, strcspn(roots, ";"));
    const char *path = lua_pushfstring(L, "%s/main.lua", lua_tostring(L, -1));
    lua_pushcfunction(L, traceback);
    int handler = lua_gettop(L);
    if (luaL_loadfile(L, path) != LUA_OK || lua_pcall(L, 0, 1, handler) != LUA_OK) {
#ifdef ENGINE_TEST
        test_abort(lua_tostring(L, -1));
#endif
        fprintf(stderr, "lua: %s\n", lua_tostring(L, -1));
        exit(3);
    }
    if (!lua_istable(L, -1)) {
        fprintf(stderr, "lua: %s must return the app descriptor table\n", path);
        exit(3);
    }
    /* the table stays referenced, so its strings stay valid for app_run */
    lua_pushvalue(L, -1);
    lua_setfield(L, LUA_REGISTRYINDEX, "engine.desc");
    int t = lua_gettop(L);
    memset(&desc, 0, sizeof desc);
    lua_getfield(L, t, "title"), desc.title = lua_tostring(L, -1);
    lua_getfield(L, t, "id"), desc.id = lua_tostring(L, -1);
    lua_getfield(L, t, "gamecenter_board"), desc.gamecenter_board = lua_tostring(L, -1);
    lua_getfield(L, t, "rotate_text"), desc.rotate_text = lua_tostring(L, -1);
    lua_getfield(L, t, "design"), desc.design = api_get_size2(L, -1);
    lua_getfield(L, t, "max_aspect"), desc.max_aspect = (float)lua_tonumber(L, -1);
    lua_getfield(L, t, "landscape"), desc.landscape = lua_toboolean(L, -1);
    lua_getfield(L, t, "fixed"), desc.fixed = lua_toboolean(L, -1);
    lua_getfield(L, t, "clear"), desc.clear = api_get_color(L, -1);
    lua_settop(L, 0);
    desc.data_dir = data_dir;
    desc.init = on_init;
    desc.frame = on_frame;
    desc.quit = on_quit;
    return desc;
}

/* --------------------------------------------------------- hand-written API */

/* save.read(slot, fn) / save.write(slot, fn): fn(s) runs with a save handle. */
static void visit(save *s, void *user)
{
    lua_State *S = user;   /* callers may be running inside a coroutine */
    lua_pushvalue(S, 2);
    api_push_save(S, s);
    lua_call(S, 1, 0);
}

int lsave_read(lua_State *S)
{
    const char *slot = luaL_checkstring(S, 1);
    luaL_checktype(S, 2, LUA_TFUNCTION);
    lua_settop(S, 2);
    lua_pushboolean(S, save_read(slot, visit, S));
    return 1;
}

int lsave_write(lua_State *S)
{
    const char *slot = luaL_checkstring(S, 1);
    luaL_checktype(S, 2, LUA_TFUNCTION);
    lua_settop(S, 2);
    lua_pushboolean(S, save_write(slot, visit, S));
    return 1;
}

/* A whole text file, or nil if it is missing; scripts have no io library. */
static int read_text_at(lua_State *S, const char *path)
{
    FILE *file = path ? fopen(path, "rb") : NULL;
    if (!file) { lua_pushnil(S); return 1; }
    luaL_Buffer b;
    luaL_buffinit(S, &b);
    char chunk[4096];
    size_t n;
    while ((n = fread(chunk, 1, sizeof chunk, file)) > 0) luaL_addlstring(&b, chunk, n);
    fclose(file);
    luaL_pushresult(&b);
    return 1;
}

/* app.read_text(rel) reads the data root (games' JSON configuration, their
 * catalogues); app.read_engine_text(rel) the engine's resource directory. */
int lapp_read_text(lua_State *S) { return read_text_at(S, app_path(luaL_checkstring(S, 1))); }
int lapp_read_engine_text(lua_State *S) { return read_text_at(S, engine_path(luaL_checkstring(S, 1))); }

/* gamecenter.entries(board, scope): the rows as plain tables, or nil. */
int lgamecenter_entries(lua_State *S)
{
    const char *board = luaL_checkstring(S, 1);
    int scope = (int)luaL_optinteger(S, 2, GAMECENTER_GLOBAL);
    gamecenter_entry rows[GAMECENTER_ENTRY_MAX];
    int n = gamecenter_entries(board, scope, rows, GAMECENTER_ENTRY_MAX);
    if (n < 0) { lua_pushnil(S); return 1; }
    lua_createtable(S, n, 0);
    for (int i = 0; i < n; i++) {
        lua_createtable(S, 0, 7);
        lua_pushinteger(S, rows[i].rank);   lua_setfield(S, -2, "rank");
        lua_pushnumber(S, rows[i].score);   lua_setfield(S, -2, "score");
        lua_pushstring(S, rows[i].name);    lua_setfield(S, -2, "name");
        lua_pushboolean(S, rows[i].me);     lua_setfield(S, -2, "me");
        lua_pushstring(S, rows[i].id);      lua_setfield(S, -2, "id");
        if (rows[i].photo_rev) {
            api_push_texture(S, gamecenter_photo(rows[i].id));
            lua_setfield(S, -2, "photo");
        }
        lua_pushinteger(S, rows[i].photo_rev);   lua_setfield(S, -2, "photo_rev");
        lua_rawseti(S, -2, i + 1);
    }
    return 1;
}

/* story.setup(cast, style): the engine keeps the cast, so it lives here and
 * the Lua table stays referenced for its strings. */
#define CAST_MAX 64
static character cast[CAST_MAX];

int lstory_setup(lua_State *S)
{
    luaL_checktype(S, 1, LUA_TTABLE);
    int n = (int)luaL_len(S, 1);
    luaL_argcheck(S, n <= CAST_MAX, 1, "too many characters");
    story_style style = api_check_story_style(S, 2);
    for (int i = 0; i < n; i++) {
        lua_rawgeti(S, 1, i + 1);
        cast[i] = api_get_character(S, -1);
        lua_pop(S, 1);
    }
    lua_pushvalue(S, 1);
    lua_setfield(S, LUA_REGISTRYINDEX, "engine.cast");
    lua_pushvalue(S, 2);
    lua_setfield(S, LUA_REGISTRYINDEX, "engine.story_style");
    story_setup(cast, n, &style);
    return 0;
}

/* ui.set_theme(t): the widgets read the theme by pointer, so it lives here. */
static ui_theme theme;

int lui_set_theme(lua_State *S)
{
    theme = api_check_ui_theme(S, 1);
    lua_pushvalue(S, 1);
    lua_setfield(S, LUA_REGISTRYINDEX, "engine.theme");
    ui_set_theme(&theme);
    return 0;
}

/* City callbacks: find the handle, then the function stored under its name. */
static bool city_callback(const city *c, const char *name)
{
    api_push_city(L, c);
    if (lua_isnil(L, -1)) {
        lua_pop(L, 1);
        return false;
    }
    lua_getiuservalue(L, -1, 1);
    lua_getfield(L, -1, name);
    lua_remove(L, -2);
    if (!lua_isfunction(L, -1)) {
        lua_pop(L, 2);
        return false;
    }
    lua_insert(L, -2);   /* function, city */
    return true;
}

bool lcity_buildable(const struct city *c, vec2 world)
{
    if (!city_callback(c, "buildable")) return true;
    api_push_vec2(L, world);
    call(2, 1);
    bool ok = lua_toboolean(L, -1);
    lua_pop(L, 1);
    return ok;
}

int lcity_zone_at(const struct city *c, vec2 world)
{
    if (!city_callback(c, "zone_at")) return -1;
    api_push_vec2(L, world);
    call(2, 1);
    int z = (int)luaL_optinteger(L, -1, -1);
    lua_pop(L, 1);
    return z;
}

bool lcity_zone_touches(const struct city *c, int zone, unsigned open)
{
    if (!city_callback(c, "zone_touches")) return false;
    lua_pushinteger(L, zone);
    lua_pushinteger(L, open);
    call(3, 1);
    bool ok = lua_toboolean(L, -1);
    lua_pop(L, 1);
    return ok;
}

void lcity_draw_over(const struct city *c)
{
    if (!city_callback(c, "draw_over")) return;
    call(1, 0);
}

#ifdef ENGINE_TEST
#include "test/test_lua.c"
#endif

app_desc script_boot(const char *dir, const char *data_dir)
{
    return script_boot_args(dir, data_dir, 0, NULL);
}
