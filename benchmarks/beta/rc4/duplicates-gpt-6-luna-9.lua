local request = rover.input()

assert(type(request) == "table", "invalid input")
local limit = request.max_files
assert(type(limit) == "number" and limit == math.floor(limit) and limit >= 0 and limit <= 100, "invalid max_files")

local root = "input/uploads"
local entries = fs.walk(root)
local files = {}

for _, relative_path in ipairs(entries) do
  if fs.stat(path.join({root, relative_path})).kind == "file" then
    files[#files + 1] = relative_path
  end
end

assert(#files <= limit, "file limit exceeded")
table.sort(files)

local by_hash = {}
for _, relative_path in ipairs(files) do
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

table.sort(groups, function(a, b) return a[1] < b[1] end)
rover.result({groups = groups, redundant = redundant})
