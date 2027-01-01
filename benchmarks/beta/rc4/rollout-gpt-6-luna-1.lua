local jobs = json.read("input/jobs.json")
assert(type(jobs) == "table", "invalid jobs")

local by_id = {}
for _, job in ipairs(jobs) do
  assert(type(job) == "table", "invalid job")
  assert(type(job.id) == "string" and #job.id > 0, "invalid job id")
  assert(by_id[job.id] == nil, "duplicate job id")
  assert(type(job.needs) == "table", "invalid prerequisites")
  by_id[job.id] = job
end

local pending = {}
for id, job in pairs(by_id) do
  local seen = {}
  for _, dependency in ipairs(job.needs) do
    assert(type(dependency) == "string" and by_id[dependency] ~= nil, "unknown dependency")
    assert(not seen[dependency], "duplicate dependency")
    assert(dependency ~= id or by_id[dependency] ~= nil, "invalid dependency")
    seen[dependency] = true
  end
  pending[id] = true
end

local waves = json.array()
while next(pending) do
  local wave = json.array()
  for id in pairs(pending) do
    local ready = true
    for _, dependency in ipairs(by_id[id].needs) do
      if pending[dependency] then
        ready = false
        break
      end
    end
    if ready then wave[#wave + 1] = id end
  end
  assert(#wave > 0, "dependency cycle")
  table.sort(wave)
  for _, id in ipairs(wave) do pending[id] = nil end
  waves[#waves + 1] = wave
end

rover.result({waves = waves})
