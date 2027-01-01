local request = rover.input()
local limit = type(request) == "table" and request.max_files
if type(limit) ~= "number" or limit < 0 or limit > 100 or limit % 1 ~= 0 then
    error("invalid max_files", 0)
end

local root = "input/uploads"
local listed, files = pcall(fs.glob, "**/*", root)
if not listed then
    error("cannot list uploads", 0)
end
if #files > limit then
    error("too many files", 0)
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

table.sort(files, byte_less)
local by_digest = {}
local ordered = {}
for _, relative_path in ipairs(files) do
    local hashed, digest = pcall(hash.sha256, path.join({root, relative_path}))
    if not hashed then
        error("cannot hash upload", 0)
    end
    local group = by_digest[digest]
    if not group then
        group = json.array()
        by_digest[digest] = group
        ordered[#ordered + 1] = group
    end
    group[#group + 1] = relative_path
end

local groups = json.array()
local redundant = 0
for _, group in ipairs(ordered) do
    if #group > 1 then
        groups[#groups + 1] = group
        redundant = redundant + #group - 1
    end
end

rover.result({groups = groups, redundant = redundant})
