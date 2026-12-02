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

R.g.moves = 0
rules.game_check_end(R.g)
R.prog = {level = 0}
R.test_mode = true
check(R.purchases.share_available(), "one share reward is available on the current failed wish")
check(R.purchases.share_begin() and store.artwork:match("bellmere%-invitation%.jpg$"), "the share sends the authored banner")
store.status = -1
check(not R.purchases.share_claim() and R.purchases.share_available(), "a cancelled share preserves the reward")
check(R.purchases.share_begin(), "a cancelled share can be retried")
store.status = 1
check(R.purchases.share_claim(), "a completed share claims the reward")
R.continue_after_loss(5)
check(R.g.moves == 5 and store.stock == 2, "sharing adds five moves without spending a purchased booster")
R.g.moves = 0
rules.game_check_end(R.g)
check(not R.purchases.share_available(), "the same wish can only reward a share once")
