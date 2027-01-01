local input_ok, request = pcall(rover.input)
if not input_ok or type(request) ~= "table" or request == json.null then
    error("invalid input", 0)
end

local limit = request.max_files
if type(limit) ~= "number" or not (limit >= 0 and limit <= 100) or limit % 1 ~= 0 then
    error("invalid max_files", 0)
end

local root = "input/uploads"
local inventory_ok, files = pcall(fs.glob, "**/*", root)
if not inventory_ok then
    error("unable to read upload inventory", 0)
end
if #files > limit then
    error("file limit exceeded", 0)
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

local audit_ok = pcall(function()
    local native_backslash = path.join({"a", "b"}) == "a\\b"
    local by_digest = {}
    for _, relative_path in ipairs(files) do
        local digest = hash.sha256(path.join({root, relative_path}))
        local group = by_digest[digest]
        if not group then
            group = {}
            by_digest[digest] = group
        end
        local name = relative_path
        if native_backslash then
            name = name:gsub("\\", "/")
        end
        group[#group + 1] = name
    end

    local groups = json.array()
    local redundant = 0
    for _, group in pairs(by_digest) do
        if #group > 1 then
            table.sort(group, byte_less)
            groups[#groups + 1] = group
            redundant = redundant + #group - 1
        end
    end
    table.sort(groups, function(left, right)
        return byte_less(left[1], right[1])
    end)

    rover.result({groups = groups, redundant = redundant})
end)

if not audit_ok then
    error("unable to audit uploads", 0)
end
