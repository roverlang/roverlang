local function fail()
  error("invalid invoice or payment input", 0)
end

local function parse_file(path)
  local ok, text = pcall(fs.read, path)
  if not ok then fail() end

  local decoded_ok, rows = pcall(csv.decode, text)
  if not decoded_ok or type(rows) ~= "table" then fail() end
  if #rows < 1 or #rows > 1001 then fail() end
  if type(rows[1]) ~= "table" or #rows[1] ~= 2
      or rows[1][1] ~= "id" or rows[1][2] ~= "cents" then
    fail()
  end

  local entries = {}
  for i = 2, #rows do
    local row = rows[i]
    if type(row) ~= "table" or #row ~= 2 then fail() end
    local id, amount = row[1], row[2]
    if type(id) ~= "string" or id == "" or type(amount) ~= "string"
        or not amount:match("^%d+$") then
      fail()
    end
    local n = tonumber(amount)
    if not n or n > 1000000000 then fail() end
    entries[#entries + 1] = { id = id, cents = n }
  end
  return entries
end

local invoices = parse_file("input/invoices.csv")
local payments = parse_file("input/payments.csv")

local inv, paid, ids = {}, {}, {}
for _, row in ipairs(invoices) do
  if inv[row.id] ~= nil then fail() end
  inv[row.id] = row.cents
  ids[row.id] = true
end
for _, row in ipairs(payments) do
  paid[row.id] = (paid[row.id] or 0) + row.cents
  ids[row.id] = true
end

local ordered = {}
for id in pairs(ids) do ordered[#ordered + 1] = id end
table.sort(ordered)

local exceptions = json.array()
local matched = 0
for _, id in ipairs(ordered) do
  local invoice, payment = inv[id], paid[id]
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

rover.result({ matched = matched, exceptions = exceptions })
