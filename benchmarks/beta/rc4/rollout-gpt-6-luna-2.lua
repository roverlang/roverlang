local jobs = json.read("input/jobs.json")
assert(type(jobs) == "table", "invalid jobs")
assert(#jobs <= 50, "too many jobs")

local by_id = {}
local deps = {}
for i = 1, #jobs do
  local job = jobs[i]
  assert(type(job) == "table", "invalid job")
  assert(type(job.id) == "string" and job.id ~= "", "invalid job id")
  assert(by_id[job.id] == nil, "duplicate job id")
  assert(type(job.needs) == "table", "invalid prerequisites")
  by_id[job.id] = true
end

for i = 1, #jobs do
  local job = jobs[i]
  local seen = {}
  deps[job.id] = {}
  for j = 1, #job.needs do
    local id = job.needs[j]
    assert(type(id) == "string" and by_id[id], "unknown dependency")
    assert(not seen[id], "duplicate prerequisite")
    seen[id] = true
    deps[job.id][id] = true
  end
end

local remaining = {}
for id in pairs(by_id) do remaining[id] = true end
local waves = json.array()

while next(remaining) do
  local wave = {}
  for id in pairs(remaining) do
    local ready = true
    for prerequisite in pairs(deps[id]) do
      if remaining[prerequisite] then
        ready = false
        break
      end
    end
    if ready then wave[#wave + 1] = id end
  end
  assert(#wave > 0, "dependency cycle")
  table.sort(wave)
  waves[#waves + 1] = wave
  for i = 1, #wave do remaining[wave[i]] = nil end
end

rover.result({waves = waves})
