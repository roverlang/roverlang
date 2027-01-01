local function invalid_manifest()
    error("invalid manifest", 0)
end

local function valid_path(name)
    if type(name) ~= "string" or name == "" or
        name:find("[\\:%z]") or name:sub(1, 1) == "/" or
        name:sub(-1) == "/" or name:find("//", 1, true) then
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

local function load_manifest()
    local ok, source = pcall(fs.read, "input/manifest.json")
    if not ok then
        error("manifest read failed", 0)
    end
    if not source:match("^%s*%[") then
        invalid_manifest()
    end

    local decoded, records = pcall(json.decode, source)
    if not decoded then
        invalid_manifest()
    end

    local expected = {}
    for _, record in ipairs(records) do
        if type(record) ~= "table" or record == json.null then
            invalid_manifest()
        end
        local name, digest = record.path, record.sha256
        if not valid_path(name) or type(digest) ~= "string" or
            #digest ~= 64 or digest:find("[^0-9a-f]") or expected[name] then
            invalid_manifest()
        end
        for key in pairs(record) do
            if key ~= "path" and key ~= "sha256" then
                invalid_manifest()
            end
        end
        expected[name] = digest
    end
    return expected
end

local function inspect(expected)
    local root = "input/dist"
    local missing, changed, unexpected = json.array(), json.array(), json.array()

    for _, name in ipairs(fs.walk(root)) do
        local file = path.join({root, name})
        if fs.stat(file).kind == "file" then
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

rover.input()
local expected = load_manifest()
local ok, result = pcall(inspect, expected)
if not ok then
    error("bundle inspection failed", 0)
end
rover.result(result)
