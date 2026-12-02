local available, store = pcall(require, "bellmere.store")
if not available then return {} end

local tr = require("l10n").tr

return {
    bind = function(R)
        R.purchases = {
            can_play = function() return true end,
            booster_label = function()
                local balance = store.balance()
                if balance > 0 then return tr("Use +5 moves (%d left)"):format(balance) end
                return tr("Get 3 move boosters")
            end,
            use_or_offer_booster = function()
                if store.balance() > 0 then return store.spend() end
                store.offer({tr("Move boosters"), tr("Get three boosters. Each adds five moves to a wish when you run out."),
                    tr("Close"), tr("The App Store is unavailable. Try again later."),
                    tr("Your purchase is awaiting approval.")})
                return false
            end,
        }
    end,
}
