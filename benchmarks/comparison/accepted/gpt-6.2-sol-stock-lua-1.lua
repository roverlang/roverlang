local request = json.read('input/request.json')

local function validate_sku(sku)
    assert(type(sku) == "string" and sku:match("^[A-Za-z0-9]+$"), "invalid SKU")
end

local function checked_integer(value, minimum, maximum)
    assert(type(value) == "number" and value >= minimum and value <= maximum
        and value % 1 == 0, "invalid number")
    return math.floor(value)
end

local function byte_less(left, right)
    for i = 1, math.min(#left, #right) do
        local a, b = left:byte(i), right:byte(i)
        if a ~= b then
            return a < b
        end
    end
    return #left < #right
end

local quantities = {}
local skus = {}

for _, item in ipairs(request.items) do
    local sku = item.sku
    validate_sku(sku)
    assert(quantities[sku] == nil, "duplicate item SKU")
    quantities[sku] = checked_integer(item.qty, 0, 10000)
    skus[#skus + 1] = sku
end

for _, change in ipairs(request.changes) do
    local sku = change.sku
    validate_sku(sku)
    local current = quantities[sku]
    assert(current ~= nil, "unknown SKU")
    local updated = current + checked_integer(change.delta, -10000, 10000)
    assert(updated >= 0, "negative stock")
    quantities[sku] = updated
end

table.sort(skus, byte_less)

local items = #skus == 0 and json.array() or {}
local units = 0

for i, sku in ipairs(skus) do
    local qty = quantities[sku]
    items[i] = {sku = sku, qty = qty}
    units = units + qty
end

rover.result({items = items, units = units})
