local function load_manifest()
    rover.input()

    local source = fs.read("input/manifest.json")
    if not source:match("^[ \t\r\n]*%[") then
        error("invalid manifest", 0)
    end

    local records = json.decode(source)
    local expected = {}
    for _, record in ipairs(records) do
        if type(record) ~= "table" then
            error("invalid manifest", 0)
        end

        local name, digest = record.path, record.sha256
        if type(name) ~= "string" or name:find("[\\:%z]")
            or type(digest) ~= "string" or #digest ~= 64
            or digest:find("[^0-9a-f]") then
            error("invalid manifest", 0)
        end

        local delimited = "/" .. name .. "/"
        if delimited:find("//", 1, true)
            or delimited:find("/./", 1, true)
            or delimited:find("/../", 1, true)
            or expected[name] ~= nil then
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
    local root = "input/dist"
    local windows = system.os() == "windows"
    local missing = json.array()
    local changed = json.array()
    local unexpected = json.array()

    for _, relative in ipairs(fs.walk(root)) do
        local filename = root .. "/" .. relative
        if fs.stat(filename).kind == "file" then
            local name = relative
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

local manifest_ok, expected = pcall(load_manifest)
if not manifest_ok then
    error("cannot read or validate manifest", 0)
end

local inspection_ok, result = pcall(inspect, expected)
if not inspection_ok then
    error("bundle inspection failed", 0)
end

rover.result(result)
