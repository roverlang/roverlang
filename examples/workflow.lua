-- Run with --input-json '{"count":3}' -- staging
local request = rover.input()
assert(type(request.count) == "number", "Expected numeric count")
rover.result({ target = assert(arg[1], "Expected target"), count = request.count })
