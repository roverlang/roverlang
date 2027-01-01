local invoices = csv.decode(fs.read("input/invoices.csv"))
local payments = csv.decode(fs.read("input/payments.csv"))

local function valid_rows(rows)
  assert(#rows >= 1 and #rows <= 1001, "invalid row count")
  assert(#rows[1] == 2 and rows[1][1] == "id" and rows[1][2] == "cents", "invalid header")
  for i = 2, #rows do
    assert(#rows[i] == 2, "invalid row")
    assert(type(rows[i][1]) == "string" and #rows[i][1] > 0, "invalid id")
    local amount = rows[i][2]
    assert(type(amount) == "string" and amount:match("^%d+$"), "invalid amount")
    local n = tonumber(amount)
    assert(n and n <= 1000000000, "invalid amount")
  end
end

valid_rows(invoices)
valid_rows(payments)

local invoice_totals = {}
local payment_totals = {}
for i = 2, #invoices do
  local id = invoices[i][1]
  assert(invoice_totals[id] == nil, "duplicate invoice")
  invoice_totals[id] = tonumber(invoices[i][2])
end
for i = 2, #payments do
  local id = payments[i][1]
  payment_totals[id] = (payment_totals[id] or 0) + tonumber(payments[i][2])
end

local ids = {}
for id in pairs(invoice_totals) do ids[#ids + 1] = id end
for id in pairs(payment_totals) do
  if invoice_totals[id] == nil then ids[#ids + 1] = id end
end
table.sort(ids)

local exceptions = json.array()
local matched = 0
for _, id in ipairs(ids) do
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
