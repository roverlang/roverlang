local request = json.read("input/request.json")
local quantities = {}
local skus = {}

local function valid_integer(value, minimum, maximum)
  return type(value) == "number"
    and value == value
    and value % 1 == 0
    and value >= minimum
    and value <= maximum
end

local function valid_sku(sku)
  return type(sku) == "string"
    and #sku > 0
    and sku:match("^[A-Za-z0-9]+$") ~= nil
end

for _, item in ipairs(request.items) do
  assert(valid_sku(item.sku), "invalid SKU")
  assert(valid_integer(item.qty, 0, 10000), "invalid quantity")
  assert(quantities[item.sku] == nil, "duplicate item SKU")
  quantities[item.sku] = item.qty
  skus[#skus + 1] = item.sku
end

for _, change in ipairs(request.changes) do
  assert(valid_sku(change.sku), "invalid SKU")
  assert(valid_integer(change.delta, -10000, 10000), "invalid delta")
  assert(quantities[change.sku] ~= nil, "unknown SKU")
  local updated = quantities[change.sku] + change.delta
  assert(updated >= 0, "stock would go negative")
  quantities[change.sku] = updated
end

table.sort(skus)

local items = json.array()
local units = 0
for _, sku in ipairs(skus) do
  local qty = quantities[sku]
  items[#items + 1] = {sku = sku, qty = qty}
  units = units + qty
end

rover.result({items = items, units = units})
