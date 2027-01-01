local function read_rows(filename)
    local read_ok, contents = pcall(fs.read, filename)
    if not read_ok then
        error("Unable to read input file", 0)
    end
    if not contents:match("^[ \t\r\n]*%[") then
        error("Expected a JSON array", 0)
    end

    local decode_ok, rows = pcall(json.decode, contents)
    if not decode_ok or type(rows) ~= "table" then
        error("Invalid JSON array", 0)
    end
    if #rows > 200 then
        error("Too many rows", 0)
    end
    return rows
end

local function read_record(row, field)
    if type(row) ~= "table" or type(row.team) ~= "string" or row.team == "" then
        error("Invalid team name", 0)
    end

    local value = row[field]
    if type(value) ~= "number" or value < 0 or value > 1000000000 or value % 1 ~= 0 then
        error("Invalid quota or usage value", 0)
    end
    return row.team, value
end

local function team_name_less(left, right)
    for index = 1, math.min(#left, #right) do
        local left_byte, right_byte = left:byte(index), right:byte(index)
        if left_byte ~= right_byte then
            return left_byte < right_byte
        end
    end
    return #left < #right
end

local teams = {}
local quotas = read_rows("input/quotas.json")
for index = 1, #quotas do
    local team, limit = read_record(quotas[index], "limit")
    if teams[team] ~= nil then
        error("Duplicate quota team", 0)
    end
    teams[team] = {limit = limit, bytes = 0}
end

local total_bytes = 0
local usage = read_rows("input/usage.json")
for index = 1, #usage do
    local team, bytes = read_record(usage[index], "bytes")
    local quota = teams[team]
    if quota == nil then
        error("Unknown usage team", 0)
    end
    quota.bytes = quota.bytes + bytes
    total_bytes = total_bytes + bytes
end

local over = json.array()
for team, quota in pairs(teams) do
    if quota.bytes > quota.limit then
        over[#over + 1] = {team = team, excess = quota.bytes - quota.limit}
    end
end

table.sort(over, function(left, right)
    if left.excess ~= right.excess then
        return left.excess > right.excess
    end
    return team_name_less(left.team, right.team)
end)

rover.result({over = over, total_bytes = total_bytes})
