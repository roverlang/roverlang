local function fail()
  error("invalid batch or dispatch failed", 0)
end

local ok, result = pcall(function()
  local input = rover.input()
  if type(input) ~= "table" or type(input.batch) ~= "string" or input.batch == "" then
    fail()
  end

  local lines = input.lines
  if type(lines) ~= "table" or #lines < 1 or #lines > 50 then
    fail()
  end

  local seen = {}
  for i = 1, #lines do
    local line = lines[i]
    if type(line) ~= "table"
      or type(line.sku) ~= "string"
      or line.sku == ""
      or type(line.qty) ~= "number"
      or line.qty % 1 ~= 0
      or line.qty < 1
      or line.qty > 1000
      or seen[line.sku] then
      fail()
    end
    seen[line.sku] = true
  end

  local payload = json.encode(lines)
  local existing = sqlite.query("warehouse.db", "SELECT payload FROM batches WHERE id = ?", {input.batch})
  if #existing > 0 then
    if existing[1].payload ~= payload then fail() end
    return {status = "replayed"}
  end

  for i = 1, #lines do
    local rows = sqlite.query("warehouse.db", "SELECT available FROM stock WHERE sku = ?", {lines[i].sku})
    if #rows ~= 1 or type(rows[1].available) ~= "number" or rows[1].available < lines[i].qty then
      fail()
    end
  end

  local statements = json.array()
  for i = 1, #lines do
    statements[#statements + 1] = {
      sql = "UPDATE stock SET available = available - ? WHERE sku = ? AND available >= ?",
      params = {lines[i].qty, lines[i].sku, lines[i].qty}
    }
  end
  statements[#statements + 1] = {
    sql = "INSERT INTO batches(id, payload) VALUES (?, ?)",
    params = {input.batch, payload}
  }

  local changes = sqlite.transaction("warehouse.db", statements)
  for i = 1, #lines do
    if changes[i] ~= 1 then fail() end
  end
  if changes[#statements] ~= 1 then fail() end

  return {status = "applied"}
end)

if not ok then error("dispatch failed", 0) end
rover.result(result)
