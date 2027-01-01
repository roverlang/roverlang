local quotas = json.read("input/quotas.json")
local usage = json.read("input/usage.json")

assert(type(quotas) == "table" and #quotas <= 200, "invalid quotas")
assert(type(usage) == "table" and #usage <= 200, "invalid usage")

local limits = {}
for i = 1, #quotas do
  local row = quotas[i]
  assert(type(row) == "table", "invalid quota row")
  assert(type(row.team) == "string" and #row.team > 0, "invalid team")
  assert(type(row.limit) == "number" and row.limit % 1 == 0 and row.limit >= 0 and row.limit <= 1000000000, "invalid limit")
  assert(limits[row.team] == nil, "duplicate quota team")
  limits[row.team] = row.limit
end

local totals = {}
local total_bytes = 0
for i = 1, #usage do
  local row = usage[i]
  assert(type(row) == "table", "invalid usage row")
  assert(type(row.team) == "string" and #row.team > 0, "invalid team")
  assert(type(row.bytes) == "number" and row.bytes % 1 == 0 and row.bytes >= 0 and row.bytes <= 1000000000, "invalid bytes")
  assert(limits[row.team] ~= nil, "unknown usage team")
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
  if a.excess ~= b.excess then
    return a.excess > b.excess
  end
  return a.team < b.team
end)

rover.result({over = over, total_bytes = total_bytes})
