local request = rover.input()
local max_files = type(request) == "table" and request.max_files
if type(max_files) ~= "number" or max_files < 0 or max_files > 100
    or max_files ~= math.floor(max_files) then
    error("invalid max_files", 0)
end

local function byte_less(left, right)
    local length = math.min(#left, #right)
    for index = 1, length do
        local a, b = left:byte(index), right:byte(index)
        if a ~= b then
            return a < b
        end
    end
    return #left < #right
end

local function audit()
    local root = path.join({"input", "uploads"})
    local directories = {""}
    local files = {}

    while #directories > 0 do
        local directory = table.remove(directories)
        local location = directory == "" and root or path.join({root, directory})
        for _, name in ipairs(fs.list(location)) do
            local relative_path = directory == "" and name or directory .. "/" .. name
            local kind = fs.stat(path.join({root, relative_path})).kind
            if kind == "file" then
                if #files == max_files then
                    return nil
                end
                files[#files + 1] = relative_path
            elseif kind == "directory" or kind == "dir" then
                directories[#directories + 1] = relative_path
            else
                error("unexpected entry type", 0)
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
        if group == nil then
            by_digest[digest] = {relative_path}
        else
            group[#group + 1] = relative_path
            redundant = redundant + 1
            if #group == 2 then
                groups[#groups + 1] = group
            end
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
