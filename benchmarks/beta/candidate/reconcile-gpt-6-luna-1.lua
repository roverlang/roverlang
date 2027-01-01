local function fail()
  error("invalid invoice or payment data")
end

local ok_i, invoices = pcall(function() return csv.decode(fs.read("input/invoices.csv")) end)
local ok_p, payments = pcall(function() return csv.decode(fs.read("input/payments.csv")) end)
if not ok_i or not ok_p then fail() end

local function valid_rows(rows)
  if #rows < 1 or #rows > 1001 then fail() end
  if #rows[1] ~= 2 or rows[1][1] ~= "id" or rows[1][2] ~= "cents" then fail() end
  if #rows - 1 > 1000 then fail() end
  for i = 2, #rows do
    if #rows[i] ~= 2 or rows[i][1] == "" then fail() end
  end
end

valid_rows(invoices)
valid_rows(payments)

local invoice_totals = {}
local payment_totals = {}

for i = 2, #invoices do
  local id, amount = invoices[i][1], invoices[i][2]
  if invoice_totals[id] ~= nil then fail() end
  if not amount:match("^%d+$") then fail() end
  local cents = tonumber(amount)
  if not cents or cents > 1000000000 then fail() end
  invoice_totals[id] = cents
end

for i = 2, #payments do
  local id, amount = payments[i][1], payments[i][2]
  if not amount:match("^%d+$") then fail() end
  local cents = tonumber(amount)
  if not cents or cents > 1000000000 then fail() end
  payment_totals[id] = (payment_totals[id] or 0) + cents
end

local ids = {}
for id in pairs(invoice_totals) do ids[id] = true end
for id in pairs(payment_totals) do ids[id] = true end

local exceptions = json.array()
local matched = 0
local sorted_ids = {}
for id in pairs(ids) do sorted_ids[#sorted_ids + 1] = id end
table.sort(sorted_ids)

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
