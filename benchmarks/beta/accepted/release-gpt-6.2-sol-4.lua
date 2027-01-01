local function read_operation(operation, ...)
    local ok, value = pcall(operation, ...)
    if not ok or value == nil then
        error("Unable to inspect release bundle", 0)
    end
    return value
end

local function invalid_manifest()
    error("Invalid release manifest", 0)
end

local function valid_path(name)
    if type(name) ~= "string" or name == "" or name:find("[\\:%z]") then
        return false
    end
    if name:sub(1, 1) == "/" or name:sub(-1) == "/" or name:find("//", 1, true) then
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

rover.input()

local ok, manifest = pcall(json.read, "input/manifest.json")
if not ok or type(manifest) ~= "table" or manifest == json.null then
    invalid_manifest()
end

local length = #manifest
if length == 0 and json.encode(manifest) ~= "[]" then
    invalid_manifest()
end
for key in pairs(manifest) do
    if type(key) ~= "number" or key % 1 ~= 0 or key < 1 or key > length then
        invalid_manifest()
    end
end

local expected = {}
for index = 1, length do
    local record = manifest[index]
    if type(record) ~= "table" or record == json.null then
        invalid_manifest()
    end

    local name, digest = record.path, record.sha256
    if not valid_path(name)
        or type(digest) ~= "string"
        or #digest ~= 64
        or digest:find("[^0-9a-f]")
        or expected[name] ~= nil then
        invalid_manifest()
    end
    expected[name] = digest
end

local root = "input/dist"
local missing, changed, unexpected = json.array(), json.array(), json.array()

for _, name in ipairs(read_operation(fs.walk, root)) do
    local filename = root .. "/" .. name
    if read_operation(fs.stat, filename).kind == "file" then
        local digest = expected[name]
        if digest == nil then
            unexpected[#unexpected + 1] = name
        else
            if read_operation(hash.sha256, filename) ~= digest then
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

rover.result({
    missing = missing,
    changed = changed,
    unexpected = unexpected,
    ready = #missing == 0 and #changed == 0 and #unexpected == 0
})
