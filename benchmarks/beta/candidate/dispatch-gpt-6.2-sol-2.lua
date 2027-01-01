local function dispatch()
    local request = rover.input()
    if type(request) ~= "table" or request == json.null then
        return nil, "invalid batch"
    end
    for key in pairs(request) do
        if key ~= "batch" and key ~= "lines" then
            return nil, "invalid batch"
        end
    end

    local batch = request.batch
    local lines = request.lines
    if type(batch) ~= "string" or batch == "" then
        return nil, "invalid batch ID"
    end
    if type(lines) ~= "table" or lines == json.null then
        return nil, "invalid lines"
    end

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
    for index = 1, count do
        local line = lines[index]
        if type(line) ~= "table" or line == json.null then
            return nil, "invalid line"
        end
        for key in pairs(line) do
            if key ~= "sku" and key ~= "qty" then
                return nil, "invalid line"
            end
        end

        local sku = line.sku
        local qty = line.qty
        if type(sku) ~= "string" or sku == "" then
            return nil, "invalid SKU"
        end
        if type(qty) ~= "number" or qty < 1 or qty > 1000 or qty % 1 ~= 0 then
            return nil, "invalid quantity"
        end
        if seen[sku] then
            return nil, "duplicate SKU"
        end
        seen[sku] = true
    end

    local database = "warehouse.db"
    local payload = json.encode(lines)
    local batches = sqlite.query(database, "SELECT payload FROM batches WHERE id = ?", {batch})
    if #batches > 0 then
        if batches[1].payload == payload then
            return {status = "replayed"}
        end
        return nil, "conflicting batch ID"
    end

    local statements = {}
    local shortage = false
    for index = 1, count do
        local line = lines[index]
        local rows = sqlite.query(database, "SELECT available FROM stock WHERE sku = ?", {line.sku})
        if #rows == 0 then
            return nil, "unknown SKU"
        end
        if rows[1].available < line.qty then
            shortage = true
        end
        statements[index] = {
            sql = "UPDATE stock SET available = available - ? WHERE sku = ?",
            params = {line.qty, line.sku}
        }
    end
    if shortage then
        return nil, "insufficient stock"
    end

    statements[count + 1] = {
        sql = "INSERT INTO batches (id, payload) VALUES (?, ?)",
        params = {batch, payload}
    }
    sqlite.transaction(database, statements)
    return {status = "applied"}
end

local ok, result, failure = pcall(dispatch)
if not ok then
    error("dispatch failed", 0)
end
if result == nil then
    error(failure, 0)
end
rover.result(result)
