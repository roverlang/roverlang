local function read_manifest()
    local ok, manifest = pcall(json.read, "input/manifest.json")
    if not ok then
        error("Unable to read manifest", 0)
    end
    if type(manifest) ~= "table"
        or (next(manifest) == nil and json.encode(manifest) ~= "[]") then
        error("Invalid manifest", 0)
    end

    local expected = {}
    for index, record in pairs(manifest) do
        if type(index) ~= "number" or type(record) ~= "table" then
            error("Invalid manifest", 0)
        end

        local name, digest = record.path, record.sha256
        if type(name) ~= "string" or name == ""
            or name:find("[\\:%z]") or name:find("//", 1, true)
            or name:sub(1, 1) == "/" or name:sub(-1) == "/"
            or type(digest) ~= "string" or #digest ~= 64
            or digest:find("[^0-9a-f]") then
            error("Invalid manifest record", 0)
        end
        for component in name:gmatch("[^/]+") do
            if component == "." or component == ".." then
                error("Invalid manifest path", 0)
            end
        end
        if expected[name] ~= nil then
            error("Duplicate manifest path", 0)
        end
        expected[name] = digest
    end
    return expected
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

local function inspect(expected)
    local root = "input/dist"
    local windows = system.os() == "windows"
    local missing, changed, unexpected = json.array(), json.array(), json.array()

    for _, relative in ipairs(fs.walk(root)) do
        local filename = path.join({root, relative})
        if fs.stat(filename).kind == "file" then
            local name = relative
            if windows then
                name = relative:gsub("\\", "/")
            end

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
        ready = #missing == 0 and #changed == 0 and #unexpected == 0,
    }
end

rover.input()
local expected = read_manifest()
local ok, result = pcall(inspect, expected)
if not ok then
    error("Unable to inspect release bundle", 0)
end
rover.result(result)
