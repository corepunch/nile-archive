local M = {balance_count = 1, owns_campaign = false}
function M.owns() return M.owns_campaign end
function M.balance() return M.balance_count end
function M.offer(sku) M.offered = sku end
function M.spend()
    if M.balance_count == 0 then return false end
    M.balance_count = M.balance_count - 1
    return true
end
return M
