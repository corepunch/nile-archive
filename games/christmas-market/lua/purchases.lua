local available, store = pcall(require, "bellmere.store")
if not available then return {} end

local tr = require("l10n").tr

return {
    bind = function(R)
        local art
        local function share_available()
            return R.g.lost and R.g.moves <= 0 and R.g.level == R.prog.level
                and R.prog.share_boost_level ~= R.g.level
        end
        R.purchases = {
            can_play = function() return true end,
            booster_art = function()
                art = art or texture.load("board/boosters/three-move-boosters.jpg")
                return art
            end,
            share_label = tr("Share invite for +5 moves"),
            share_available = share_available,
            share_begin = function()
                return share_available() and store.share(tr("Come play Christmas at Bellmere with me!"),
                    app.path("common/share/bellmere-invitation.jpg"))
            end,
            share_status = store.share_status,
            share_claim = function()
                if store.share_status() ~= 1 or not share_available() then return false end
                R.prog.share_boost_level = R.g.level
                R.save_progress()
                return true
            end,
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
