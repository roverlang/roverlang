local function read_manifest()
    local source = fs.read("input/manifest.json")
    assert(source:match("^[ \t\r\n]*%["))
    local records = json.decode(source)
    local expected = {}

    for _, record in ipairs(records) do
        assert(type(record) == "table")
        local name = record.path
        local digest = record.sha256

        assert(type(name) == "string" and name ~= "")
        assert(not name:find("\\", 1, true) and not name:find(":", 1, true))
        assert(not name:find("\0", 1, true))
        assert(name:sub(1, 1) ~= "/" and name:sub(-1) ~= "/")
        assert(not name:find("//", 1, true))
        for component in name:gmatch("[^/]+") do
            assert(component ~= "." and component ~= "..")
        end

        assert(type(digest) == "string" and #digest == 64)
        assert(digest:match("^[0-9a-f]+$"))
        assert(expected[name] == nil)
        expected[name] = digest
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
    local root = "input/dist"
    local windows = system.os() == "windows"
    local missing = json.array()
    local changed = json.array()
    local unexpected = json.array()
    local seen = {}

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
                seen[name] = true
                if hash.sha256(filename) ~= digest then
                    changed[#changed + 1] = name
                end
            end
        end
    end

    for name in pairs(expected) do
        if not seen[name] then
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

local manifest_ok, expected = pcall(read_manifest)
if not manifest_ok then
    error("invalid or unreadable manifest", 0)
end

local inspection_ok, result = pcall(inspect, expected)
if not inspection_ok then
    error("bundle inspection failed", 0)
end

rover.result(result)
