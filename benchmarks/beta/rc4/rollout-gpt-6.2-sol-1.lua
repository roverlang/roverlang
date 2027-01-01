local function is_array(value)
    return type(value) == "table" and json.encode(value):sub(1, 1) == "["
end

local function byte_less(left, right)
    for index = 1, math.min(#left, #right) do
        local a, b = left:byte(index), right:byte(index)
        if a ~= b then
            return a < b
        end
    end
    return #left < #right
end

local function build_waves()
    local jobs = json.read("input/jobs.json")
    assert(is_array(jobs) and #jobs <= 50)

    local by_id = {}
    local ids = {}
    for _, job in ipairs(jobs) do
        assert(type(job) == "table")
        local id = job.id
        assert(type(id) == "string" and id ~= "" and by_id[id] == nil)
        assert(is_array(job.needs))
        by_id[id] = {needs = job.needs, remaining = #job.needs, dependents = {}}
        ids[#ids + 1] = id
    end

    local wave = json.array()
    for _, id in ipairs(ids) do
        local job = by_id[id]
        local seen = {}
        for _, prerequisite in ipairs(job.needs) do
            assert(type(prerequisite) == "string")
            local dependency = by_id[prerequisite]
            assert(dependency and not seen[prerequisite])
            seen[prerequisite] = true
            local dependents = dependency.dependents
            dependents[#dependents + 1] = id
        end
        if job.remaining == 0 then
            wave[#wave + 1] = id
        end
    end

    local waves = json.array()
    local completed = 0
    while #wave > 0 do
        table.sort(wave, byte_less)
        waves[#waves + 1] = wave
        completed = completed + #wave

        local next_wave = json.array()
        for _, id in ipairs(wave) do
            for _, dependent_id in ipairs(by_id[id].dependents) do
                local dependent = by_id[dependent_id]
                dependent.remaining = dependent.remaining - 1
                if dependent.remaining == 0 then
                    next_wave[#next_wave + 1] = dependent_id
                end
            end
        end
        wave = next_wave
    end

    assert(completed == #ids)
    return {waves = waves}
end

local ok, result = pcall(build_waves)
if not ok then
    error("invalid or unreadable job list", 0)
end
rover.result(result)
