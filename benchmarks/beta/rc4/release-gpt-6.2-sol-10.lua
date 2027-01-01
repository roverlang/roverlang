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
    local contents = fs.read("input/manifest.json")
    if not contents:match("^%s*%[") then
        return nil
    end

    local decoded, records = pcall(json.decode, contents)
    if not decoded or type(records) ~= "table" then
        return nil
    end

    local expected = {}
    for _, record in ipairs(records) do
        if type(record) ~= "table" or not valid_path(record.path)
            or type(record.sha256) ~= "string" or #record.sha256 ~= 64
            or not record.sha256:match("^[0-9a-f]+$")
            or expected[record.path] ~= nil then
            return nil
        end
        expected[record.path] = record.sha256
    end
    return expected
end

local function inspect()
    rover.input()
    local expected = read_manifest()
    if expected == nil then
        return nil
    end

    local root = "input/dist"
    local missing = json.array()
    local changed = json.array()
    local unexpected = json.array()

    for _, relative_path in ipairs(fs.walk(root)) do
        local file = path.join({root, relative_path})
        if fs.stat(file).kind == "file" then
            local checksum = expected[relative_path]
            if checksum == nil then
                unexpected[#unexpected + 1] = relative_path
            elseif hash.sha256(file) ~= checksum then
                changed[#changed + 1] = relative_path
            end
            expected[relative_path] = nil
        end
    end

    for relative_path in pairs(expected) do
        missing[#missing + 1] = relative_path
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

local ok, result = pcall(inspect)
if not ok then
    error("bundle inspection failed", 0)
end
if result == nil then
    error("invalid manifest", 0)
end
rover.result(result)
