local quotas = json.decode(fs.read("input/quotas.json"))
local usage = json.decode(fs.read("input/usage.json"))

local function valid_rows(rows)
  if type(rows) ~= "table" or #rows > 200 then
    error("invalid input")
  end
  for i = 1, #rows do
    if type(rows[i]) ~= "table" then
      error("invalid input")
    end
  end
end

local function valid_name(name)
  return type(name) == "string" and #name > 0
end

local function valid_number(value)
  return type(value) == "number"
    and value >= 0
    and value <= 1000000000
    and value % 1 == 0
end

valid_rows(quotas)
valid_rows(usage)

local limits = {}
for i = 1, #quotas do
  local row = quotas[i]
  if not valid_name(row.team) or not valid_number(row.limit) or limits[row.team] ~= nil then
    error("invalid input")
  end
  limits[row.team] = row.limit
end

local totals = {}
local total_bytes = 0
for i = 1, #usage do
  local row = usage[i]
  if not valid_name(row.team) or not valid_number(row.bytes) or limits[row.team] == nil then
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
