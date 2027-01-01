local request = rover.input()

local function fail()
  error("invalid request or dispatch conflict")
end

if type(request) ~= "table"
  or type(request.batch) ~= "string"
  or request.batch == ""
  or type(request.lines) ~= "table"
then
  fail()
end

local count = #request.lines
if count < 1 or count > 50 then
  fail()
end

local seen = {}
local lines = json.array()

for i = 1, count do
  local line = request.lines[i]
  if type(line) ~= "table"
    or type(line.sku) ~= "string"
    or line.sku == ""
    or type(line.qty) ~= "number"
    or line.qty % 1 ~= 0
    or line.qty < 1
    or line.qty > 1000
    or seen[line.sku]
  then
    fail()
  end
  seen[line.sku] = true
  lines[i] = {sku = line.sku, qty = line.qty}
end

local payload = json.encode(lines)
local ok, result = pcall(function()
  local prior = sqlite.query(
    "warehouse.db",
    "SELECT payload FROM batches WHERE id = ?",
    {request.batch}
  )

  if #prior > 0 then
    if prior[1].payload ~= payload then
      fail()
    end
    return {status = "replayed"}
  end

  local stock = sqlite.query(
    "warehouse.db",
    "SELECT sku, available FROM stock WHERE sku IN (" ..
      table.concat((function()
        local marks = {}
        for i = 1, count do marks[i] = "?" end
        return marks
      end)(), ",") .. ")",
    (function()
      local params = {}
      for i = 1, count do params[i] = lines[i].sku end
      return params
    end)()
  )

  if #stock ~= count then
    fail()
  end

  local available = {}
  for i = 1, #stock do
    available[stock[i].sku] = stock[i].available
  end
  for i = 1, count do
    local item = lines[i]
    if available[item.sku] == nil or available[item.sku] < item.qty then
      fail()
    end
  end

  local statements = json.array()
  for i = 1, count do
    local item = lines[i]
    statements[i] = {
      sql = "UPDATE stock SET available = available - ? WHERE sku = ?",
      params = {item.qty, item.sku}
    }
  end
  statements[count + 1] = {
    sql = "INSERT INTO batches(id, payload) VALUES (?, ?)",
    params = {request.batch, payload}
  }
  sqlite.transaction("warehouse.db", statements)
  return {status = "applied"}
end)

if not ok then
  error("invalid request or dispatch conflict")
end
rover.result(result)
