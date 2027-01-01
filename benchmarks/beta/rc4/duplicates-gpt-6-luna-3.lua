local request = rover.input()
local limit = request and request.max_files

if type(limit) ~= "number" or limit ~= math.floor(limit) or limit < 0 or limit > 100 then
  error("invalid max_files")
end

local root = "input/uploads"
local entries = fs.walk(root)
local groups_by_hash = {}
local file_count = 0

for _, relative_path in ipairs(entries) do
  local full_path = path.join({root, relative_path})
  if fs.stat(full_path).kind == "file" then
    file_count = file_count + 1
    if file_count > limit then
      error("file limit exceeded")
    end

    local digest = hash.sha256(full_path)
    local group = groups_by_hash[digest]
    if not group then
      group = {}
      groups_by_hash[digest] = group
    end
    group[#group + 1] = relative_path
  end
end

local groups = json.array()
local redundant = 0

for _, group in pairs(groups_by_hash) do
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
