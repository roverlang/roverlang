local function read_rows(filename)
    local contents = fs.read(path.join({"input", filename}))
    if not contents:match("^[ \t\r\n]*%[") then
        error("expected a JSON array")
    end

    local rows = json.decode(contents)
    if #rows > 200 then
        error("too many rows")
    end
    return rows
end

local function read_record(row, field)
    if type(row) ~= "table" or row == json.null
        or type(row.team) ~= "string" or row.team == "" then
        error("invalid team record")
    end

    local value = row[field]
    if type(value) ~= "number" or value < 0 or value > 1000000000
        or value ~= math.floor(value) then
        error("invalid byte count")
    end
    return row.team, math.floor(value)
end

local function byte_less(left, right)
    for i = 1, math.min(#left, #right) do
        local a, b = left:byte(i), right:byte(i)
        if a ~= b then
            return a < b
        end
    end
    return #left < #right
end

local function review()
    local teams = {}
    for _, row in ipairs(read_rows("quotas.json")) do
        local team, limit = read_record(row, "limit")
        if teams[team] then
            error("duplicate quota team")
        end
        teams[team] = {limit = limit, bytes = 0}
    end

    local total_bytes = 0
    for _, row in ipairs(read_rows("usage.json")) do
        local team, bytes = read_record(row, "bytes")
        local quota = teams[team]
        if not quota then
            error("unknown usage team")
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
        return byte_less(a.team, b.team)
    end)

    return {over = over, total_bytes = total_bytes}
end

local ok, result = pcall(review)
if not ok then
    error("quota review failed", 0)
end
rover.result(result)
