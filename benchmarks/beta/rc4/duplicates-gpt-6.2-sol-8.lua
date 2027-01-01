local function byte_less(left, right)
    local limit = math.min(#left, #right)
    for index = 1, limit do
        local left_byte, right_byte = left:byte(index), right:byte(index)
        if left_byte ~= right_byte then
            return left_byte < right_byte
        end
    end
    return #left < #right
end

local function audit()
    local request = rover.input()
    local max_files
    if type(request) == "table" then
        max_files = request.max_files
    end
    if type(max_files) ~= "number"
        or max_files < 0
        or max_files > 100
        or max_files ~= math.floor(max_files) then
        return nil, "invalid max_files"
    end

    local root = path.join({"input", "uploads"})
    local filenames = fs.glob("**/*", root)
    if #filenames > max_files then
        return nil, "file limit exceeded"
    end
    table.sort(filenames, byte_less)

    local by_digest = {}
    local groups = json.array()
    local redundant = 0

    for _, relative_path in ipairs(filenames) do
        local digest = hash.sha256(path.join({root, relative_path}))
        local group = by_digest[digest]
        if group then
            group[#group + 1] = relative_path
            if #group == 2 then
                groups[#groups + 1] = group
            end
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

local ok, result, message = pcall(audit)
if not ok then
    error("attachment audit failed", 0)
end
if result == nil then
    error(message, 0)
end
rover.result(result)
