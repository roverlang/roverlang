local function inspect()
    rover.input()

    local manifest = json.read("input/manifest.json")
    if type(manifest) ~= "table"
        or (manifest[1] == nil and json.encode(manifest) ~= "[]")
    then
        error("invalid manifest", 0)
    end

    local expected = {}
    for _, record in ipairs(manifest) do
        if type(record) ~= "table" then
            error("invalid manifest record", 0)
        end

        local name = record.path
        local digest = record.sha256
        if type(name) ~= "string" or name == ""
            or name:find("[\\:%z]")
            or name:sub(1, 1) == "/"
            or name:sub(-1) == "/"
            or name:find("//", 1, true)
            or ("/" .. name .. "/"):find("/./", 1, true)
            or ("/" .. name .. "/"):find("/../", 1, true)
            or type(digest) ~= "string"
            or #digest ~= 64
            or not digest:match("^[0-9a-f]+$")
        then
            error("invalid manifest record", 0)
        end

        if expected[name] ~= nil then
            error("duplicate manifest path", 0)
        end
        expected[name] = digest
    end

    local missing = json.array()
    local changed = json.array()
    local unexpected = json.array()
    local root = "input/dist"
    local windows = system.os() == "windows"

    for _, relative_path in ipairs(fs.walk(root)) do
        local file = path.join({root, relative_path})
        if fs.stat(file).kind == "file" then
            local name = relative_path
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

    local function byte_order(left, right)
        for index = 1, math.min(#left, #right) do
            local a, b = left:byte(index), right:byte(index)
            if a ~= b then
                return a < b
            end
        end
        return #left < #right
    end

    table.sort(missing, byte_order)
    table.sort(changed, byte_order)
    table.sort(unexpected, byte_order)

    return {
        missing = missing,
        changed = changed,
        unexpected = unexpected,
        ready = #missing == 0 and #changed == 0 and #unexpected == 0
    }
end

local ok, result = pcall(inspect)
if not ok then
    if result == "invalid manifest"
        or result == "invalid manifest record"
        or result == "duplicate manifest path"
    then
        error(result, 0)
    end
    error("bundle inspection failed", 0)
end

rover.result(result)
