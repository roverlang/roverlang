local function invalid_manifest()
    error("invalid manifest", 0)
end

local function valid_path(value)
    if type(value) ~= "string" or value == ""
        or value:sub(1, 1) == "/" or value:sub(-1) == "/"
        or value:find("//", 1, true) or value:find("\\", 1, true)
        or value:find(":", 1, true) or value:find("\0", 1, true) then
        return false
    end

    for component in value:gmatch("[^/]+") do
        if component == "." or component == ".." then
            return false
        end
    end
    return true
end

local function read_manifest()
    local ok, manifest = pcall(json.read, "input/manifest.json")
    if not ok or type(manifest) ~= "table" then
        invalid_manifest()
    end
    if next(manifest) == nil and json.encode(manifest) ~= "[]" then
        invalid_manifest()
    end

    local expected = {}
    local length = #manifest
    local count = 0
    for index, record in pairs(manifest) do
        if type(index) ~= "number" or index % 1 ~= 0
            or index < 1 or index > length or type(record) ~= "table" then
            invalid_manifest()
        end

        local relative, digest = record.path, record.sha256
        if not valid_path(relative) or type(digest) ~= "string"
            or #digest ~= 64 or digest:find("[^0-9a-f]")
            or expected[relative] ~= nil then
            invalid_manifest()
        end
        expected[relative] = digest
        count = count + 1
    end
    if count ~= length then
        invalid_manifest()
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
    local pending = {""}
    local missing, changed, unexpected = json.array(), json.array(), json.array()

    while #pending > 0 do
        local prefix = table.remove(pending)
        local directory = prefix == "" and root or root .. "/" .. prefix
        for _, name in ipairs(fs.list(directory)) do
            local relative = prefix == "" and name or prefix .. "/" .. name
            local filename = root .. "/" .. relative
            local kind = fs.stat(filename).kind

            if kind == "directory" or kind == "dir" then
                pending[#pending + 1] = relative
            elseif kind == "file" then
                local digest = expected[relative]
                if digest == nil then
                    unexpected[#unexpected + 1] = relative
                elseif hash.sha256(filename) ~= digest then
                    changed[#changed + 1] = relative
                end
                expected[relative] = nil
            end
        end
    end

    for relative in pairs(expected) do
        missing[#missing + 1] = relative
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
local expected = read_manifest()
local ok, result = pcall(inspect, expected)
if not ok then
    error("bundle inspection failed", 0)
end
rover.result(result)
