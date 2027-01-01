rover.input()

local manifest_ok, manifest = pcall(json.read, "input/manifest.json")
if not manifest_ok or type(manifest) ~= "table"
    or (#manifest == 0 and json.encode(manifest) ~= "[]") then
    error("invalid manifest", 0)
end

local function valid_path(name)
    if type(name) ~= "string" or name == ""
        or name:find("[\\:%z]") or name:sub(1, 1) == "/"
        or name:sub(-1) == "/" or name:find("//", 1, true) then
        return false
    end

    for component in name:gmatch("[^/]+") do
        if component == "." or component == ".." then
            return false
        end
    end
    return true
end

local expected = {}
for _, record in ipairs(manifest) do
    if type(record) ~= "table" or not valid_path(record.path)
        or type(record.sha256) ~= "string" or #record.sha256 ~= 64
        or record.sha256:find("[^0-9a-f]") then
        error("invalid manifest record", 0)
    end
    if expected[record.path] ~= nil then
        error("duplicate manifest path", 0)
    end
    expected[record.path] = record.sha256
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

local function inspect()
    local root = "input/dist"
    local windows = system.os() == "windows"
    local missing = json.array()
    local changed = json.array()
    local unexpected = json.array()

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

local inspection_ok, result = pcall(inspect)
if not inspection_ok then
    error("bundle inspection failed", 0)
end

rover.result(result)
