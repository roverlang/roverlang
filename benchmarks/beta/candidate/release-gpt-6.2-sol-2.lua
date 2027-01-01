local function invalid_manifest()
    error("invalid manifest", 0)
end

local function load_manifest()
    local text = fs.read("input/manifest.json")
    if not text:match("^[ \t\r\n]*%[") then
        invalid_manifest()
    end

    local decoded, records = pcall(json.decode, text)
    if not decoded or type(records) ~= "table" then
        invalid_manifest()
    end

    local expected = {}
    for _, record in ipairs(records) do
        if type(record) ~= "table" then
            invalid_manifest()
        end

        local name, digest = record.path, record.sha256
        if type(name) ~= "string" or name == ""
            or name:find("[\\:%z]")
            or name:sub(1, 1) == "/"
            or name:sub(-1) == "/"
            or name:find("//", 1, true)
            or type(digest) ~= "string"
            or #digest ~= 64
            or digest:find("[^0-9a-f]")
            or expected[name] ~= nil
        then
            invalid_manifest()
        end

        for component in name:gmatch("[^/]+") do
            if component == "." or component == ".." then
                invalid_manifest()
            end
        end
        expected[name] = digest
    end
    return expected
end

local function byte_less(left, right)
    local limit = math.min(#left, #right)
    for index = 1, limit do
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
        local file = path.join({root, relative})
        if fs.stat(file).kind == "file" then
            local name = relative
            if windows then
                name = name:gsub("\\", "/")
            end

            local digest = expected[name]
            if digest == nil then
                unexpected[#unexpected + 1] = name
            else
                if hash.sha256(file) ~= digest then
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

if not pcall(rover.input) then
    error("invalid input", 0)
end

local loaded, expected = pcall(load_manifest)
if not loaded then
    if expected == "invalid manifest" then
        invalid_manifest()
    end
    error("cannot read manifest", 0)
end

local inspected, result = pcall(inspect, expected)
if not inspected then
    error("cannot inspect bundle", 0)
end

rover.result(result)
