local function fail(message)
  error(message, 0)
end

local function read_rows(file)
  local ok, rows = pcall(function()
    return csv.decode(fs.read(path.join({"input", file})))
  end)
  if not ok then
    fail("invalid input CSV")
  end
  if #rows == 0 or #rows[1] ~= 2 or rows[1][1] ~= "id" or rows[1][2] ~= "cents" then
    fail("invalid header")
  end
  if #rows - 1 > 1000 then
    fail("too many rows")
  end
  return rows
end

local invoices = {}
local payments = {}

local invoice_rows = read_rows("invoices.csv")
for i = 2, #invoice_rows do
  local row = invoice_rows[i]
  if #row ~= 2 or row[1] == "" or not row[2]:match("^%d+$") then
    fail("invalid invoice row")
  end
  local amount = tonumber(row[2])
  if not amount or amount > 1000000000 then
    fail("invalid invoice amount")
  end
  if invoices[row[1]] ~= nil then
    fail("duplicate invoice")
  end
  invoices[row[1]] = amount
end

local payment_rows = read_rows("payments.csv")
for i = 2, #payment_rows do
  local row = payment_rows[i]
  if #row ~= 2 or row[1] == "" or not row[2]:match("^%d+$") then
    fail("invalid payment row")
  end
  local amount = tonumber(row[2])
  if not amount or amount > 1000000000 then
    fail("invalid payment amount")
  end
  payments[row[1]] = (payments[row[1]] or 0) + amount
end

local ids = {}
for id in pairs(invoices) do ids[id] = true end
for id in pairs(payments) do ids[id] = true end

local ordered = {}
for id in pairs(ids) do ordered[#ordered + 1] = id end
table.sort(ordered)

local exceptions = json.array()
local matched = 0
for i = 1, #ordered do
  local id = ordered[i]
  local invoice = invoices[id]
  local payment = payments[id]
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
