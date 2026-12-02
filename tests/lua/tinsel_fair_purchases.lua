local rules = require("rules")
local store = require("tinsel_fair.store")
local R = require("state")
require("main")

local purchases = R.purchases
for level = 0, 19 do check(purchases.can_play(level), "first Advent is free") end
for level = 20, 99 do check(not purchases.can_play(level), "later wishes need Full Campaign") end
purchases.offer_level()
check(store.offered == 1, "the locked campaign offers the permanent product")
store.owns_campaign = true
for level = 20, 99 do check(purchases.can_play(level), "one purchase opens all four later chapters") end
purchases.restore()
check(store.offered == 0, "restore uses Apple's restore action")

R.g = rules.game_start(0, 123)
R.g.moves = 0
rules.game_check_end(R.g)
check(R.g.lost, "a board with no moves loses")
check(purchases.use_or_offer_booster(), "the sample can be spent")
R.continue_after_loss(5)
check(not R.g.lost and R.g.moves == 5, "a booster resumes the same board with five moves")
check(not purchases.use_or_offer_booster() and store.offered == 2, "empty stock offers the moves pack")
