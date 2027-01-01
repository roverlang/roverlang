rover.input()

local function read_rows(filename)
    local read_ok, contents = pcall(fs.read, filename)
    if not read_ok then
        error("Cannot read input file", 0)
    end
    if not contents:match("^%s*%[") then
        error("Expected a JSON array", 0)
    end

    local decode_ok, rows = pcall(json.decode, contents)
    if not decode_ok then
        error("Invalid JSON", 0)
    end
    if #rows > 200 then
        error("Too many rows", 0)
    end
    return rows
end

local function read_record(record, field)
    if type(record) ~= "table" then
        error("Invalid record", 0)
    end
    local team = record.team
    if type(team) ~= "string" or team == "" then
        error("Invalid team name", 0)
    end
    local amount = record[field]
    if type(amount) ~= "number" or amount < 0 or amount > 1000000000
        or amount % 1 ~= 0 then
        error("Invalid amount", 0)
    end
    return team, amount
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
for _, record in ipairs(read_rows("input/quotas.json")) do
    local team, limit = read_record(record, "limit")
    if teams[team] ~= nil then
        error("Duplicate quota team", 0)
    end
    teams[team] = {limit = limit, bytes = 0}
end

local total_bytes = 0
for _, record in ipairs(read_rows("input/usage.json")) do
    local team, bytes = read_record(record, "bytes")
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
    return byte_less(left.team, right.team)
end)

rover.result({over = over, total_bytes = total_bytes})
