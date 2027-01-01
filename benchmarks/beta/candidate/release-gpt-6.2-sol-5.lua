local function load_manifest()
    local manifest = json.read("input/manifest.json")
    if type(manifest) ~= "table" then
        error("invalid manifest", 0)
    end

    local length = #manifest
    if length == 0 and json.encode(manifest) ~= "[]" then
        error("invalid manifest", 0)
    end

    local expected = {}
    local count = 0
    for index, record in pairs(manifest) do
        if type(index) ~= "number" or index % 1 ~= 0
            or index < 1 or index > length or type(record) ~= "table" then
            error("invalid manifest", 0)
        end

        local name = record.path
        local digest = record.sha256
        if type(name) ~= "string" or name == ""
            or name:find("[\\:%z]") or name:sub(1, 1) == "/"
            or name:sub(-1) == "/" or name:find("//", 1, true)
            or type(digest) ~= "string" or #digest ~= 64
            or not digest:match("^[0-9a-f]+$") then
            error("invalid manifest", 0)
        end

        for component in name:gmatch("[^/]+") do
            if component == "." or component == ".." then
                error("invalid manifest", 0)
            end
        end

        if expected[name] ~= nil then
            error("duplicate manifest path", 0)
        end
        expected[name] = digest
        count = count + 1
    end

    if count ~= length then
        error("invalid manifest", 0)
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
    local missing = json.array()
    local changed = json.array()
    local unexpected = json.array()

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
        ready = #missing == 0 and #changed == 0 and #unexpected == 0
    }
end

if not pcall(rover.input) then
    error("invalid input", 0)
end

local manifest_ok, expected = pcall(load_manifest)
if not manifest_ok then
    if expected == "duplicate manifest path" then
        error("duplicate manifest path", 0)
    end
    error("invalid or unreadable manifest", 0)
end

local inspection_ok, result = pcall(inspect, expected)
if not inspection_ok then
    error("bundle inspection failed", 0)
end

rover.result(result)
