local function invalid_manifest()
    error("invalid manifest", 0)
end

local function valid_path(name)
    if type(name) ~= "string" or name == "" or
        name:sub(1, 1) == "/" or name:sub(-1) == "/" or
        name:find("//", 1, true) or name:find("\\", 1, true) or
        name:find(":", 1, true) or name:find("\0", 1, true) then
        return false
    end

    for component in name:gmatch("[^/]+") do
        if component == "." or component == ".." then
            return false
        end
    end

    return true
end

local function read_manifest()
    local manifest = json.read("input/manifest.json")
    if type(manifest) ~= "table" then
        invalid_manifest()
    end

    local length = #manifest
    if length == 0 and json.encode(manifest) ~= "[]" then
        invalid_manifest()
    end

    for key in pairs(manifest) do
        if type(key) ~= "number" or key % 1 ~= 0 or key < 1 or key > length then
            invalid_manifest()
        end
    end

    local expected = {}
    local names = {}
    for index = 1, length do
        local record = manifest[index]
        if type(record) ~= "table" then
            invalid_manifest()
        end

        local name, digest = record.path, record.sha256
        if not valid_path(name) or expected[name] ~= nil or
            type(digest) ~= "string" or #digest ~= 64 or
            not digest:match("^[0-9a-f]+$") then
            invalid_manifest()
        end

        expected[name] = digest
        names[index] = name
    end

    return expected, names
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

local function inspect(expected, names)
    local root = "input/dist"
    local missing, changed, unexpected = json.array(), json.array(), json.array()

    for _, name in ipairs(fs.walk(root)) do
        local file = root .. "/" .. name
        if fs.stat(file).kind == "file" then
            local digest = expected[name]
            if digest == nil then
                unexpected[#unexpected + 1] = name
            elseif hash.sha256(file) ~= digest then
                changed[#changed + 1] = name
            end
            expected[name] = nil
        end
    end

    for _, name in ipairs(names) do
        if expected[name] ~= nil then
            missing[#missing + 1] = name
        end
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

rover.input()

local manifest_ok, expected, names = pcall(read_manifest)
if not manifest_ok then
    error("invalid or unreadable manifest", 0)
end

local inspection_ok, result = pcall(inspect, expected, names)
if not inspection_ok then
    error("bundle inspection failed", 0)
end

rover.result(result)
