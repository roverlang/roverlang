local request = rover.input()
local limit = type(request) == "table" and request.max_files
if type(limit) ~= "number" or limit < 0 or limit > 100 or limit % 1 ~= 0 then
    error("invalid max_files", 0)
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

local root = "input/uploads"
local listed, files = pcall(fs.glob, "**/*", root)
if not listed then
    error("unable to list uploads", 0)
end
if #files > limit then
    error("file limit exceeded", 0)
end

local function audit()
    table.sort(files, byte_less)
    local by_digest = {}
    local groups = json.array()
    local redundant = 0

    for _, relative_path in ipairs(files) do
        local digest = hash.sha256(path.join({root, relative_path}))
        local group = by_digest[digest]
        if group then
            group[#group + 1] = relative_path
            redundant = redundant + 1
            if #group == 2 then
                groups[#groups + 1] = group
            end
        else
            by_digest[digest] = {relative_path}
        end
    end

    table.sort(groups, function(left, right)
        return byte_less(left[1], right[1])
    end)
    return {groups = groups, redundant = redundant}
end

local audited, result = pcall(audit)
if not audited then
    error("unable to audit uploads", 0)
end
rover.result(result)
