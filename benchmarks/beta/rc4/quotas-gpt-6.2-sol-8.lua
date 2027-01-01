local function read_rows(filename)
    local ok, contents = pcall(fs.read, path.join({"input", filename}))
    if not ok then
        error("Unable to read input file", 0)
    end
    if not contents:match("^[ \t\r\n]*%[") then
        error("Expected a JSON array", 0)
    end

    local decoded, rows = pcall(json.decode, contents)
    if not decoded then
        error("Invalid JSON input", 0)
    end
    if #rows > 200 then
        error("Too many input rows", 0)
    end
    return rows
end

local function read_record(row, field)
    if type(row) ~= "table" or type(row.team) ~= "string" or row.team == "" then
        error("Invalid team name", 0)
    end

    local value = row[field]
    if type(value) ~= "number" or value < 0 or value > 1000000000 or value % 1 ~= 0 then
        error("Invalid byte count or limit", 0)
    end
    return row.team, value
end

local teams = {}
local quotas = read_rows("quotas.json")
for i = 1, #quotas do
    local team, limit = read_record(quotas[i], "limit")
    if teams[team] ~= nil then
        error("Duplicate quota team", 0)
    end
    teams[team] = {limit = limit, used = 0}
end

local total_bytes = 0
local usage = read_rows("usage.json")
for i = 1, #usage do
    local team, bytes = read_record(usage[i], "bytes")
    local quota = teams[team]
    if quota == nil then
        error("Unknown usage team", 0)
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
