local request = rover.input()
local max_files = request and request.max_files

if type(max_files) ~= "number" or max_files < 0 or max_files > 100 or max_files % 1 ~= 0 then
  error("invalid file limit")
end

local root = "input/uploads"
local entries = fs.walk(root)
local files = {}

for _, relative_path in ipairs(entries) do
  local info = fs.stat(path.join({root, relative_path}))
  if info.kind == "file" then
    files[#files + 1] = relative_path:gsub("\\", "/")
  end
end

if #files > max_files then
  error("file limit exceeded")
end

table.sort(files)

local by_hash = {}
for _, relative_path in ipairs(files) do
  local digest = hash.sha256(path.join({root, relative_path}))
  local group = by_hash[digest]
  if group == nil then
    group = {}
    by_hash[digest] = group
  end
  group[#group + 1] = relative_path
end

local groups = {}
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

local result_groups = json.array()
for _, group in ipairs(groups) do
  local result_group = json.array()
  for _, relative_path in ipairs(group) do
    result_group[#result_group + 1] = relative_path
  end
  result_groups[#result_groups + 1] = result_group
end

rover.result({groups = result_groups, redundant = redundant})
