local quotas = json.decode(fs.read("input/quotas.json"))
local usage = json.decode(fs.read("input/usage.json"))

local function valid_rows(rows, field)
  if type(rows) ~= "table" or #rows > 200 then error("invalid input") end
  for i = 1, #rows do
    local row = rows[i]
    if type(row) ~= "table" or type(row.team) ~= "string" or row.team == "" then
      error("invalid input")
    end
    local n = row[field]
    if type(n) ~= "number" or n % 1 ~= 0 or n < 0 or n > 1000000000 then
      error("invalid input")
    end
  end
end

valid_rows(quotas, "limit")
valid_rows(usage, "bytes")

local limits = {}
for i = 1, #quotas do
  local row = quotas[i]
  if limits[row.team] ~= nil then error("invalid input") end
  limits[row.team] = row.limit
end

local totals = {}
local total_bytes = 0
for i = 1, #usage do
  local row = usage[i]
  if limits[row.team] == nil then error("invalid input") end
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
