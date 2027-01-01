local request = rover.input()

if type(request) ~= "table"
  or type(request.batch) ~= "string"
  or request.batch == ""
  or type(request.lines) ~= "table"
  or #request.lines < 1
  or #request.lines > 50 then
  error("invalid input")
end

local seen = {}
for i = 1, #request.lines do
  local line = request.lines[i]
  if type(line) ~= "table"
    or type(line.sku) ~= "string"
    or line.sku == ""
    or seen[line.sku]
    or type(line.qty) ~= "number"
    or line.qty < 1
    or line.qty > 1000
    or line.qty % 1 ~= 0 then
    error("invalid input")
  end
  seen[line.sku] = true
end

local payload = json.encode(request.lines)
local existing = sqlite.query("warehouse.db", "SELECT payload FROM batches WHERE id = ?", {request.batch})
if #existing > 0 then
  if existing[1].payload == payload then
    rover.result({status = "replayed"})
    return
  end
  error("batch ID conflict")
end

local statements = {}
for i = 1, #request.lines do
  local line = request.lines[i]
  local rows = sqlite.query("warehouse.db", "SELECT available FROM stock WHERE sku = ?", {line.sku})
  if #rows == 0 then
    error("unknown SKU")
  end
  if type(rows[1].available) ~= "number" or rows[1].available < line.qty then
    error("insufficient stock")
  end
  statements[#statements + 1] = {
    sql = "UPDATE stock SET available = available - ? WHERE sku = ? AND available >= ?",
    params = {line.qty, line.sku, line.qty}
  }
end

statements[#statements + 1] = {
  sql = "INSERT INTO batches(id, payload) VALUES (?, ?)",
  params = {request.batch, payload}
}

local changes = sqlite.transaction("warehouse.db", statements)
for i = 1, #request.lines do
  if changes[i] ~= 1 then
    error("stock changed during dispatch")
  end
end

rover.result({status = "applied"})
