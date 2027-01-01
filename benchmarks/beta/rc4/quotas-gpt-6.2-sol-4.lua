local function read_rows(filename)
    local read_ok, contents = pcall(fs.read, path.join({"input", filename}))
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

local function validate_row(row, field)
    if type(row) ~= "table" or type(row.team) ~= "string" or row.team == "" then
        error("Invalid team name", 0)
    end
    local amount = row[field]
    if type(amount) ~= "number" or amount < 0 or amount > 1000000000
        or amount % 1 ~= 0 then
        error("Invalid byte count", 0)
    end
    return row.team, amount
end

local function bytewise_less(left, right)
    for index = 1, math.min(#left, #right) do
        local left_byte, right_byte = left:byte(index), right:byte(index)
        if left_byte ~= right_byte then
            return left_byte < right_byte
        end
    end
    return #left < #right
end

rover.input()

local teams = {}
for _, row in ipairs(read_rows("quotas.json")) do
    local team, limit = validate_row(row, "limit")
    if teams[team] ~= nil then
        error("Duplicate quota team", 0)
    end
    teams[team] = {limit = limit, used = 0}
end

local total_bytes = 0
for _, row in ipairs(read_rows("usage.json")) do
    local team, amount = validate_row(row, "bytes")
    local quota = teams[team]
    if quota == nil then
        error("Unknown usage team", 0)
    end
    quota.used = quota.used + amount
    total_bytes = total_bytes + amount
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
    return bytewise_less(left.team, right.team)
end)

rover.result({over = over, total_bytes = total_bytes})
