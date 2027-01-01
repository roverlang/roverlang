local function valid_path(name)
    if type(name) ~= "string" or name == "" or name:find("[\\:%z]") then
        return false
    end

    local framed = "/" .. name .. "/"
    return not (framed:find("//", 1, true)
        or framed:find("/./", 1, true)
        or framed:find("/../", 1, true))
end

local function read_manifest()
    local records = json.read("input/manifest.json")
    assert(type(records) == "table" and records ~= json.null)
    if next(records) == nil then
        assert(json.encode(records) == "[]")
    end

    local expected = {}
    local length = #records
    local count = 0
    for index, record in pairs(records) do
        assert(type(index) == "number" and index % 1 == 0
            and index >= 1 and index <= length)
        assert(type(record) == "table" and record ~= json.null)

        local name = record.path
        local digest = record.sha256
        assert(valid_path(name) and expected[name] == nil)
        assert(type(digest) == "string" and #digest == 64
            and digest:match("^[0-9a-f]+$"))

        expected[name] = digest
        count = count + 1
    end
    assert(count == length)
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
    local missing, changed, unexpected = json.array(), json.array(), json.array()

    for _, relative_path in ipairs(fs.glob("**", root)) do
        local digest = expected[relative_path]
        if digest == nil then
            unexpected[#unexpected + 1] = relative_path
        else
            if hash.sha256(path.join({root, relative_path})) ~= digest then
                changed[#changed + 1] = relative_path
            end
            expected[relative_path] = nil
        end
    end

    for relative_path in pairs(expected) do
        missing[#missing + 1] = relative_path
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

local manifest_ok, expected = pcall(read_manifest)
if not manifest_ok then
    error("invalid or unreadable manifest", 0)
end

local inspection_ok, result = pcall(inspect, expected)
if not inspection_ok then
    error("bundle inspection failed", 0)
end

rover.result(result)
