local function valid_path(name)
    if type(name) ~= "string" or name == "" or
        name:find("\\", 1, true) or name:find(":", 1, true) or
        name:find("\0", 1, true) then
        return false
    end

    for segment in (name .. "/"):gmatch("([^/]*)/") do
        if segment == "" or segment == "." or segment == ".." then
            return false
        end
    end
    return true
end

local function read_manifest()
    local records = json.read("input/manifest.json")
    if type(records) ~= "table" or
        (next(records) == nil and json.encode(records) ~= "[]") then
        error("invalid manifest", 0)
    end

    local expected = {}
    local count = #records
    for index, record in pairs(records) do
        if type(index) ~= "number" or index < 1 or index > count or
            index % 1 ~= 0 or type(record) ~= "table" then
            error("invalid manifest", 0)
        end

        local name, digest = record.path, record.sha256
        if not valid_path(name) or type(digest) ~= "string" or
            #digest ~= 64 or not digest:match("^[0-9a-f]+$") or
            expected[name] ~= nil then
            error("invalid manifest", 0)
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
    local root = path.join({"input", "dist"})
    local windows = system.os() == "windows"
    local missing, changed, unexpected = json.array(), json.array(), json.array()

    for _, relative_path in ipairs(fs.walk(root)) do
        local filename = path.join({root, relative_path})
        if fs.stat(filename).kind == "file" then
            local name = relative_path
            if windows then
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

rover.input()

local manifest_ok, expected = pcall(read_manifest)
if not manifest_ok then
    error("invalid or unreadable manifest", 0)
end

local inspection_ok, result = pcall(inspect, expected)
if not inspection_ok then
    error("bundle inspection failed", 0)
end

rover.result(result)
