local function valid_path(name)
    if type(name) ~= "string" or name == "" or
        name:find("\\", 1, true) or name:find(":", 1, true) or
        name:find("\0", 1, true) or name:sub(1, 1) == "/" or
        name:sub(-1) == "/" or name:find("//", 1, true) then
        return false
    end

    for segment in name:gmatch("[^/]+") do
        if segment == "." or segment == ".." then
            return false
        end
    end
    return true
end

local function byte_less(left, right)
    for index = 1, math.min(#left, #right) do
        local a, b = left:byte(index), right:byte(index)
        if a ~= b then
            return a < b
        end
    end
    return #left < #right
end

local function read_manifest()
    local records = json.read("input/manifest.json")
    if type(records) ~= "table" or
        (#records == 0 and json.encode(records) ~= "[]") then
        error("invalid manifest", 0)
    end

    local expected = {}
    for _, record in ipairs(records) do
        if type(record) ~= "table" or not valid_path(record.path) or
            type(record.sha256) ~= "string" or #record.sha256 ~= 64 or
            not record.sha256:match("^[0-9a-f]+$") or
            expected[record.path] ~= nil then
            error("invalid manifest", 0)
        end
        expected[record.path] = record.sha256
    end
    return expected
end

local function inspect(expected)
    local root = "input/dist"
    local missing = json.array()
    local changed = json.array()
    local unexpected = json.array()

    local native_separator = path.join({"a", "b"}):sub(2, 2)
    for _, relative in ipairs(fs.walk(root)) do
        local file = root .. "/" .. relative
        if fs.stat(file).kind == "file" then
            local name = relative
            if native_separator == "\\" then
                name = relative:gsub("\\", "/")
            end

            local checksum = expected[name]
            if checksum == nil then
                unexpected[#unexpected + 1] = name
            else
                if hash.sha256(file) ~= checksum then
                    changed[#changed + 1] = name
                end
                expected[name] = nil
            end
        end
    end

    for name in pairs(expected) do
        missing[#missing + 1] = name
    end
    table.sort(missing, byte_less)
    table.sort(changed, byte_less)
    table.sort(unexpected, byte_less)

    return {
        missing = missing,
        changed = changed,
        unexpected = unexpected,
        ready = #missing == 0 and #changed == 0 and #unexpected == 0
    }
end

if not pcall(rover.input) then
    error("invalid input", 0)
end

local manifest_ok, expected = pcall(read_manifest)
if not manifest_ok then
    error("invalid or unreadable manifest", 0)
end

local inspection_ok, result = pcall(inspect, expected)
if not inspection_ok then
    error("bundle inspection failed", 0)
end

rover.result(result)
