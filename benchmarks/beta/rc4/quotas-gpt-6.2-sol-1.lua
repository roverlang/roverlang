rover.input()

local function read_rows(filename)
    local ok, rows = pcall(function()
        local contents = fs.read(filename)
        if not contents:match("^[ \t\r\n]*%[") then
            error("expected an array", 0)
        end
        return json.decode(contents)
    end)
    if not ok or type(rows) ~= "table" or #rows > 200 then
        error("invalid input file", 0)
    end
    return rows
end

local function read_record(row, amount_field)
    if type(row) ~= "table" or type(row.team) ~= "string" or row.team == "" then
        error("invalid team", 0)
    end
    local amount = row[amount_field]
    if type(amount) ~= "number" or amount < 0 or amount > 1000000000
        or amount % 1 ~= 0 then
        error("invalid amount", 0)
    end
    return row.team, amount
end

local teams = {}
for _, row in ipairs(read_rows("input/quotas.json")) do
    local team, limit = read_record(row, "limit")
    if teams[team] ~= nil then
        error("duplicate quota team", 0)
    end
    teams[team] = {limit = limit, bytes = 0}
end

local total_bytes = 0
for _, row in ipairs(read_rows("input/usage.json")) do
    local team, bytes = read_record(row, "bytes")
    local quota = teams[team]
    if quota == nil then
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

table.sort(over, function(a, b)
    if a.excess ~= b.excess then
        return a.excess > b.excess
    end
    for i = 1, math.min(#a.team, #b.team) do
        local left, right = a.team:byte(i), b.team:byte(i)
        if left ~= right then
            return left < right
        end
    end
    return #a.team < #b.team
end)

rover.result({over = over, total_bytes = total_bytes})
