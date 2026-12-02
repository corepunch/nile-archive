local store = {stock = 0, status = -1}
function store.balance() return store.stock end
function store.spend()
    if store.stock == 0 then return false end
    store.stock = store.stock - 1
    return true
end
function store.offer(labels) store.last_offer = labels[1] end
function store.share(_, artwork)
    if store.status == 0 then return false end
    store.artwork, store.status = artwork, 0
    return true
end
function store.share_status() return store.status end
return store
