local function checked(operation, ...)
    local ok, value = pcall(operation, ...)
    if not ok then
        error("inspection failed", 0)
    end
    return value
end

local function valid_path(name)
    if type(name) ~= "string" or name == ""
        or name:sub(1, 1) == "/" or name:sub(-1) == "/"
        or name:find("//", 1, true) or name:find("[\\:%z]") then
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

local manifest_text = checked(fs.read, "input/manifest.json")
if not manifest_text:match("^[ \t\r\n]*%[") then
    error("invalid manifest", 0)
end

local decoded, manifest = pcall(json.decode, manifest_text)
if not decoded or type(manifest) ~= "table" then
    error("invalid manifest", 0)
end

local expected = {}
for _, record in ipairs(manifest) do
    if type(record) ~= "table" or not valid_path(record.path)
        or type(record.sha256) ~= "string" or #record.sha256 ~= 64
        or record.sha256:find("[^0-9a-f]") then
        error("invalid manifest record", 0)
    end
    if expected[record.path] ~= nil then
        error("duplicate manifest path", 0)
    end
    expected[record.path] = record.sha256
end

local missing = json.array()
local changed = json.array()
local unexpected = json.array()
local root = "input/dist"
local windows = system.os() == "windows"

for _, entry in ipairs(checked(fs.walk, root)) do
    local name = entry
    if windows then
        name = name:gsub("\\", "/")
    end

    local filename = root .. "/" .. name
    if checked(fs.stat, filename).kind == "file" then
        local digest = expected[name]
        if digest == nil then
            unexpected[#unexpected + 1] = name
        else
            if checked(hash.sha256, filename) ~= digest then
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
    ready = #missing == 0 and #changed == 0 and #unexpected == 0,
})
