local desc = require("games/christmas-market/lua/main")
local R = require("state")
local rules = require("rules")
local init = desc.init

function desc.init()
    init()
    R.on_menu, R.on_island = false, false
    R.g.moves = 0
    rules.game_check_end(R.g)
    assert(R.g.lost and R.purchases)
    R.overlay = R.OV_FAILED
end
return desc
