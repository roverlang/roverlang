local function read_rows(filename)
    local ok, rows = pcall(json.read, filename)
    if not ok then
        error("cannot read " .. filename, 0)
    end
    if type(rows) ~= "table" then
        error("expected an array", 0)
    end

    local length = #rows
    if length > 200 then
        error("too many rows", 0)
    end
    local count = 0
    for key in pairs(rows) do
        if type(key) ~= "number" or key % 1 ~= 0 or key < 1 or key > length then
            error("expected an array", 0)
        end
        count = count + 1
    end
    if count ~= length or (count == 0 and json.encode(rows) ~= "[]") then
        error("expected an array", 0)
    end
    return rows
end

local function read_record(row, field)
    if type(row) ~= "table" or type(row.team) ~= "string" or row.team == "" then
        error("invalid team name", 0)
    end
    local value = row[field]
    if type(value) ~= "number" or value < 0 or value > 1000000000 or value % 1 ~= 0 then
        error("invalid " .. field, 0)
    end
    return row.team, math.floor(value)
end

local function byte_less(left, right)
    for index = 1, math.min(#left, #right) do
        local left_byte, right_byte = left:byte(index), right:byte(index)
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
        error("unknown usage team", 0)
    end
    quota.used = quota.used + bytes
    total_bytes = total_bytes + bytes
end

local over = json.array()
for team, quota in pairs(teams) do
    local excess = quota.used - quota.limit
    if excess > 0 then
        over[#over + 1] = {team = team, excess = excess}
    end
end

table.sort(over, function(left, right)
    if left.excess ~= right.excess then
        return left.excess > right.excess
    end
    return byte_less(left.team, right.team)
end)

rover.result({over = over, total_bytes = total_bytes})
