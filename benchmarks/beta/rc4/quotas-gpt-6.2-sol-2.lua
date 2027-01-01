local function read_rows(filename)
    local read_ok, contents = pcall(fs.read, filename)
    if not read_ok then
        error("cannot read input file", 0)
    end
    if not contents:match("^[ \t\r\n]*%[") then
        error("expected a JSON array", 0)
    end

    local decode_ok, rows = pcall(json.decode, contents)
    if not decode_ok or type(rows) ~= "table" then
        error("invalid JSON array", 0)
    end
    if #rows > 200 then
        error("too many rows", 0)
    end
    return rows
end

local function validate_row(row, field)
    if type(row) ~= "table" or row == json.null
        or type(row.team) ~= "string" or row.team == "" then
        error("invalid team record", 0)
    end

    local value = row[field]
    if type(value) ~= "number" or value < 0
        or value > 1000000000 or value % 1 ~= 0 then
        error("invalid numeric value", 0)
    end
    return row.team, value
end

local function byte_less(left, right)
    for i = 1, math.min(#left, #right) do
        local left_byte, right_byte = left:byte(i), right:byte(i)
        if left_byte ~= right_byte then
            return left_byte < right_byte
        end
    end
    return #left < #right
end

local teams = {}
local quotas = read_rows("input/quotas.json")
for i = 1, #quotas do
    local team, limit = validate_row(quotas[i], "limit")
    if teams[team] then
        error("duplicate quota team", 0)
    end
    teams[team] = {limit = limit, bytes = 0}
end

local total_bytes = 0
local usage = read_rows("input/usage.json")
for i = 1, #usage do
    local team, bytes = validate_row(usage[i], "bytes")
    local quota = teams[team]
    if not quota then
        error("unknown usage team", 0)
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
    return byte_less(left.team, right.team)
end)

rover.result({over = over, total_bytes = total_bytes})
