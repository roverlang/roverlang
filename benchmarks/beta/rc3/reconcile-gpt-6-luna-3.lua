local function fail()
  error("invalid invoice or payment data")
end

local function read_rows(path)
  local ok, text = pcall(fs.read, path)
  if not ok then fail() end
  local parsed, rows = pcall(csv.decode, text)
  if not parsed or type(rows) ~= "table" or #rows < 1 then fail() end
  if #rows[1] ~= 2 or rows[1][1] ~= "id" or rows[1][2] ~= "cents" then fail() end
  if #rows - 1 > 1000 then fail() end
  for i = 2, #rows do
    local row = rows[i]
    if #row ~= 2 or type(row[1]) ~= "string" or row[1] == "" then fail() end
    if type(row[2]) ~= "string" or not row[2]:match("^%d+$") then fail() end
    local amount = tonumber(row[2])
    if not amount or amount > 1000000000 then fail() end
    row[2] = amount
  end
  return rows
end

local invoices = {}
for _, row in ipairs(read_rows("input/invoices.csv")) do
  if row ~= nil then
    if row[1] == "id" then
      -- Header row.
    else
      if invoices[row[1]] ~= nil then fail() end
      invoices[row[1]] = row[2]
    end
  end
end

local payments = {}
for _, row in ipairs(read_rows("input/payments.csv")) do
  if row[1] ~= "id" then
    payments[row[1]] = (payments[row[1]] or 0) + row[2]
  end
end

local ids, seen = {}, {}
for id in pairs(invoices) do
  ids[#ids + 1] = id
  seen[id] = true
end
for id in pairs(payments) do
  if not seen[id] then ids[#ids + 1] = id end
end
table.sort(ids)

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
