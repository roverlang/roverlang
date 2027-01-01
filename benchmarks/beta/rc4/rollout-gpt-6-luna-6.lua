local jobs = json.read("input/jobs.json")
assert(type(jobs) == "table", "invalid jobs")
assert(#jobs <= 50, "too many jobs")

local by_id = {}
local deps = {}

for i, job in ipairs(jobs) do
  assert(type(job) == "table", "invalid job")
  assert(type(job.id) == "string" and job.id ~= "", "invalid job id")
  assert(by_id[job.id] == nil, "duplicate job id")
  assert(type(job.needs) == "table", "invalid needs")
  by_id[job.id] = i
  deps[i] = {}
end

for i, job in ipairs(jobs) do
  local seen = {}
  for _, id in ipairs(job.needs) do
    assert(type(id) == "string", "invalid dependency")
    assert(by_id[id] ~= nil, "unknown dependency")
    assert(not seen[id], "duplicate dependency")
    assert(id ~= job.id, "dependency cycle")
    seen[id] = true
    deps[i][#deps[i] + 1] = by_id[id]
  end
end

local done = {}
local waves = json.array()
local completed = 0

while completed < #jobs do
  local ready = {}
  for i, job in ipairs(jobs) do
    if not done[i] then
      local ready_job = true
      for _, prerequisite in ipairs(deps[i]) do
        if not done[prerequisite] then
          ready_job = false
          break
        end
      end
      if ready_job then
        ready[#ready + 1] = i
      end
    end
  end

  assert(#ready > 0, "dependency cycle")
  table.sort(ready, function(a, b)
    return jobs[a].id < jobs[b].id
  end)

  local wave = json.array()
  for _, i in ipairs(ready) do
    wave[#wave + 1] = jobs[i].id
  end
  waves[#waves + 1] = wave

  for _, i in ipairs(ready) do
    done[i] = true
    completed = completed + 1
  end
end

rover.result({waves = waves})
