rules("debug_walkthrough")
-- Christmas Market: every test, in one start of build/test/christmas-market. See docs/TESTING.md.
rules("relic_board")
rules("portrait_game")
rules("progression")
rules("decoration_bonus")
rules("campaign_play")
rules("campaign_layout", ".")
rules("match3_elements")
rules("match_matrix")
rules("match3_tutorial")
rules("match3_finale")
rules("retry_deal")
rules("trickling")
rules("haptics_board")
rules("building_economy")
default_frames = 3
rules("christmas")
rules("christmas_story")
rules("upgrades")
rules("christmas_leaderboard")
rules("rating")
rules("tinsel_fair_purchases", "tests/fixtures/tinsel-fair-purchases")
smoke(nil, nil, "quick")   -- CI's one quick gameplay smoke
smoke("--lua tests/fixtures/portrait-menu;games/christmas-market/lua;.", "portrait-menu")
smoke("--lua tests/fixtures/portrait-menu;games/christmas-market/lua;. --returning --size 390x844 --safe-area 0,47,0,34", "portrait-menu-returning")
smoke("--lua tests/fixtures/portrait-menu;games/christmas-market/lua;. --returning result", "portrait-menu-result")
local tutorial_review = "--lua tests/fixtures/match3-tutorial;games/christmas-market/lua;."
smoke(tutorial_review .. " --size 390x844 --safe-area 0,47,0,34", "match3-tutorial")
shot("tutorial-line", "390x844", tutorial_review .. " --tutorial-lesson 2 --frames 8 --safe-area 0,47,0,34")
shot("low-moves", "390x844", tutorial_review .. " --tutorial-lesson 6 --moves 5 --frames 60 --safe-area 0,47,0,34")
shot("tutorial-charge", "480x900", tutorial_review .. " --tutorial-lesson 5 --frames 8")
smoke("--campaign --size 240x450", "campaign")   -- same logical phone layout, fewer pixels per frame

shot("main-menu", "480x900", "--main-menu")
shot("main-menu-phone", "390x844", "--main-menu --safe-area 0,47,0,34")
shot("main-menu-settings", "390x844", "--main-menu --dialog pause --safe-area 0,47,0,34")
local lane_phone = " --safe-area 0,47,0,34"
shot("lantern-lane-menu", "390x844", "--main-menu" .. lane_phone)
shot("lantern-lane-board", "390x844", "--level 2 --frames 60" .. lane_phone)
shot("lantern-lane-store", "390x844", "--dialog store --frames 30" .. lane_phone)
shot("lantern-lane-cast", "390x844", "--dialog intro --frames 180" .. lane_phone)
shot("first-launch", "480x900", "")
shot("first-launch-phone", "390x844", "--safe-area 0,47,0,34")
shot("market", "480x900", "--showcase")
shot("phone-market", "390x844", "--showcase --safe-area 0,47,0,34")
shot("opening-market", "480x900", "--opening-town")
shot("phone-opening-market", "390x844", "--opening-town --safe-area 0,47,0,34")
shot("starter-stall-footprint", "480x900", "--opening-town --footprints")
shot("lantern-opening", "480x900", "--level 1")
shot("lantern-opening-phone", "390x844", "--level 1 --safe-area 0,47,0,34")
for _, size in ipairs{"480x900", "390x844"} do
    local safe = size == "390x844" and " --safe-area 0,47,0,34" or ""
    shot("construction-backdrop-arch-" .. size, size, "--level 2" .. safe)
    shot("construction-backdrop-workshop-" .. size, size, "--level 12" .. safe)
end
for wish = 17, 97, 5 do
    shot("construction-backdrop-wish-" .. wish, "390x844", "--level " .. wish .. " --safe-area 0,47,0,34")
end
for _, wish in ipairs{27, 47, 77, 97} do
    shot("construction-backdrop-wide-" .. wish, "480x900", "--level " .. wish)
end
shot("main-character-board", "480x900", "--level 4")
reel("construction-backdrop-reveal", 22, 6, "390x844",
    "--level 2 --present --reveal-backdrop --reel --safe-area 0,47,0,34")
local bonus_fixture = "--lua tests/fixtures/bonus-toolbar;games/christmas-market/lua;. "
local booster_review = bonus_fixture .. "--level 10 "
shot("booster-toolbar", "480x900", booster_review .. "--frames 10")
shot("booster-toolbar-phone", "390x844", booster_review .. "--frames 10 --safe-area 0,47,0,34")
shot("hammer-toolbar-phone", "390x844", bonus_fixture .. "--level 4 --frames 10 --safe-area 0,47,0,34")
shot("booster-spent", "390x844", booster_review .. "--spend-bonus --frames 25 --safe-area 0,47,0,34")
shot("chapel-reward", "480x900", "--catalogue-card 34 --frames 35")
shot("stable-reward", "480x900", "--catalogue-card 35 --frames 35")
for _, size in ipairs{"480x900", "390x844"} do
    local safe = size == "390x844" and " --safe-area 0,47,0,34" or ""
    shot("purchase-stable-" .. size, size, "--purchase-card 2 --frames 35" .. safe)
    shot("purchase-stable-board-" .. size, size, "--level 7 --frames 100" .. safe)
end
shot("purchase-tool-states", "480x900", "--level 7 --art-states bonuses")
shot("purchase-clock-board", "480x900", "--level 47 --frames 100")
shot("purchase-skates-board", "480x900", "--level 82 --frames 100")
local booster_flight = "--lua tests/fixtures/bonus-toolbar;games/christmas-market/lua;. --fly-bonus "
local booster_safe = " --safe-area 0,47,0,34"
reel("booster-hammer-flight", 23, 4, "390x844", booster_flight .. "--level 7" .. booster_safe)
reel("booster-lantern-flight", 23, 4, "390x844", booster_flight .. "--level 57" .. booster_safe)
shot("booster-reduced-motion", "480x900", booster_flight .. "--level 7 --flight-no-motion --frames 86")
-- Line gems and the rainbow gem: both axes of every kind, then one real swap each.
local gems = "--level 30 --special-states "
shot("line-gem-states", "480x900", gems .. "--frames 60")
shot("line-gem-states-phone", "390x844", gems .. "--frames 60 --safe-area 0,47,0,34")
for _, fire in ipairs{"born", "sweep", "cross", "rainbow", "recolor"} do
    reel("line-gem-" .. fire, 12, 4, "480x900", gems .. "--special-fire " .. fire .. " --reel")
end
-- A plain match: coloured clouds burst and pieces fly to the counters on ribbons.
reel("match-burst", 12, 7, "480x900", "--level 1 --special-states --special-fire match --reel")
-- The match wins the board; its leftover moves fire as line gems, five a round.
reel("match-finale", 12, 40, "480x900", "--level 1 --special-states --special-fire match --reel")
shot("campaign-access", "480x900", "--level 13")
shot("campaign-thaw", "480x900", "--level 19")
shot("phone-campaign-thaw", "390x844", "--level 19 --safe-area 0,47,0,34")
for _, size in ipairs{"480x900", "390x844"} do
    local safe = size == "390x844" and " --safe-area 0,47,0,34" or ""
    for _, level in ipairs{24, 25, 28} do
        shot("story-floor-" .. level .. "-" .. size, size,
            "--level " .. level .. " --reveal 1 --frames 95" .. safe)
    end
end
shot("story-floor-ribbon-half", "480x900", "--level 24 --reveal .5 --frames 95")
shot("story-floor-telegram-half", "480x900", "--level 25 --reveal .5 --frames 95")
shot("story-floor-train-half", "480x900", "--level 28 --reveal .5 --frames 95")
shot("story-floor-train-scene", "480x900", "--level 28 --reveal 1 --frames 270")
reel("story-floor-train-win", 12, 12, "480x900", "--level 28 --reveal 1 --reel")
shot("element-states", "480x900", "--element-states")
reel("christmas-market-welcome-panes", 25, 15, "480x900", "--level 9 --floor-reel oil --reel")
frame("christmas-market-tablet-hints", "480x900",
    "--lua tests/fixtures/tablet-hints;games/christmas-market/lua;. --level 10 --hint-three --frames 55")
reel("christmas-market-sawdust-panes", 25, 15, "480x900", "--level 4 --floor-reel oil --reel")
shot("designed-lanes", "480x900", "--level 4")
shot("frame-seams", "480x900", "--level 6")
shot("frame-seams-phone", "390x844", "--level 6 --safe-area 0,47,0,34")
shot("frame-seams-retina", "660x1434", "--level 6 --safe-area 0,93,0,51")
shot("find-letter-480", "480x900", "--level 19")
shot("find-letter-390", "390x844", "--level 19 --safe-area 0,47,0,34")
shot("find-cocoa", "480x900", "--level 9")
shot("find-scarf", "480x900", "--level 16")
shot("find-ribbon", "480x900", "--level 24")
shot("find-telegram", "480x900", "--level 25")
shot("find-lantern", "480x900", "--level 27")
shot("find-letter-reward", "390x844", "--victory 19 --safe-area 0,47,0,34")
shot("designed-chambers", "390x844", "--level 7 --safe-area 0,47,0,34")
shot("tree-finale", "480x900", "--level 30")
shot("phone-element-states", "390x844", "--element-states --safe-area 0,47,0,34")
shot("phone-board", "390x844", "--level 4 --safe-area 0,47,0,34")
shot("dialogue", "480x900", "--dialog intro --frames 180")
shot("main-character-dialogue", "390x844", "--dialog intro --frames 180 --safe-area 0,47,0,34")
shot("placement", "480x900", "--city 2 --placing")
shot("phone-placement", "390x844", "--city 2 --placing --safe-area 0,47,0,34")
shot("blocked-placement", "480x900", "--city 2 --placing blocked")
shot("region", "480x900", "--city 3 --open 1 --zone 1")
shot("shop", "480x900", "--catalogue")
shot("phone-shop", "390x844", "--catalogue --safe-area 0,47,0,34")
shot("reward", "480x900", "--victory")
shot("result-layer-480", "480x900", "--victory")
shot("result-layer-390", "390x844", "--victory --safe-area 0,47,0,34")
shot("reward-story", "480x900", "--victory clue")
shot("mission", "480x900", "--level 5 --mission --frames 60")
shot("kudos", "480x900", "--level 5 --kudos 3 --frames 20")
shot("goals-met", "480x900", "--level 5 --goals-met")
-- the result dialog arriving on the motion module: 16 pictures, 6 frames apart
reel("christmas-market-reward-entrance", 16, 6, "480x900", "--victory --reel")
reel("christmas-market-level-end", 29, 3, "390x844",
    "--lua tests/fixtures/level-end;games/christmas-market/lua;. --dialog failed --reel --safe-area 0,47,0,34")
reel("christmas-market-town-dive", 48, 4, "480x900", "--city 3 --dive --dive-back 120 --reel")   -- Play: the town dives into the board and back
shot("pause", "480x900", "--level 4 --dialog pause")
shot("phone-pause", "390x844", "--level 4 --dialog pause --safe-area 0,47,0,34")
shot("leaderboard", "480x900", "--level 4 --dialog leaderboard --gamecenter-demo")
shot("phone-leaderboard", "390x844", "--level 4 --dialog leaderboard --gamecenter-demo --safe-area 0,47,0,34")
shot("restart", "480x900", "--level 4 --dialog confirm")
shot("guide", "480x900", "--level 4 --dialog guide")
shot("phone-guide", "390x844", "--level 4 --dialog guide --safe-area 0,47,0,34")
shot("failed", "480x900", "--level 4 --dialog failed")
shot("finale", "480x900", "--dialog finale")
shot("footprints", "480x900", "--showcase --footprints")
shot("phone-footprints", "390x844", "--showcase --footprints --safe-area 0,47,0,34")
local footprints = "--lua tests/fixtures/christmas-footprints;games/christmas-market/lua;."
shot("adjacent-foundations", "480x900", footprints)
shot("phone-adjacent-foundations", "390x844", footprints .. " --safe-area 0,47,0,34")
shot("art-states", "480x900", "--art-states")
shot("bonus-art-states", "480x900", "--art-states bonuses")
shot("hud-states", "480x900", "--hud-states")
shot("pieces-board", "480x900", "--art-board")
shot("building-card", "480x900", "--card 2")
shot("project-lumber", "480x900", "--card 1")
shot("project-lumber-phone", "390x844", "--card 1 --safe-area 0,47,0,34")
shot("project-skating-phone", "390x844", "--card 8 --safe-area 0,47,0,34")
shot("epoch-projects", "480x900", "--build-review ready --frames 1")
shot("epoch-projects-phone", "390x844", "--build-review ready --frames 1 --safe-area 0,47,0,34")
for advent = 2, 5 do
    shot("advent-town-" .. advent, "480x900", "--epoch " .. (advent - 1))
end
shot("epoch-next", "390x844", "--epoch 4 --safe-area 0,47,0,34")
shot("epoch-window", "480x900", "--epoch-window")
shot("epoch-window-phone", "390x844", "--epoch 4 --epoch-window --epoch-award --safe-area 0,47,0,34")
reel("christmas-market-board-intro", 18, 6, "480x900", "--level 4 --present --reel")
for page = 1, 10 do shot("building-review-" .. page, "480x900", "--building-review " .. page .. " --footprints") end
shot("second-row-footprints", "480x900", "--building-review 10 --footprints")
shot("second-row-footprints-phone", "390x844", "--building-review 10 --footprints --safe-area 0,47,0,34")
for _, page in ipairs{1, 2, 8, 9, 10} do
    shot("chimney-page-" .. page, "480x900", "--building-review " .. page .. " --frames 120")
end
shot("chimney-phone", "390x844", "--building-review 10 --frames 120 --safe-area 0,47,0,34")
reel("chimney-smoke", 12, 12, "480x900", "--building-review 10 --reel")

-- Shared-engine atlas and refill captures: all runs share this test process.
for _, size in ipairs{"480x900", "390x844"} do
    local safe = size == "390x844" and " --safe-area 0,47,0,34" or ""
    for _, mode in ipairs{"vertical", "diagonal"} do
        frame("trickling-christmas-market-"..mode.."-"..size, size,
            "--lua tests/fixtures/trickling;games/christmas-market/lua;. --review-game christmas-market --review-gravity "..mode.." --fall-time .04"..safe)
    end
end
-- Board/HUD states reuse the art-states and hud-states shots above.
frame("atlas-christmas-market-effects", "480x900", "--fx shatter --frames 8")

reel("christmas-market-phone-board-intro", 12, 8, "390x844", "--level 4 --present --reel --safe-area 0,47,0,34")
reel("christmas-market-board-shuffle", 16, 4, "390x844",
    "--lua tests/fixtures/shuffle;games/christmas-market/lua;tests/lua;. --level 7 --reel --safe-area 0,47,0,34")
frame("entrance-settled-christmas-market-480x900", "480x900", "--level 4 --present --frames 180")
frame("entrance-settled-christmas-market-390x844", "390x844", "--level 4 --present --frames 180 --safe-area 0,47,0,34")

-- Building art must ride the popup; each top edge cell supplies the refill.
for _, size in ipairs{"480x900", "390x844"} do
    local safe = size == "390x844" and " --safe-area 0,47,0,34" or ""
    reel("christmas-market-building-entrance-"..size, 16, 3, size, "--card 1 --reel"..safe)
    reel("christmas-market-top-edge-refill-"..size, 16, 3, size,
        "--lua tests/fixtures/trickling;games/christmas-market/lua;. --review-top-edge --reel"..safe)
end

-- Story review (docs/story.md): the opening, a stall scene, a scene along the
-- way, a shout and the last scene, at both phone sizes.
for _, size in ipairs{"480x900", "390x844"} do
    local safe = size == "390x844" and " --safe-area 0,47,0,34" or ""
    local prefix = size == "390x844" and "phone-story-" or "story-"
    shot(prefix .. "opening", size, "--level 1 --story-beat before-01 --frames 240" .. safe)
    shot(prefix .. "agnes", size, "--level 1 --story-beat before-01 --story-line 2 --frames 240" .. safe)
    shot(prefix .. "theo", size, "--story-beat placed-arch --frames 240" .. safe)
    shot(prefix .. "pip", size, "--story-beat after-03 --frames 240" .. safe)
    shot(prefix .. "shout", size, "--story-beat after-88 --frames 240" .. safe)
    shot(prefix .. "finale", size, "--story-beat after-100 --story-line 2 --frames 240" .. safe)
    shot(prefix .. "end", size, "--dialog finale" .. safe)
end
shot("story-level-20", "480x900", "--level 20")
local cast_lines = {alder = "after-28", finch = "after-43", ada = "after-78", otis = "placed-station_kiosk",
                    wren = "after-23", henrik = "after-68", mary = "after-100", rosa = "after-100 --story-line 2"}
for _, speaker in ipairs{"alder", "finch", "ada", "otis", "wren", "henrik", "mary", "rosa"} do
    local args = "--story-beat " .. cast_lines[speaker] .. " --frames 240"
    shot("cast-" .. speaker, "480x900", args)
    shot("cast-" .. speaker .. "-phone", "390x844", args .. " --safe-area 0,47,0,34")
end
shot("phone-story-level-30", "390x844", "--level 30 --safe-area 0,47,0,34")
shot("dialogue-bar-480", "480x900", "--level 1 --story-beat before-01 --talk-through 270 --frames 535")
shot("dialogue-bar-390", "390x844", "--level 1 --story-beat before-01 --talk-through 270 --frames 535 --safe-area 0,47,0,34")

reel("fx-shatter",24,2,"480x900","--fx shatter --reel")
shot("phone-pieces-board","390x844","--art-board --safe-area 0,47,0,34")



-- tools/scenario_overview.py --capture: every board as it opens and the town after each
-- epoch of four purchases, for the scenario and epoch overviews.
-- Only with SPRITE_SCENARIO=1, so make test, test-full and shots never run them.
if getenv("SPRITE_SCENARIO") == "1" then
    for level = 1, 30 do frame(("scenario-christmas-market-board-%02d"):format(level), "480x900", "--level " .. level .. " --frames 3") end
    for epoch = 1, 5 do frame("scenario-christmas-market-town-epoch-" .. epoch, "480x900", "--epoch " .. epoch .. " --frames 3") end
end
rules("relic_balance")
rules("balance_bot")
rules("tune_moves")

shot("square-winter-wreath", "390x844", "--level 2 --frames 6 --safe-area 0,47,0,34")
shot("square-christmas-star", "480x900", "--level 10 --frames 6")

-- Level 3 move-budget review at both supported portrait sizes.
shot("balance-window-lights", "480x900", "--level 3 --frames 6")
shot("balance-window-lights-phone", "390x844", "--level 3 --frames 6 --safe-area 0,47,0,34")

-- Store captures use the 2× macOS backing scale. See docs/APP_STORE_SCREENSHOTS.md.
if getenv("APP_STORE_SHOTS") == "1" then
    shot("app-review-purchases", "660x1434", "--dialog store --frames 30 --safe-area 0,93,0,51")
    shot("app-store-tinsel-cast", "660x1434", "--dialog intro --frames 180 --safe-area 0,93,0,51")
    shot("app-store-tinsel-build", "660x1434",
        "--lua tests/fixtures/app-store-town;games/christmas-market/lua;. --purchase-card 19 --frames 35 --safe-area 0,93,0,51")
    local town = "--lua tests/fixtures/app-store-town;games/christmas-market/lua;. --frames 45 --town-scene "
    for _, device in ipairs{
        {"iphone", "660x1434", "0,93,0,51"},
        {"ipad", "1032x1376", "0,24,0,20"},
    } do
        local name, size, insets = table.unpack(device)
        local prefix = "app-store-" .. name .. "-"
        local safe = " --safe-area " .. insets
        shot(prefix .. "01-bellmere-square", size, town .. "square" .. safe)
        shot(prefix .. "02-line-gem-combo", size, "--level 30 --special-states --special-fire cross --frames 35" .. safe)
        shot(prefix .. "03-winter-fair", size, town .. "fair" .. safe)
        shot(prefix .. "04-hidden-letter", size, "--level 19 --reveal .45 --frames 95" .. safe)
        shot(prefix .. "05-rainbow-spark", size, "--level 10 --special-states --special-fire rainbow --frames 33" .. safe)
    end
end

shot("town-story-purchase", "480x900", "--story-beat placed-reindeer_stable --frames 240")
shot("town-story-purchase-phone", "390x844", "--story-beat placed-reindeer_stable --frames 240 --safe-area 0,47,0,34")
-- Other languages: the longest Latin text, Cyrillic, and CJK with its line breaks (docs/LOCALIZATION.md).
shot("lang-de-shop", "480x900", "--lang de --catalogue")
shot("lang-ru-dialogue", "480x900", "--lang ru --dialog intro --frames 180")
shot("lang-zh-pause", "390x844", "--lang zh-Hans --main-menu --dialog pause --safe-area 0,47,0,34")
