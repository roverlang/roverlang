-- Verify the supplied archive before exposing files to the next task.
local input = rover.input()
local size = zip.extract("bundle.zip", "staged", input.digest)
rover.result({bytes = size, files = fs.glob("**/*", "staged")})
