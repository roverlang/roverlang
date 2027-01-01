local function checked(message, operation, ...)
    local ok, value = pcall(operation, ...)
    if not ok then
        error(message, 0)
    end
    return value
end

local function valid_path(name)
    if type(name) ~= "string" or name == ""
        or name:find("\\", 1, true) or name:find(":", 1, true)
        or name:find("\0", 1, true) or name:sub(1, 1) == "/"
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

local function byte_less(left, right)
    for index = 1, math.min(#left, #right) do
        local a, b = left:byte(index), right:byte(index)
        if a ~= b then
            return a < b
        end
    end
    return #left < #right
end

checked("invalid input", rover.input)

local manifest = checked("cannot read manifest", json.read, "input/manifest.json")
if type(manifest) ~= "table"
    or (#manifest == 0 and not json.encode(manifest):match("^%s*%[")) then
    error("invalid manifest", 0)
end

local expected = {}
for _, record in ipairs(manifest) do
    if type(record) ~= "table" or not valid_path(record.path)
        or type(record.sha256) ~= "string" or #record.sha256 ~= 64
        or record.sha256:find("[^0-9a-f]") or expected[record.path] ~= nil then
        error("invalid manifest record", 0)
    end
    expected[record.path] = record.sha256
end

local root = "input/dist"
local entries = checked("cannot list bundle", fs.walk, root)
local windows = system.os() == "windows"
local missing, changed, unexpected = json.array(), json.array(), json.array()

for _, relative in ipairs(entries) do
    local filename = root .. "/" .. relative
    local info = checked("cannot inspect bundle entry", fs.stat, filename)
    if info.kind == "file" then
        local name = relative
        if windows then
            name = name:gsub("\\", "/")
        end
        local digest = expected[name]
        if digest == nil then
            unexpected[#unexpected + 1] = name
        else
            if checked("cannot hash bundle file", hash.sha256, filename) ~= digest then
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
