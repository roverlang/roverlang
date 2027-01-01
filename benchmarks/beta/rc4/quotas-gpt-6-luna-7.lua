local quotas = json.read(path.join({"input", "quotas.json"}))
local usage = json.read(path.join({"input", "usage.json"}))

local function valid_integer(value)
  return type(value) == "number"
    and value >= 0
    and value <= 1000000000
    and value == math.floor(value)
end

if type(quotas) ~= "table" or type(usage) ~= "table"
    or #quotas > 200 or #usage > 200 then
  error("invalid input")
end

local limits = {}
for _, row in ipairs(quotas) do
  if type(row) ~= "table"
      or type(row.team) ~= "string" or row.team == ""
      or not valid_integer(row.limit)
      or limits[row.team] ~= nil then
    error("invalid input")
  end
  limits[row.team] = row.limit
end

local totals = {}
local total_bytes = 0
for _, row in ipairs(usage) do
  if type(row) ~= "table"
      or type(row.team) ~= "string" or row.team == ""
      or not valid_integer(row.bytes)
      or limits[row.team] == nil then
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
