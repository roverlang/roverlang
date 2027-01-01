local quotas = json.decode(fs.read("input/quotas.json"))
local usage = json.decode(fs.read("input/usage.json"))

local function fail()
  error("invalid input")
end

local function is_array(value)
  if type(value) ~= "table" then return false end
  for key in pairs(value) do
    if type(key) ~= "number" or key < 1 or key % 1 ~= 0 then return false end
  end
  return true
end

local function valid_number(value)
  return type(value) == "number"
    and value == value
    and value % 1 == 0
    and value >= 0
    and value <= 1000000000
end

if not is_array(quotas) or not is_array(usage) then fail() end
if #quotas > 200 or #usage > 200 then fail() end

local limits = {}
for i = 1, #quotas do
  local row = quotas[i]
  if type(row) ~= "table" or type(row.team) ~= "string" or row.team == "" then fail() end
  if not valid_number(row.limit) then fail() end
  if limits[row.team] ~= nil then fail() end
  limits[row.team] = row.limit
end

local totals = {}
local total_bytes = 0
for i = 1, #usage do
  local row = usage[i]
  if type(row) ~= "table" or type(row.team) ~= "string" or row.team == "" then fail() end
  if not valid_number(row.bytes) then fail() end
  if limits[row.team] == nil then fail() end
  totals[row.team] = (totals[row.team] or 0) + row.bytes
  total_bytes = total_bytes + row.bytes
end

local over = json.array()
for team, bytes in pairs(totals) do
  local excess = bytes - limits[team]
  if excess > 0 then
    over[#over + 1] = {team = team, excess = excess}
  end
end

table.sort(over, function(a, b)
  if a.excess ~= b.excess then return a.excess > b.excess end
  return a.team < b.team
end)

rover.result({over = over, total_bytes = total_bytes})
