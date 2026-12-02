local store = {stock = 0}
function store.balance() return store.stock end
function store.spend()
    if store.stock == 0 then return false end
    store.stock = store.stock - 1
    return true
end
function store.offer(labels) store.last_offer = labels[1] end
return store
