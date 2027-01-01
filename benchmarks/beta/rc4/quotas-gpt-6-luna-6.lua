local quotas = json.read("input/quotas.json")
local usage = json.read("input/usage.json")

if type(quotas) ~= "table" or type(usage) ~= "table" then
  error("invalid input")
end

local function is_array(t)
  if type(t) ~= "table" then return false end
  local count, max = 0, 0
  for k in pairs(t) do
    if type(k) ~= "number" or k < 1 or k % 1 ~= 0 then return false end
    count = count + 1
    if k > max then max = k end
  end
  return count == max
end

if not is_array(quotas) or not is_array(usage) or #quotas > 200 or #usage > 200 then
  error("invalid input")
end

local limits = {}
local function valid_name(name)
  return type(name) == "string" and #name > 0
end
local function valid_number(n)
  return type(n) == "number" and n % 1 == 0 and n >= 0 and n <= 1000000000
end

for _, row in ipairs(quotas) do
  if type(row) ~= "table" or not valid_name(row.team) or not valid_number(row.limit) or limits[row.team] ~= nil then
    error("invalid input")
  end
  limits[row.team] = row.limit
end

local totals = {}
local total_bytes = 0
for _, row in ipairs(usage) do
  if type(row) ~= "table" or not valid_name(row.team) or not valid_number(row.bytes) or limits[row.team] == nil then
    error("invalid input")
  end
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
