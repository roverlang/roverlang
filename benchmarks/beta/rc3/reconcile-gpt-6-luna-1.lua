local function fail()
  error("invalid invoice or payment data", 0)
end

local function read_rows(path)
  local ok, content = pcall(fs.read, path)
  if not ok then fail() end

  local parsed, rows = pcall(csv.decode, content)
  if not parsed or type(rows) ~= "table" or #rows < 1 or #rows > 1001 then fail() end
  if type(rows[1]) ~= "table" or #rows[1] ~= 2 or rows[1][1] ~= "id" or rows[1][2] ~= "cents" then fail() end

  local data = {}
  for i = 2, #rows do
    local row = rows[i]
    if type(row) ~= "table" or #row ~= 2 then fail() end
    local id, amount = row[1], row[2]
    if type(id) ~= "string" or id == "" or type(amount) ~= "string" or not amount:match("^%d+$") then fail() end
    local n = tonumber(amount)
    if not n or n > 1000000000 then fail() end
    data[#data + 1] = {id, n}
  end
  if #data > 1000 then fail() end
  return data
end

local invoices = {}
for _, row in ipairs(read_rows("input/invoices.csv")) do
  local id = row[1]
  if invoices[id] ~= nil then fail() end
  invoices[id] = row[2]
end

local payments = {}
for _, row in ipairs(read_rows("input/payments.csv")) do
  local id, amount = row[1], row[2]
  payments[id] = (payments[id] or 0) + amount
end

local ids = {}
local seen = {}
for id in pairs(invoices) do
  seen[id] = true
  ids[#ids + 1] = id
end
for id in pairs(payments) do
  if not seen[id] then ids[#ids + 1] = id end
end
table.sort(ids, function(a, b) return a < b end)

local exceptions = json.array()
local matched = 0
for _, id in ipairs(ids) do
  local invoice, payment = invoices[id], payments[id]
  if invoice ~= nil and payment ~= nil and invoice == payment then
    matched = matched + 1
  else
    local kind
    if invoice == nil then
      kind = "orphan"
    elseif payment == nil then
      kind = "unpaid"
    else
      kind = "balance"
    end
    exceptions[#exceptions + 1] = {
      id = id,
      kind = kind,
      delta = (invoice or 0) - (payment or 0)
    }
  end
end

rover.result({matched = matched, exceptions = exceptions})
