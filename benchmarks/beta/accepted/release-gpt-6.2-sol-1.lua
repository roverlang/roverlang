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

local function byte_less(left, right)
    for index = 1, math.min(#left, #right) do
        local a, b = left:byte(index), right:byte(index)
        if a ~= b then
            return a < b
        end
    end
    return #left < #right
end

local function inspect()
    rover.input()
    local manifest = json.read("input/manifest.json")
    if type(manifest) ~= "table"
        or (#manifest == 0 and json.encode(manifest) ~= "[]") then
        error("invalid manifest", 0)
    end

    local expected = {}
    for index, record in pairs(manifest) do
        if type(index) ~= "number" or type(record) ~= "table"
            or not valid_path(record.path)
            or type(record.sha256) ~= "string"
            or #record.sha256 ~= 64
            or record.sha256:find("[^0-9a-f]")
            or expected[record.path] ~= nil then
            error("invalid manifest", 0)
        end
        expected[record.path] = record.sha256
    end

    local root = "input/dist"
    local missing, changed, unexpected = json.array(), json.array(), json.array()
    for _, name in ipairs(fs.glob("**/*", root)) do
        local digest = expected[name]
        if digest == nil then
            unexpected[#unexpected + 1] = name
        else
            if hash.sha256(root .. "/" .. name) ~= digest then
                changed[#changed + 1] = name
            end
            expected[name] = nil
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

local ok, result = pcall(inspect)
if not ok then
    if result == "invalid manifest" then
        error(result, 0)
    end
    error("bundle inspection failed", 0)
end

rover.result(result)
