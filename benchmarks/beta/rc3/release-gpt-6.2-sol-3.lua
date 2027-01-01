local function read_manifest()
    rover.input()
    local records = json.read("input/manifest.json")
    assert(type(records) == "table")

    local count = #records
    if count == 0 then
        assert(json.encode(records) == "[]")
    end
    for key in pairs(records) do
        assert(type(key) == "number" and key % 1 == 0 and key >= 1 and key <= count)
    end

    local expected = {}
    for i = 1, count do
        local record = records[i]
        assert(type(record) == "table")

        local name, digest = record.path, record.sha256
        assert(type(name) == "string" and name ~= "")
        assert(not name:find("[\\:%z]") and not name:find("//", 1, true))
        assert(name:sub(1, 1) ~= "/" and name:sub(-1) ~= "/")
        for segment in name:gmatch("[^/]+") do
            assert(segment ~= "." and segment ~= "..")
        end
        assert(type(digest) == "string" and #digest == 64)
        assert(digest:match("^[0-9a-f]+$"))
        assert(expected[name] == nil)
        expected[name] = digest
    end
    return expected
end

local function byte_less(left, right)
    for i = 1, math.min(#left, #right) do
        local a, b = left:byte(i), right:byte(i)
        if a ~= b then
            return a < b
        end
    end
    return #left < #right
end

local function inspect(expected)
    local missing = json.array()
    local changed = json.array()
    local unexpected = json.array()
    local root = "input/dist"
    local pending = {""}

    while #pending > 0 do
        local prefix = table.remove(pending)
        local directory = root
        if prefix ~= "" then
            directory = root .. "/" .. prefix
            prefix = prefix .. "/"
        end

        for _, name in ipairs(fs.list(directory)) do
            local relative = prefix .. name
            local filename = root .. "/" .. relative
            local kind = fs.stat(filename).kind

            if kind == "directory" or kind == "dir" then
                pending[#pending + 1] = relative
            elseif kind == "file" then
                local digest = expected[relative]
                if digest == nil then
                    unexpected[#unexpected + 1] = relative
                else
                    if hash.sha256(filename) ~= digest then
                        changed[#changed + 1] = relative
                    end
                    expected[relative] = nil
                end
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

local valid, expected = pcall(read_manifest)
if not valid then
    error("invalid or unreadable manifest", 0)
end

local inspected, result = pcall(inspect, expected)
if not inspected then
    error("bundle inspection failed", 0)
end

rover.result(result)
