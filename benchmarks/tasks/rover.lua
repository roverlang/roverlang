-- Each trial has an independent working directory and only its fixture grants.
local task = env.get("BENCH_TASK")
if task == "read" or task == "missing" then
    fs.write("out", fs.read("input/hello world.txt"))
elseif task == "json" then
    local config = json.read("input/config.json")
    config.build = 7
    json.write("out", config)
elseif task == "inventory" then
    fs.write("out", table.concat(fs.list("input"), "\n") .. "\n")
elseif task == "child" then
    local child = process.run(env.get("BENCH_PY"), {
        args = {"-I", "-S", "input/child.py", "two words", "$(literal)"}
    })
    fs.write("out", child.exit_code .. ":" .. child.stderr)
else
    error("Unknown trial")
end
