local available, store = pcall(require, "bellmere.store")
if not available then return {} end

local tr = require("l10n").tr
local restore_label = tr("Restore purchases")

local function offer(sku, title, detail)
    store.offer(sku, {title, detail, restore_label, tr("Close"),
        tr("The App Store is unavailable. Try again later."),
        tr("Your purchase is awaiting approval."),
        tr("Your chapters have been restored."), tr("No chapter purchases to restore.")})
end

return {
    bind = function(R, rules, epochs)
        local levels_per_epoch = rules.LEVELS // #epochs
        assert(rules.LEVELS % #epochs == 0 and #epochs == 5)
        R.purchases = {
            can_play = function(level)
                local sku = level // levels_per_epoch
                return sku == 0 or store.owns(sku)
            end,
            offer_level = function(level)
                local sku = level // levels_per_epoch
                offer(sku, epochs[sku + 1], tr("Unlock this chapter and its 20 winter wishes."))
            end,
            restore_label = restore_label,
            restore = function() offer(0, restore_label, "") end,
            booster_label = function()
                local balance = store.balance()
                if balance > 0 then return tr("Use +5 moves (%d left)"):format(balance) end
                return tr("Get 3 move boosters")
            end,
            use_or_offer_booster = function()
                if store.balance() > 0 then return store.spend() end
                offer(5, tr("Move boosters"), tr("Get three boosters. Each adds five moves to a wish when you run out."))
                return false
            end,
        }
    end,
}
