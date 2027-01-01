local input_ok, request = pcall(rover.input)
if not input_ok or type(request) ~= "table" then
    error("invalid input", 0)
end

local max_files = request.max_files
if type(max_files) ~= "number"
    or max_files < 0
    or max_files > 100
    or max_files % 1 ~= 0 then
    error("invalid max_files", 0)
end

local root = "input/uploads"
local listed, files = pcall(fs.glob, "**/*", root)
if not listed then
    error("cannot list uploads", 0)
end
if #files > max_files then
    error("file limit exceeded", 0)
end

if system.os() == "windows" then
    for index, relative_path in ipairs(files) do
        files[index] = relative_path:gsub("\\", "/")
    end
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

table.sort(files, byte_less)

local function file_digest(relative_path)
    return hash.sha256(path.join({root, relative_path}))
end

local by_digest = {}
local ordered_groups = {}
for _, relative_path in ipairs(files) do
    local hashed, digest = pcall(file_digest, relative_path)
    if not hashed then
        error("cannot hash upload", 0)
    end

    local group = by_digest[digest]
    if group == nil then
        group = {}
        by_digest[digest] = group
        ordered_groups[#ordered_groups + 1] = group
    end
    group[#group + 1] = relative_path
end

local groups = json.array()
local redundant = 0
for _, group in ipairs(ordered_groups) do
    if #group > 1 then
        groups[#groups + 1] = group
        redundant = redundant + #group - 1
    end
end

rover.result({groups = groups, redundant = redundant})
