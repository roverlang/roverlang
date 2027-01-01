local function byte_less(left, right)
  for index = 1, math.min(#left, #right) do
    local left_byte, right_byte = left:byte(index), right:byte(index)
    if left_byte ~= right_byte then
      return left_byte < right_byte
    end
  end
  return #left < #right
end

local function file_digest(root, relative_path)
  return hash.sha256(path.join({root, relative_path}))
end

local input_ok, request = pcall(rover.input)
if not input_ok or type(request) ~= "table" then
  error("invalid input", 0)
end

local limit = request.max_files
if type(limit) ~= "number" or limit < 0 or limit > 100 or limit % 1 ~= 0 then
  error("invalid max_files", 0)
end

local root = "input/uploads"
local listed, files = pcall(fs.glob, "**/*", root)
if not listed then
  error("cannot list uploads", 0)
end
if #files > limit then
  error("file limit exceeded", 0)
end

table.sort(files, byte_less)

local by_digest = {}
local ordered_buckets = {}
for _, relative_path in ipairs(files) do
  local hashed, digest = pcall(file_digest, root, relative_path)
  if not hashed then
    error("cannot hash upload", 0)
  end

  local bucket = by_digest[digest]
  if bucket == nil then
    bucket = json.array()
    by_digest[digest] = bucket
    ordered_buckets[#ordered_buckets + 1] = bucket
  end
  bucket[#bucket + 1] = relative_path
end

local groups = json.array()
local redundant = 0
for _, bucket in ipairs(ordered_buckets) do
  if #bucket > 1 then
    groups[#groups + 1] = bucket
    redundant = redundant + #bucket - 1
  end
end

rover.result({groups = groups, redundant = redundant})
