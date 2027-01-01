local function fail()
  error("invalid invoice or payment data", 0)
end

local function parse_file(path)
  local ok, text = pcall(fs.read, path)
  if not ok then fail() end

  local parsed, rows = pcall(csv.decode, text)
  if not parsed or type(rows) ~= "table" or #rows < 1 then fail() end
  if #rows[1] ~= 2 or rows[1][1] ~= "id" or rows[1][2] ~= "cents" then fail() end
  if #rows - 1 > 1000 then fail() end

  local records = {}
  for i = 2, #rows do
    local row = rows[i]
    if type(row) ~= "table" or #row ~= 2 then fail() end
    local id, amount = row[1], row[2]
    if type(id) ~= "string" or id == "" then fail() end
    if type(amount) ~= "string" or not amount:match("^%d+$") then fail() end
    local n = tonumber(amount)
    if not n or n > 1000000000 then fail() end
    records[#records + 1] = {id = id, cents = n}
  end
  return records
end

local invoices = {}
for _, row in ipairs(parse_file("input/invoices.csv")) do
  if invoices[row.id] ~= nil then fail() end
  invoices[row.id] = row.cents
end

local payments = {}
for _, row in ipairs(parse_file("input/payments.csv")) do
  payments[row.id] = (payments[row.id] or 0) + row.cents
end

local ids = {}
for id in pairs(invoices) do ids[id] = true end
for id in pairs(payments) do ids[id] = true end

local ordered = {}
for id in pairs(ids) do ordered[#ordered + 1] = id end
table.sort(ordered)

local exceptions = json.array()
local matched = 0
for _, id in ipairs(ordered) do
  local invoice, paid = invoices[id], payments[id]
  if invoice ~= nil and paid ~= nil and invoice == paid then
    matched = matched + 1
  else
    local kind
    if invoice == nil then
      kind = "orphan"
    elseif paid == nil then
      kind = "unpaid"
    else
      kind = "balance"
    end
    exceptions[#exceptions + 1] = {
      id = id,
      kind = kind,
      delta = (invoice or 0) - (paid or 0)
    }
  end
end

rover.result({matched = matched, exceptions = exceptions})
