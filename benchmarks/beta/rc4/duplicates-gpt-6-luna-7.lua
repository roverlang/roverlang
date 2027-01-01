local request = rover.input()

if type(request) ~= "table"
    or type(request.max_files) ~= "number"
    or request.max_files ~= math.floor(request.max_files)
    or request.max_files < 0
    or request.max_files > 100 then
  error("invalid input")
end

local root = "input/uploads"
local files = fs.walk(root)
local names = {}

for _, relative_path in ipairs(files) do
  local info = fs.stat(path.join({root, relative_path}))
  if info.kind == "file" then
    names[#names + 1] = relative_path
  elseif info.kind ~= "directory" then
    error("invalid inventory")
  end
end

if #names > request.max_files then
  error("file limit exceeded")
end

table.sort(names)
local by_hash = {}

for _, relative_path in ipairs(names) do
  local digest = hash.sha256(path.join({root, relative_path}))
  local group = by_hash[digest]
  if group == nil then
    group = {}
    by_hash[digest] = group
  end
  group[#group + 1] = relative_path
end

local groups = json.array()
local redundant = 0

for _, group in pairs(by_hash) do
  if #group > 1 then
    table.sort(group)
    groups[#groups + 1] = group
    redundant = redundant + #group - 1
  end
end

table.sort(groups, function(a, b)
  return a[1] < b[1]
end)

rover.result({groups = groups, redundant = redundant})
