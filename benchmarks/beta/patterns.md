# Field notes for Roverlang agents

Keep built-in module names available. A loop variable named `path` shadows the module during the loop. Give each filename a distinct local name.

```lua
for _, relative_path in ipairs(fs.glob("**", "input/dist")) do
    local filename = path.join({"input/dist", relative_path})
    local digest = hash.sha256(filename)
    -- Compare this digest with the entry for relative_path.
end
```

Lua string methods and the regex module use different pattern syntax. For unsigned ASCII decimal text, both expressions below match the entire value. The regex module treats `%d` as literal text. Validate before conversion and keep identifiers such as `"007"` as strings.

```lua
local text = "123"
assert(text:match("^%d+$"))
assert(regex.is_match("^[0-9]+$", text))
assert(not regex.is_match("^%d+$", text))
```
