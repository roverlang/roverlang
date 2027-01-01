local invoices = csv.decode(fs.read("input/invoices.csv"))
local payments = csv.decode(fs.read("input/payments.csv"))

local function valid_rows(rows)
  if #rows == 0 or #rows[1] ~= 2 or rows[1][1] ~= "id" or rows[1][2] ~= "cents" then
    error("invalid CSV header")
  end
  if #rows - 1 > 1000 then
    error("too many rows")
  end
  for i = 2, #rows do
    local row = rows[i]
    if #row ~= 2 or row[1] == "" or not row[2]:match("^%d+$") then
      error("invalid CSV row")
    end
    local amount = tonumber(row[2])
    if not amount or amount > 1000000000 then
      error("invalid amount")
    end
  end
end

valid_rows(invoices)
valid_rows(payments)

local invoice_totals = {}
local payment_totals = {}
local ids = {}

for i = 2, #invoices do
  local id = invoices[i][1]
  if invoice_totals[id] ~= nil then
    error("duplicate invoice ID")
  end
  invoice_totals[id] = tonumber(invoices[i][2])
  ids[id] = true
end

for i = 2, #payments do
  local id = payments[i][1]
  payment_totals[id] = (payment_totals[id] or 0) + tonumber(payments[i][2])
  ids[id] = true
end

local sorted_ids = {}
for id in pairs(ids) do
  sorted_ids[#sorted_ids + 1] = id
end
table.sort(sorted_ids)

local exceptions = json.array()
local matched = 0

for _, id in ipairs(sorted_ids) do
  local invoice = invoice_totals[id]
  local payment = payment_totals[id]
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
