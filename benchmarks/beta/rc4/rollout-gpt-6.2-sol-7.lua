local function is_array(value)
    return type(value) == "table" and json.encode(value):sub(1, 1) == "["
end

local function byte_less(left, right)
    for index = 1, math.min(#left, #right) do
        local left_byte = left:byte(index)
        local right_byte = right:byte(index)
        if left_byte ~= right_byte then
            return left_byte < right_byte
        end
    end
    return #left < #right
end

local function deployment_waves()
    rover.input()
    local jobs = json.read("input/jobs.json")
    assert(is_array(jobs) and #jobs <= 50)

    local ids = {}
    local prerequisites = {}
    for _, job in ipairs(jobs) do
        assert(type(job) == "table")
        local id = job.id
        assert(type(id) == "string" and id ~= "" and prerequisites[id] == nil)
        assert(is_array(job.needs) and #job.needs <= #jobs)
        ids[#ids + 1] = id
        prerequisites[id] = job.needs
    end

    for _, id in ipairs(ids) do
        local seen = {}
        for _, dependency in ipairs(prerequisites[id]) do
            assert(type(dependency) == "string" and prerequisites[dependency] ~= nil)
            assert(not seen[dependency])
            seen[dependency] = true
        end
    end

    table.sort(ids, byte_less)
    local waves = json.array()
    local finished = {}
    local remaining = #ids

    while remaining > 0 do
        local wave = {}
        for _, id in ipairs(ids) do
            if not finished[id] then
                local ready = true
                for _, dependency in ipairs(prerequisites[id]) do
                    if not finished[dependency] then
                        ready = false
                        break
                    end
                end
                if ready then
                    wave[#wave + 1] = id
                end
            end
        end

        assert(#wave > 0)
        for _, id in ipairs(wave) do
            finished[id] = true
        end
        waves[#waves + 1] = wave
        remaining = remaining - #wave
    end

    return { waves = waves }
end

local ok, result = pcall(deployment_waves)
if not ok then
    error("invalid or unreadable job graph", 0)
end
rover.result(result)
