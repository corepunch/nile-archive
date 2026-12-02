local R = require("state")
local rules = require("rules")
local store = require("bellmere.store")
require("main")

for level = 0, 99 do
    check(R.purchases.can_play(level), "no wish requires a purchase")
end
check(not R.purchases.use_or_offer_booster(), "empty stock opens the offer without adding moves")
check(store.last_offer == "Move boosters", "the only offer is the booster pack")

R.g = rules.game_start(0, 123)
R.g.moves = 0
rules.game_check_end(R.g)
check(R.g.lost, "a board with no moves loses")
store.stock = 3
check(R.purchases.use_or_offer_booster(), "one booster is spent")
R.continue_after_loss(5)
check(not R.g.lost and R.g.moves == 5, "a booster resumes the same board with five moves")
check(store.stock == 2, "the other two boosters are available")
