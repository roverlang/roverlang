local input = rover.input()

if type(input) ~= "table" or type(input.batch) ~= "string" or input.batch == "" then
  error("invalid batch")
end

if type(input.lines) ~= "table" or #input.lines < 1 or #input.lines > 50 then
  error("invalid lines")
end

local seen = {}
for i, line in ipairs(input.lines) do
  if type(line) ~= "table"
    or type(line.sku) ~= "string"
    or line.sku == ""
    or type(line.qty) ~= "number"
    or line.qty % 1 ~= 0
    or line.qty < 1
    or line.qty > 1000
    or seen[line.sku]
  then
    error("invalid line")
  end
  seen[line.sku] = true
end

local payload = json.encode(input.lines)
local prior = sqlite.query("warehouse.db", "SELECT payload FROM batches WHERE id = ?", {input.batch})
if #prior > 0 then
  if prior[1].payload == payload then
    rover.result({status = "replayed"})
    return
  end
  error("batch ID conflict")
end

for _, line in ipairs(input.lines) do
  local rows = sqlite.query("warehouse.db", "SELECT available FROM stock WHERE sku = ?", {line.sku})
  if #rows == 0 then
    error("unknown SKU")
  end
  if rows[1].available < line.qty then
    error("insufficient stock")
  end
end

local statements = {}
for _, line in ipairs(input.lines) do
  statements[#statements + 1] = {
    sql = "UPDATE stock SET available = available - ? WHERE sku = ? AND available >= ?",
    params = {line.qty, line.sku, line.qty}
  }
end
statements[#statements + 1] = {
  sql = "INSERT INTO batches (id, payload) VALUES (?, ?)",
  params = {input.batch, payload}
}

local changes = sqlite.transaction("warehouse.db", statements)
for i = 1, #input.lines do
  if changes[i] ~= 1 then
    error("stock update failed")
  end
end
if changes[#statements] ~= 1 then
  error("batch record failed")
end

rover.result({status = "applied"})
