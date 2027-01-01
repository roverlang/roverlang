local request = rover.input()

local function fail()
  error("invalid request or dispatch conflict")
end

if type(request) ~= "table" or type(request.batch) ~= "string" or request.batch == "" then
  fail()
end
if type(request.lines) ~= "table" then
  fail()
end

local count = #request.lines
if count < 1 or count > 50 then
  fail()
end

local seen = {}
for i = 1, count do
  local line = request.lines[i]
  if type(line) ~= "table"
      or type(line.sku) ~= "string"
      or line.sku == ""
      or seen[line.sku]
      or type(line.qty) ~= "number"
      or line.qty < 1
      or line.qty > 1000
      or line.qty % 1 ~= 0 then
    fail()
  end
  seen[line.sku] = true
end

local payload = json.encode(request.lines)
local prior = sqlite.query("warehouse.db", "SELECT payload FROM batches WHERE id = ?", {request.batch})
if #prior > 0 then
  if prior[1].payload ~= payload then fail() end
  rover.result({status = "replayed"})
  return
end

local stock = {}
for i = 1, count do
  local rows = sqlite.query("warehouse.db", "SELECT available FROM stock WHERE sku = ?", {request.lines[i].sku})
  if #rows ~= 1 then fail() end
  local available = rows[1].available
  if type(available) ~= "number" or available < request.lines[i].qty then fail() end
  stock[i] = available
end

local statements = {}
for i = 1, count do
  statements[#statements + 1] = {
    sql = "UPDATE stock SET available = available - ? WHERE sku = ?",
    params = {request.lines[i].qty, request.lines[i].sku}
  }
end
statements[#statements + 1] = {
  sql = "INSERT INTO batches(id, payload) VALUES (?, ?)",
  params = {request.batch, payload}
}

sqlite.transaction("warehouse.db", statements)
rover.result({status = "applied"})
