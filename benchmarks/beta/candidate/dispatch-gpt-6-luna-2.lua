local request = rover.input()

local function fail()
  error("invalid input or warehouse dispatch rejected")
end

if type(request) ~= "table"
  or type(request.batch) ~= "string"
  or request.batch == ""
  or type(request.lines) ~= "table"
  or #request.lines < 1
  or #request.lines > 50 then
  fail()
end

local seen = {}
local normalized = json.array()

for i = 1, #request.lines do
  local line = request.lines[i]
  if type(line) ~= "table"
    or type(line.sku) ~= "string"
    or line.sku == ""
    or seen[line.sku]
    or type(line.qty) ~= "number"
    or line.qty % 1 ~= 0
    or line.qty < 1
    or line.qty > 1000 then
    fail()
  end
  seen[line.sku] = true
  normalized[i] = {sku = line.sku, qty = line.qty}
end

local payload = json.encode(normalized)
local ok, result = pcall(function()
  local prior = sqlite.query(
    "warehouse.db",
    "SELECT payload FROM batches WHERE id = ?",
    {request.batch}
  )

  if #prior > 0 then
    if prior[1].payload == payload then
      return {status = "replayed"}
    end
    fail()
  end

  local stock = {}
  for i = 1, #normalized do
    local rows = sqlite.query(
      "warehouse.db",
      "SELECT available FROM stock WHERE sku = ?",
      {normalized[i].sku}
    )
    if #rows ~= 1 then
      fail()
    end
    stock[i] = rows[1].available
    if type(stock[i]) ~= "number" or stock[i] < normalized[i].qty then
      fail()
    end
  end

  local statements = json.array()
  for i = 1, #normalized do
    statements[#statements + 1] = {
      sql = "UPDATE stock SET available = available - ? WHERE sku = ? AND available >= ?",
      params = {normalized[i].qty, normalized[i].sku, normalized[i].qty}
    }
  end
  statements[#statements + 1] = {
    sql = "INSERT INTO batches(id, payload) VALUES (?, ?)",
    params = {request.batch, payload}
  }

  local changes = sqlite.transaction("warehouse.db", statements)
  for i = 1, #normalized do
    if changes[i] ~= 1 then
      fail()
    end
  end
  if changes[#normalized + 1] ~= 1 then
    fail()
  end

  return {status = "applied"}
end)

if not ok then
  error("warehouse dispatch rejected")
end
rover.result(result)
