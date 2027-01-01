local function valid_path(name)
    if type(name) ~= "string" or name == ""
        or name:find("[\\:%z]")
        or name:sub(1, 1) == "/"
        or name:sub(-1) == "/"
        or name:find("//", 1, true) then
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
    if type(manifest) ~= "table"
        or (#manifest == 0 and json.encode(manifest) ~= "[]") then
        error("invalid manifest", 0)
    end

    local expected = {}
    for _, record in ipairs(manifest) do
        if type(record) ~= "table" then
            error("invalid manifest", 0)
        end

        local name, digest = record.path, record.sha256
        if not valid_path(name) or expected[name] ~= nil
            or type(digest) ~= "string" or #digest ~= 64
            or not digest:match("^[0-9a-f]+$") then
            error("invalid manifest", 0)
        end
        expected[name] = digest
    end
    return expected
end

local function inspect(expected)
    local root = "input/dist"
    local native_backslashes = path.join({"a", "b"}) == "a\\b"
    local missing, changed, unexpected = json.array(), json.array(), json.array()

    for _, relative_path in ipairs(fs.walk(root)) do
        local file = path.join({root, relative_path})
        if fs.stat(file).kind == "file" then
            local name = relative_path
            if native_backslashes then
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

    table.sort(missing)
    table.sort(changed)
    table.sort(unexpected)

    return {
        missing = missing,
        changed = changed,
        unexpected = unexpected,
        ready = #missing == 0 and #changed == 0 and #unexpected == 0
    }
end

rover.input()

local manifest_ok, expected = pcall(read_manifest)
if not manifest_ok then
    error("invalid or unreadable manifest", 0)
end

local inspected, result = pcall(inspect, expected)
if not inspected then
    error("bundle inspection failed", 0)
end

rover.result(result)
