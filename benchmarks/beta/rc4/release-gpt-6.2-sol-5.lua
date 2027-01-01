local function read_manifest()
    rover.input()
    local manifest = json.read("input/manifest.json")
    if type(manifest) ~= "table"
        or (#manifest == 0 and json.encode(manifest) ~= "[]") then
        error("invalid manifest", 0)
    end

    local expected = {}
    for _, record in ipairs(manifest) do
        if type(record) ~= "table" then
            error("invalid manifest record", 0)
        end

        local relative_path = record.path
        local digest = record.sha256
        if type(relative_path) ~= "string" or relative_path == ""
            or relative_path:find("\\", 1, true)
            or relative_path:find(":", 1, true)
            or relative_path:find("\0", 1, true)
            or relative_path:sub(1, 1) == "/"
            or relative_path:sub(-1) == "/"
            or relative_path:find("//", 1, true)
            or type(digest) ~= "string" or #digest ~= 64
            or not digest:match("^[0-9a-f]+$") then
            error("invalid manifest record", 0)
        end

        for component in relative_path:gmatch("[^/]+") do
            if component == "." or component == ".." then
                error("invalid manifest path", 0)
            end
        end

        if expected[relative_path] ~= nil then
            error("duplicate manifest path", 0)
        end
        expected[relative_path] = digest
    end
    return expected
end

local function byte_less(left, right)
    for index = 1, math.min(#left, #right) do
        local left_byte, right_byte = left:byte(index), right:byte(index)
        if left_byte ~= right_byte then
            return left_byte < right_byte
        end
    end
    return #left < #right
end

local function inspect(expected)
    local root = path.join({"input", "dist"})
    local windows_paths = path.join({"a", "b"}) == "a\\b"
    local missing, changed, unexpected = json.array(), json.array(), json.array()

    for _, relative_path in ipairs(fs.walk(root)) do
        local filename = path.join({root, relative_path})
        if fs.stat(filename).kind == "file" then
            local name = relative_path
            if windows_paths then
                name = name:gsub("\\", "/")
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

    for relative_path in pairs(expected) do
        missing[#missing + 1] = relative_path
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

local valid, expected = pcall(read_manifest)
if not valid then
    error("unable to read a valid manifest", 0)
end

local inspected, result = pcall(inspect, expected)
if not inspected then
    error("bundle inspection failed", 0)
end

rover.result(result)
