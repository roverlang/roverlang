local jobs = json.read("input/jobs.json")
assert(type(jobs) == "table", "invalid jobs")
assert(#jobs <= 50, "too many jobs")

local by_id = {}
local ids = {}

for i, job in ipairs(jobs) do
  assert(type(job) == "table", "invalid job")
  assert(type(job.id) == "string" and job.id ~= "", "invalid job id")
  assert(by_id[job.id] == nil, "duplicate job id")
  assert(type(job.needs) == "table", "invalid needs")
  by_id[job.id] = job
  ids[i] = job.id
end

table.sort(ids)

for _, id in ipairs(ids) do
  local seen = {}
  for _, dependency in ipairs(by_id[id].needs) do
    assert(type(dependency) == "string", "invalid dependency")
    assert(by_id[dependency] ~= nil, "unknown dependency")
    assert(not seen[dependency], "duplicate dependency")
    seen[dependency] = true
  end
end

local completed = {}
local completed_count = 0
local waves = json.array()

while completed_count < #ids do
  local wave = json.array()
  for _, id in ipairs(ids) do
    if not completed[id] then
      local ready = true
      for _, dependency in ipairs(by_id[id].needs) do
        if not completed[dependency] then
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
  waves[#waves + 1] = wave
  for _, id in ipairs(wave) do
    completed[id] = true
    completed_count = completed_count + 1
  end
end

rover.result({waves = waves})
