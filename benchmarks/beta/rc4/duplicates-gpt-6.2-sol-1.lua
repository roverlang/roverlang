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

local function audit()
    local files = {}
    local directories = {""}
    while #directories > 0 do
        local parent = table.remove(directories)
        local directory = parent == "" and root or path.join({root, parent})
        for _, name in ipairs(fs.list(directory)) do
            local relative_path = parent == "" and name or parent .. "/" .. name
            local kind = fs.stat(path.join({root, relative_path})).kind
            if kind == "file" then
                if #files == limit then
                    return nil
                end
                files[#files + 1] = relative_path
            elseif kind == "dir" or kind == "directory" then
                directories[#directories + 1] = relative_path
            else
                error("unexpected entry", 0)
            end
        end
    end

    table.sort(files, byte_less)
    local by_digest = {}
    local groups = json.array()
    local redundant = 0

    for _, relative_path in ipairs(files) do
        local digest = hash.sha256(path.join({root, relative_path}))
        local group = by_digest[digest]
        if group then
            if #group == 1 then
                groups[#groups + 1] = group
            end
            group[#group + 1] = relative_path
            redundant = redundant + 1
        else
            by_digest[digest] = {relative_path}
        end
    end

    table.sort(groups, function(left, right)
        return byte_less(left[1], right[1])
    end)
    return {groups = groups, redundant = redundant}
end

local ok, result = pcall(audit)
if not ok then
    error("attachment audit failed", 0)
end
if result == nil then
    error("file limit exceeded", 0)
end
rover.result(result)
