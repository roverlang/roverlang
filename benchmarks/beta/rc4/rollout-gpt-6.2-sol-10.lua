local function is_array(value)
    if type(value) ~= "table" or value == json.null then
        return false
    end
    if next(value) == nil then
        return json.encode(value) == "[]"
    end
    return rawget(value, 1) ~= nil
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

local ok, jobs = pcall(json.read, "input/jobs.json")
if not ok then
    error("Could not read jobs JSON", 0)
end
if not is_array(jobs) or #jobs > 50 then
    error("Invalid job list", 0)
end

local known = {}
for _, job in ipairs(jobs) do
    if type(job) ~= "table" or job == json.null
        or type(job.id) ~= "string" or job.id == ""
        or not is_array(job.needs) then
        error("Invalid job", 0)
    end
    if known[job.id] then
        error("Duplicate job ID", 0)
    end
    known[job.id] = true
end

for _, job in ipairs(jobs) do
    local seen = {}
    for _, prerequisite in ipairs(job.needs) do
        if type(prerequisite) ~= "string" or not known[prerequisite] then
            error("Unknown prerequisite", 0)
        end
        if seen[prerequisite] then
            error("Duplicate prerequisite", 0)
        end
        seen[prerequisite] = true
    end
end

local waves = json.array()
local finished = {}
local remaining = #jobs

while remaining > 0 do
    local wave = {}
    for _, job in ipairs(jobs) do
        if not finished[job.id] then
            local ready = true
            for _, prerequisite in ipairs(job.needs) do
                if not finished[prerequisite] then
                    ready = false
                    break
                end
            end
            if ready then
                wave[#wave + 1] = job.id
            end
        end
    end

    if #wave == 0 then
        error("Dependency cycle", 0)
    end

    table.sort(wave, byte_less)
    waves[#waves + 1] = wave
    for _, id in ipairs(wave) do
        finished[id] = true
    end
    remaining = remaining - #wave
end

rover.result({waves = waves})
