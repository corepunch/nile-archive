local available, store = pcall(require, "tinsel_fair.store")
if not available then
    if not (app.arg("headless") and app.arg("dialog") == "store") then return {} end
    -- Visual capture only. No transactions or save writes are available here.
    store = {owns = function() return false end, offer = function() end,
        balance = function() return 0 end, spend = function() return false end}
end

local tr = require("l10n").tr
local restore_label = tr("Restore purchases")
local campaign_sku, booster_sku = 1, 2
local campaign_title = tr("Unlock the full campaign")
local campaign_detail = tr("Get all 80 remaining winter wishes through Christmas.")
local booster_title = tr("Move boosters")
local booster_detail = tr("Get three boosters. Each adds five moves to a wish when you run out.")

local function offer(sku, title, detail)
    store.offer(sku, {title, detail, restore_label, tr("Close"),
        tr("The App Store is unavailable. Try again later."),
        tr("Your purchase is awaiting approval."),
        tr("Your full campaign has been restored."), tr("No campaign purchase to restore.")})
end

return {
    bind = function(R, rules, epochs)
        local levels_per_epoch = rules.LEVELS // #epochs
        assert(rules.LEVELS % #epochs == 0 and #epochs == 5)
        R.purchases = {
            can_play = function(level)
                return level < levels_per_epoch or store.owns()
            end,
            title = tr("Purchases"),
            owned_label = tr("Full campaign unlocked"),
            campaign_title = campaign_title,
            campaign_detail = campaign_detail,
            campaign_owned = store.owns,
            offer_level = function() offer(campaign_sku, campaign_title, campaign_detail) end,
            booster_title = booster_title,
            booster_detail = booster_detail,
            offer_boosters = function() offer(booster_sku, booster_title, booster_detail) end,
            restore_label = restore_label,
            restore = function() offer(0, restore_label, "") end,
            booster_label = function()
                local balance = store.balance()
                if balance > 0 then return tr("Use +5 moves (%d left)"):format(balance) end
                return tr("Get 3 move boosters")
            end,
            use_or_offer_booster = function()
                if store.balance() > 0 then return store.spend() end
                R.purchases.offer_boosters()
                return false
            end,
        }
    end,
}
