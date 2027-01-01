local request = rover.input()

if type(request) ~= "table"
  or type(request.max_files) ~= "number"
  or request.max_files ~= math.floor(request.max_files)
  or request.max_files < 0
  or request.max_files > 100 then
  error("invalid max_files")
end

local root = "input/uploads"
local files = fs.walk(root)
local paths = json.array()

for _, relative_path in ipairs(files) do
  local info = fs.stat(path.join({root, relative_path}))
  if info.kind == "file" then
    paths[#paths + 1] = relative_path
  end
end

if #paths > request.max_files then
  error("file limit exceeded")
end

local by_hash = {}
for _, relative_path in ipairs(paths) do
  local digest = hash.sha256(path.join({root, relative_path}))
  if by_hash[digest] == nil then
    by_hash[digest] = json.array()
  end
  by_hash[digest][#by_hash[digest] + 1] = relative_path
end

local groups = json.array()
local redundant = 0

for _, names in pairs(by_hash) do
  if #names > 1 then
    table.sort(names)
    groups[#groups + 1] = names
    redundant = redundant + #names - 1
  end
end

table.sort(groups, function(a, b)
  return a[1] < b[1]
end)

rover.result({groups = groups, redundant = redundant})
