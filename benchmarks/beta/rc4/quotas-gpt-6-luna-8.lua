local quotas = json.read("input/quotas.json")
local usage = json.read("input/usage.json")

local function valid_rows(rows)
  if type(rows) ~= "table" or #rows > 200 then
    error("invalid input")
  end
  for key in pairs(rows) do
    if type(key) ~= "number" or key < 1 or key > #rows or key % 1 ~= 0 then
      error("invalid input")
    end
  end
end

valid_rows(quotas)
valid_rows(usage)

local limits = {}
for _, row in ipairs(quotas) do
  if type(row) ~= "table"
    or type(row.team) ~= "string" or row.team == ""
    or type(row.limit) ~= "number" or row.limit % 1 ~= 0
    or row.limit < 0 or row.limit > 1000000000 then
    error("invalid input")
  end
  if limits[row.team] ~= nil then
    error("invalid input")
  end
  limits[row.team] = row.limit
end

local totals = {}
local total_bytes = 0
for _, row in ipairs(usage) do
  if type(row) ~= "table"
    or type(row.team) ~= "string" or row.team == ""
    or type(row.bytes) ~= "number" or row.bytes % 1 ~= 0
    or row.bytes < 0 or row.bytes > 1000000000 then
    error("invalid input")
  end
  if limits[row.team] == nil then
    error("invalid input")
  end
  totals[row.team] = (totals[row.team] or 0) + row.bytes
  total_bytes = total_bytes + row.bytes
end

local over = json.array()
for team, bytes in pairs(totals) do
  if bytes > limits[team] then
    over[#over + 1] = {team = team, excess = bytes - limits[team]}
  end
end

table.sort(over, function(a, b)
  if a.excess ~= b.excess then
    return a.excess > b.excess
  end
  return a.team < b.team
end)

rover.result({over = over, total_bytes = total_bytes})
