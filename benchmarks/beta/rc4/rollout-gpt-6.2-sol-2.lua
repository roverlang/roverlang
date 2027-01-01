local function invalid_jobs()
    error("invalid jobs", 0)
end

local function is_array(value)
    return type(value) == "table" and json.encode(value):sub(1, 1) == "["
end

local function byte_less(left, right)
    for index = 1, math.min(#left, #right) do
        local left_byte, right_byte = left:byte(index), right:byte(index)
        if left_byte ~= right_byte then
            return left_byte < right_byte
        end
    end
    return #left < #right
end

local function build_waves()
    rover.input()
    local jobs = json.read("input/jobs.json")
    if type(jobs) ~= "table" or #jobs > 50 or not is_array(jobs) then
        invalid_jobs()
    end

    local jobs_by_id = {}
    local ids = json.array()
    for _, job in ipairs(jobs) do
        if type(job) ~= "table" or type(job.id) ~= "string"
            or job.id == "" or jobs_by_id[job.id] then
            invalid_jobs()
        end
        jobs_by_id[job.id] = job
        ids[#ids + 1] = job.id
    end

    local remaining = {}
    local dependents = {}
    for _, id in ipairs(ids) do
        dependents[id] = {}
    end

    local ready = json.array()
    for _, id in ipairs(ids) do
        local needs = jobs_by_id[id].needs
        if type(needs) ~= "table" or #needs > #jobs or not is_array(needs) then
            invalid_jobs()
        end

        local seen = {}
        for _, prerequisite in ipairs(needs) do
            if type(prerequisite) ~= "string" or not jobs_by_id[prerequisite]
                or seen[prerequisite] then
                invalid_jobs()
            end
            seen[prerequisite] = true
            local successors = dependents[prerequisite]
            successors[#successors + 1] = id
        end

        remaining[id] = #needs
        if #needs == 0 then
            ready[#ready + 1] = id
        end
    end

    local waves = json.array()
    local scheduled = 0
    while #ready > 0 do
        table.sort(ready, byte_less)
        waves[#waves + 1] = ready
        scheduled = scheduled + #ready

        local next_wave = json.array()
        for _, id in ipairs(ready) do
            for _, dependent in ipairs(dependents[id]) do
                remaining[dependent] = remaining[dependent] - 1
                if remaining[dependent] == 0 then
                    next_wave[#next_wave + 1] = dependent
                end
            end
        end
        ready = next_wave
    end

    if scheduled ~= #jobs then
        invalid_jobs()
    end

    return {waves = waves}
end

local ok, result = pcall(build_waves)
if not ok then
    invalid_jobs()
end
rover.result(result)
