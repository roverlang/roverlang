local function byte_less(left, right)
  for index = 1, math.min(#left, #right) do
    local left_byte = left:byte(index)
    local right_byte = right:byte(index)
    if left_byte ~= right_byte then
      return left_byte < right_byte
    end
  end
  return #left < #right
end

local input_ok, request = pcall(rover.input)
if not input_ok or type(request) ~= "table" then
  error("invalid input", 0)
end

local max_files = request.max_files
if type(max_files) ~= "number"
  or not (max_files >= 0 and max_files <= 100)
  or max_files % 1 ~= 0 then
  error("invalid max_files", 0)
end

local root = path.join({"input", "uploads"})
local inventory_ok, files = pcall(function()
  return fs.glob("**/*", root)
end)
if not inventory_ok then
  error("cannot list uploads", 0)
end
if #files > max_files then
  error("file limit exceeded", 0)
end

table.sort(files, byte_less)

local by_digest = {}
local groups = json.array()
local redundant = 0

for _, relative_path in ipairs(files) do
  local hash_ok, digest = pcall(function()
    return hash.sha256(path.join({root, relative_path}))
  end)
  if not hash_ok then
    error("cannot hash upload", 0)
  end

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

rover.result({groups = groups, redundant = redundant})
