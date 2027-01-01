local function dispatch()
    local input = rover.input()
    if type(input) ~= "table"
        or type(input.batch) ~= "string"
        or input.batch == ""
        or type(input.lines) ~= "table" then
        return nil, "invalid batch"
    end

    local lines = input.lines
    local count = #lines
    if count < 1 or count > 50 then
        return nil, "invalid lines"
    end
    for key in pairs(lines) do
        if type(key) ~= "number" or key % 1 ~= 0 or key < 1 or key > count then
            return nil, "invalid lines"
        end
    end

    local seen = {}
    local quantities = {}
    for i = 1, count do
        local line = lines[i]
        if type(line) ~= "table"
            or type(line.sku) ~= "string"
            or line.sku == ""
            or type(line.qty) ~= "number"
            or line.qty < 1
            or line.qty > 1000
            or line.qty % 1 ~= 0 then
            return nil, "invalid line"
        end
        if seen[line.sku] then
            return nil, "duplicate SKU"
        end
        seen[line.sku] = true
        quantities[i] = math.floor(line.qty)
    end

    local db = "warehouse.db"
    local payload = json.encode(lines)
    local batches = sqlite.query(db, "SELECT payload FROM batches WHERE id = ?", {input.batch})
    if batches[1] then
        if batches[1].payload == payload then
            return {status = "replayed"}
        end
        return nil, "batch conflict"
    end

    local shortage = false
    local statements = {}
    for i = 1, count do
        local sku = lines[i].sku
        local qty = quantities[i]
        local rows = sqlite.query(db, "SELECT available FROM stock WHERE sku = ?", {sku})
        if not rows[1] then
            return nil, "unknown SKU"
        end
        if rows[1].available < qty then
            shortage = true
        end
        statements[i] = {
            sql = "UPDATE stock SET available = available - ? WHERE sku = ?",
            params = {qty, sku}
        }
    end
    if shortage then
        return nil, "insufficient stock"
    end

    statements[count + 1] = {
        sql = "INSERT INTO batches (id, payload) VALUES (?, ?)",
        params = {input.batch, payload}
    }
    sqlite.transaction(db, statements)
    return {status = "applied"}
end

local ok, result, failure = pcall(dispatch)
if not ok then
    error("dispatch failed", 0)
end
if not result then
    error(failure, 0)
end
rover.result(result)
