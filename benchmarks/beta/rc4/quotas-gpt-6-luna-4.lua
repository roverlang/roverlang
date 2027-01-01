local quotas = json.decode(fs.read("input/quotas.json"))
local usage = json.decode(fs.read("input/usage.json"))

local function fail()
  error("invalid input")
end

if type(quotas) ~= "table" or type(usage) ~= "table" then fail() end

local limits = {}
local quota_count = 0

for _, row in ipairs(quotas) do
  quota_count = quota_count + 1
  if quota_count > 200 or type(row) ~= "table" then fail() end
  if type(row.team) ~= "string" or row.team == "" then fail() end
  if type(row.limit) ~= "number" or row.limit < 0 or row.limit > 1000000000 or row.limit % 1 ~= 0 then fail() end
  if limits[row.team] ~= nil then fail() end
  limits[row.team] = row.limit
end

local totals = {}
local usage_count = 0
local total_bytes = 0

for _, row in ipairs(usage) do
  usage_count = usage_count + 1
  if usage_count > 200 or type(row) ~= "table" then fail() end
  if type(row.team) ~= "string" or row.team == "" then fail() end
  if type(row.bytes) ~= "number" or row.bytes < 0 or row.bytes > 1000000000 or row.bytes % 1 ~= 0 then fail() end
  if limits[row.team] == nil then fail() end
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
  if a.excess ~= b.excess then return a.excess > b.excess end
  return a.team < b.team
end)

rover.result({over = over, total_bytes = total_bytes})
