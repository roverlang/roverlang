local function read_manifest()
    local records = json.read("input/manifest.json")
    if type(records) ~= "table" or (#records == 0 and json.encode(records) ~= "[]") then
        error("invalid manifest", 0)
    end

    local expected = {}
    for _, record in ipairs(records) do
        if type(record) ~= "table" then
            error("invalid manifest record", 0)
        end

        local name, digest = record.path, record.sha256
        if type(name) ~= "string" or name == ""
            or name:find("\\", 1, true) or name:find(":", 1, true)
            or name:find("\0", 1, true)
            or name:sub(1, 1) == "/" or name:sub(-1) == "/"
            or name:find("//", 1, true)
            or type(digest) ~= "string" or #digest ~= 64
            or not digest:match("^[0-9a-f]+$")
            or expected[name] ~= nil then
            error("invalid manifest record", 0)
        end

        for component in name:gmatch("[^/]+") do
            if component == "." or component == ".." then
                error("invalid manifest path", 0)
            end
        end
        expected[name] = digest
    end
    return expected
end

local function byte_less(left, right)
    for index = 1, math.min(#left, #right) do
        local first, second = left:byte(index), right:byte(index)
        if first ~= second then
            return first < second
        end
    end
    return #left < #right
end

local function inspect(expected)
    local root = "input/dist"
    local missing, changed, unexpected = json.array(), json.array(), json.array()
    local windows = system.os() == "windows"

    for _, relative in ipairs(fs.walk(root)) do
        local name = relative
        if windows then
            name = relative:gsub("\\", "/")
        end

        local filename = root .. "/" .. name
        if fs.stat(filename).kind == "file" then
            local digest = expected[name]
            if digest == nil then
                unexpected[#unexpected + 1] = name
            else
                if hash.sha256(filename) ~= digest then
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

local manifest_ok, expected = pcall(read_manifest)
if not manifest_ok then
    error("invalid or unreadable manifest", 0)
end

local inspection_ok, result = pcall(inspect, expected)
if not inspection_ok then
    error("bundle inspection failed", 0)
end

rover.result(result)
