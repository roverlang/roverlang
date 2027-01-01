local function read_rows(filename)
    local read_ok, content = pcall(fs.read, filename)
    if not read_ok then
        error("cannot read input file", 0)
    end
    if not content:match("^[ \t\r\n]*%[") then
        error("expected a JSON array", 0)
    end

    local decode_ok, rows = pcall(json.decode, content)
    if not decode_ok or type(rows) ~= "table" then
        error("invalid JSON array", 0)
    end
    if #rows > 200 then
        error("too many rows", 0)
    end
    return rows
end

local function read_record(row, field)
    if type(row) ~= "table" then
        error("invalid record", 0)
    end

    local team = row.team
    if type(team) ~= "string" or team == "" then
        error("invalid team name", 0)
    end

    local value = row[field]
    if type(value) ~= "number" or value < 0 or value > 1000000000
        or value % 1 ~= 0 then
        error("invalid " .. field, 0)
    end
    return team, math.floor(value)
end

local function byte_less(left, right)
    for index = 1, math.min(#left, #right) do
        local left_byte = left:byte(index)
        local right_byte = right:byte(index)
        if left_byte ~= right_byte then
            return left_byte < right_byte
        end
    end
    return #left < #right
end

local teams = {}
for _, row in ipairs(read_rows("input/quotas.json")) do
    local team, limit = read_record(row, "limit")
    if teams[team] ~= nil then
        error("duplicate quota team", 0)
    end
    teams[team] = {limit = limit, used = 0}
end

local total_bytes = 0
for _, row in ipairs(read_rows("input/usage.json")) do
    local team, bytes = read_record(row, "bytes")
    local quota = teams[team]
    if quota == nil then
        error("usage for unknown team", 0)
    end
    quota.used = quota.used + bytes
    total_bytes = total_bytes + bytes
end

local over = json.array()
for team, quota in pairs(teams) do
    if quota.used > quota.limit then
        over[#over + 1] = {team = team, excess = quota.used - quota.limit}
    end
end

table.sort(over, function(left, right)
    if left.excess ~= right.excess then
        return left.excess > right.excess
    end
    return byte_less(left.team, right.team)
end)

rover.result({over = over, total_bytes = total_bytes})
