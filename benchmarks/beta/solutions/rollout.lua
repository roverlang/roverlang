local jobs = json.read("input/jobs.json")
assert(#jobs <= 50 and json.encode(jobs):sub(1,1) == "[")
local pending, done, waves = {}, {}, json.array()
for _, job in ipairs(jobs) do
    assert(type(job.id) == "string" and job.id ~= "" and not pending[job.id])
    assert(json.encode(job.needs):sub(1,1) == "[")
    local deps = {}
    for _, dep in ipairs(job.needs) do
        assert(type(dep) == "string" and not deps[dep])
        deps[dep] = true
    end
    pending[job.id] = deps
end
while next(pending) do
    -- Publish completions only after the entire wave is known.
    local ready = json.array()
    for id, deps in pairs(pending) do
        local eligible = true
        for dep in pairs(deps) do
            if not done[dep] then eligible = false end
        end
        if eligible then table.insert(ready,id) end
    end
    assert(#ready > 0, "cyclic or unknown dependency")
    table.sort(ready)
    table.insert(waves,ready)
    for _, id in ipairs(ready) do done[id], pending[id] = true,nil end
end
rover.result({waves=waves})
