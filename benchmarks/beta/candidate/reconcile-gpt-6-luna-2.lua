local invoices_rows = csv.decode(fs.read("input/invoices.csv"))
local payments_rows = csv.decode(fs.read("input/payments.csv"))

local function valid_rows(rows)
  return type(rows) == "table"
    and #rows >= 1
    and #rows <= 1001
    and type(rows[1]) == "table"
    and #rows[1] == 2
    and rows[1][1] == "id"
    and rows[1][2] == "cents"
end

assert(valid_rows(invoices_rows), "invalid invoice CSV")
assert(valid_rows(payments_rows), "invalid payment CSV")

local function parse_amount(value)
  assert(type(value) == "string" and value ~= "" and value:match("^%d+$"), "invalid amount")
  local amount = tonumber(value)
  assert(amount and amount <= 1000000000, "invalid amount")
  return amount
end

local invoices = {}
for i = 2, #invoices_rows do
  local row = invoices_rows[i]
  assert(type(row) == "table" and #row == 2, "invalid invoice row")
  local id = row[1]
  assert(type(id) == "string" and id ~= "", "invalid invoice ID")
  assert(invoices[id] == nil, "duplicate invoice ID")
  invoices[id] = parse_amount(row[2])
end

local payments = {}
for i = 2, #payments_rows do
  local row = payments_rows[i]
  assert(type(row) == "table" and #row == 2, "invalid payment row")
  local id = row[1]
  assert(type(id) == "string" and id ~= "", "invalid payment ID")
  local amount = parse_amount(row[2])
  payments[id] = (payments[id] or 0) + amount
end

local ids = {}
for id in pairs(invoices) do ids[id] = true end
for id in pairs(payments) do ids[id] = true end

local ordered_ids = {}
for id in pairs(ids) do ordered_ids[#ordered_ids + 1] = id end
table.sort(ordered_ids)

local exceptions = json.array()
local matched = 0
for _, id in ipairs(ordered_ids) do
  local invoice = invoices[id]
  local payment = payments[id]
  if invoice ~= nil and payment ~= nil and invoice == payment then
    matched = matched + 1
  else
    local kind
    if payment == nil then
      kind = "unpaid"
    elseif invoice == nil then
      kind = "orphan"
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
