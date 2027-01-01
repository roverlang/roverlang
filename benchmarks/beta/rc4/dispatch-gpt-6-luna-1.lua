local request = rover.input()

if type(request) ~= "table"
  or type(request.batch) ~= "string"
  or request.batch == ""
  or type(request.lines) ~= "table" then
  error("invalid input")
end

local line_count = #request.lines
if line_count < 1 or line_count > 50 then
  error("invalid input")
end

for key in pairs(request.lines) do
  if type(key) ~= "number" or key < 1 or key > line_count or key ~= math.floor(key) then
    error("invalid input")
  end
end

local lines = json.array()
local seen = {}

for index = 1, line_count do
  local line = request.lines[index]
  if type(line) ~= "table"
    or type(line.sku) ~= "string"
    or line.sku == ""
    or type(line.qty) ~= "number"
    or line.qty ~= math.floor(line.qty)
    or line.qty < 1
    or line.qty > 1000
    or seen[line.sku] then
    error("invalid input")
  end
  seen[line.sku] = true
  lines[index] = {sku = line.sku, qty = line.qty}
end

local payload = json.encode(lines)
local existing = sqlite.query("warehouse.db", "SELECT payload FROM batches WHERE id = ?", {request.batch})

if #existing > 0 then
  if existing[1].payload == payload then
    rover.result({status = "replayed"})
    return
  end
  error("batch ID conflict")
end

local stock_rows = sqlite.query("warehouse.db", "SELECT sku, available FROM stock")
local available_by_sku = {}
for index = 1, #stock_rows do
  available_by_sku[stock_rows[index].sku] = stock_rows[index].available
end

for index = 1, line_count do
  local line = lines[index]
  local available = available_by_sku[line.sku]
  if available == nil then
    error("unknown SKU")
  end
  if available < line.qty then
    error("insufficient stock")
  end
end

local statements = json.array()
for index = 1, line_count do
  local line = lines[index]
  statements[#statements + 1] = {
    sql = "UPDATE stock SET available = available - ? WHERE sku = ?",
    params = {line.qty, line.sku}
  }
end
statements[#statements + 1] = {
  sql = "INSERT INTO batches(id, payload) VALUES (?, ?)",
  params = {request.batch, payload}
}

sqlite.transaction("warehouse.db", statements)
rover.result({status = "applied"})
