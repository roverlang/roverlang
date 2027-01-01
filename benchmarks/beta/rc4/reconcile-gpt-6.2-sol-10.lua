local input_ok = pcall(rover.input)
if not input_ok then
  error("invalid input", 0)
end

local function invalid_csv()
  error("invalid CSV", 0)
end

local function read_rows(filename, consume)
  local ok, contents = pcall(fs.read, filename)
  if not ok then
    error("unable to read CSV", 0)
  end

  local position = 1
  local length = #contents

  local function read_field()
    if contents:sub(position, position) == '"' then
      local start = position + 1
      local closing = contents:find('"', start, true)
      while closing and contents:sub(closing + 1, closing + 1) == '"' do
        closing = contents:find('"', closing + 2, true)
      end
      if not closing then
        invalid_csv()
      end
      position = closing + 1
      local field = contents:sub(start, closing - 1):gsub('""', '"')
      return field
    end

    local ending = contents:find('[,"\r\n]', position) or length + 1
    local field = contents:sub(position, ending - 1)
    position = ending
    return field
  end

  local function read_row()
    local id = read_field()
    if contents:sub(position, position) ~= "," then
      invalid_csv()
    end
    position = position + 1
    local cents = read_field()

    if position <= length then
      local separator = contents:sub(position, position)
      if separator == "\n" then
        position = position + 1
      elseif separator == "\r" and contents:sub(position + 1, position + 1) == "\n" then
        position = position + 2
      else
        invalid_csv()
      end
    end
    return id, cents
  end

  local id_header, cents_header = read_row()
  if id_header ~= "id" or cents_header ~= "cents" then
    error("invalid CSV header", 0)
  end

  local row_count = 0
  while position <= length do
    row_count = row_count + 1
    if row_count > 1000 then
      error("too many CSV rows", 0)
    end

    local id, digits = read_row()
    if id == "" then
      error("empty ID", 0)
    end
    if digits == "" or digits:find("[^0-9]") then
      error("invalid cents", 0)
    end

    local cents = 0
    local first_nonzero = digits:find("[1-9]")
    if first_nonzero then
      if #digits - first_nonzero + 1 > 10 then
        error("cents out of range", 0)
      end
      cents = tonumber(digits:sub(first_nonzero))
      if cents > 1000000000 then
        error("cents out of range", 0)
      end
    end
    consume(id, cents)
  end
end

local invoices = {}
local payments = {}

read_rows("input/invoices.csv", function(id, cents)
  if invoices[id] ~= nil then
    error("duplicate invoice ID", 0)
  end
  invoices[id] = cents
end)

read_rows("input/payments.csv", function(id, cents)
  payments[id] = (payments[id] or 0) + cents
end)

local matched = 0
local exceptions = json.array()

for id, invoice in pairs(invoices) do
  local paid = payments[id]
  if paid == nil then
    exceptions[#exceptions + 1] = {id = id, kind = "unpaid", delta = invoice}
  elseif invoice == paid then
    matched = matched + 1
  else
    exceptions[#exceptions + 1] = {id = id, kind = "balance", delta = invoice - paid}
  end
end

for id, paid in pairs(payments) do
  if invoices[id] == nil then
    exceptions[#exceptions + 1] = {id = id, kind = "orphan", delta = -paid}
  end
end

table.sort(exceptions, function(left, right)
  local a, b = left.id, right.id
  for index = 1, math.min(#a, #b) do
    local a_byte, b_byte = a:byte(index), b:byte(index)
    if a_byte ~= b_byte then
      return a_byte < b_byte
    end
  end
  return #a < #b
end)

rover.result({matched = matched, exceptions = exceptions})
