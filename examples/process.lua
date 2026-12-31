-- The caller grants the executable separately from access to its path.
-- Only explicitly supplied variables reach the child.
local program = assert(env.get("ROVER_EXE"))
local child = process.run(program, {
    args = {"--version"},
    timeout = 5,
    stream = true
})
assert(not child.timed_out and child.exit_code == 0, child.stderr)
-- Live events go to stderr. Keep stdout available for the final value.
print(child.stdout:match("^[^\r\n]+"))
