local request = rover.input()
local limit = request.max_files

if type(limit) ~= "number" or limit < 0 or limit > 100 or limit % 1 ~= 0 then
  error("invalid max_files")
end

local root = "input/uploads"
local entries = fs.walk(root)
local files = {}

for _, relative_path in ipairs(entries) do
  local full_path = path.join({root, relative_path})
  if fs.stat(full_path).kind == "file" then
    files[#files + 1] = relative_path:gsub("\\", "/")
  end
end

if #files > limit then
  error("file limit exceeded")
end

local by_hash = {}
for _, relative_path in ipairs(files) do
  local full_path = path.join({root, relative_path})
  local digest = hash.sha256(full_path)
  if by_hash[digest] == nil then
    by_hash[digest] = {}
  end
  by_hash[digest][#by_hash[digest] + 1] = relative_path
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
