local jobs = json.read("input/jobs.json")
assert(type(jobs) == "table", "invalid jobs")
assert(#jobs <= 50, "too many jobs")

local by_id = {}
local order = {}

for i = 1, #jobs do
  local job = jobs[i]
  assert(type(job) == "table", "invalid job")
  assert(type(job.id) == "string" and #job.id > 0, "invalid job id")
  assert(type(job.needs) == "table", "invalid prerequisites")
  assert(by_id[job.id] == nil, "repeated job id")
  by_id[job.id] = job
  order[#order + 1] = job.id
end

for i = 1, #jobs do
  local seen = {}
  for j = 1, #jobs[i].needs do
    local dependency = jobs[i].needs[j]
    assert(type(dependency) == "string", "invalid prerequisite")
    assert(by_id[dependency] ~= nil, "unknown prerequisite")
    assert(not seen[dependency], "duplicate prerequisite")
    seen[dependency] = true
  end
end

local completed = {}
local waves = json.array()
local remaining = #jobs

while remaining > 0 do
  local wave = {}
  for i = 1, #order do
    local id = order[i]
    if not completed[id] then
      local ready = true
      for j = 1, #by_id[id].needs do
        if not completed[by_id[id].needs[j]] then
          ready = false
          break
        end
      end
      if ready then
        wave[#wave + 1] = id
      end
    end
  end

  assert(#wave > 0, "dependency cycle")
  table.sort(wave)
  for i = 1, #wave do
    completed[wave[i]] = true
    remaining = remaining - 1
  end
  waves[#waves + 1] = wave
end

rover.result({waves = waves})
