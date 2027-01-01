local function fail()
  error("invalid invoice or payment data", 0)
end

local function valid_id(id)
  return type(id) == "string" and id ~= ""
end

local function parse_amount(value)
  if type(value) ~= "string" or not value:match("^%d+$") then
    fail()
  end
  local amount = tonumber(value)
  if not amount or amount > 1000000000 then
    fail()
  end
  return amount
end

local function read_rows(file)
  local ok, content = pcall(fs.read, file)
  if not ok then
    fail()
  end
  local parsed, rows = pcall(csv.decode, content)
  if not parsed or type(rows) ~= "table" or #rows == 0 then
    fail()
  end
  local header = rows[1]
  if type(header) ~= "table" or #header ~= 2 or header[1] ~= "id" or header[2] ~= "cents" then
    fail()
  end
  if #rows - 1 > 1000 then
    fail()
  end
  return rows
end

local ok, result = pcall(function()
  local invoices_rows = read_rows("input/invoices.csv")
  local payments_rows = read_rows("input/payments.csv")
  local invoices, payments, ids = {}, {}, {}

  for i = 2, #invoices_rows do
    local row = invoices_rows[i]
    if type(row) ~= "table" or #row ~= 2 then fail() end
    local id = row[1]
    if not valid_id(id) or invoices[id] ~= nil then fail() end
    invoices[id] = parse_amount(row[2])
    ids[id] = true
  end

  for i = 2, #payments_rows do
    local row = payments_rows[i]
    if type(row) ~= "table" or #row ~= 2 then fail() end
    local id = row[1]
    if not valid_id(id) then fail() end
    local amount = parse_amount(row[2])
    payments[id] = (payments[id] or 0) + amount
    ids[id] = true
  end

  local exceptions = json.array()
  local matched = 0
  local sorted_ids = {}
  for id in pairs(ids) do
    sorted_ids[#sorted_ids + 1] = id
  end
  table.sort(sorted_ids)

  for _, id in ipairs(sorted_ids) do
    local invoice = invoices[id]
    local payment = payments[id]
    if invoice ~= nil and payment ~= nil then
      if invoice == payment then
        matched = matched + 1
      else
        exceptions[#exceptions + 1] = {id = id, kind = "balance", delta = invoice - payment}
      end
    elseif invoice ~= nil then
      exceptions[#exceptions + 1] = {id = id, kind = "unpaid", delta = invoice}
    else
      exceptions[#exceptions + 1] = {id = id, kind = "orphan", delta = -(payment or 0)}
    end
  end

  return {matched = matched, exceptions = exceptions}
end)

if not ok then
  fail()
end
rover.result(result)
