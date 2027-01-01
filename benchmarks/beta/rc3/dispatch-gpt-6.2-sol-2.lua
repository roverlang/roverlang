local function dispatch()
    local request = rover.input()
    if type(request) ~= "table"
        or type(request.batch) ~= "string" or request.batch == ""
        or type(request.lines) ~= "table" or request.lines == json.null then
        return nil, "invalid input"
    end

    local lines = request.lines
    local count = #lines
    if count < 1 or count > 50 then
        return nil, "invalid lines"
    end
    for key in pairs(lines) do
        if type(key) ~= "number" or key % 1 ~= 0 or key < 1 or key > count then
            return nil, "invalid lines"
        end
    end

    local skus = {}
    local quantities = {}
    local placeholders = {}
    for index = 1, count do
        local line = lines[index]
        if type(line) ~= "table" or line == json.null
            or type(line.sku) ~= "string" or line.sku == ""
            or type(line.qty) ~= "number" or line.qty % 1 ~= 0
            or line.qty < 1 or line.qty > 1000 then
            return nil, "invalid line"
        end
        for key in pairs(line) do
            if key ~= "sku" and key ~= "qty" then
                return nil, "invalid line"
            end
        end
        if quantities[line.sku] ~= nil then
            return nil, "duplicate SKU"
        end
        quantities[line.sku] = line.qty
        skus[index] = line.sku
        placeholders[index] = "?"
    end

    local database = "warehouse.db"
    local payload = json.encode(lines)
    local batches = sqlite.query(database,
        "SELECT payload FROM batches WHERE id = ?", {request.batch})
    if #batches > 0 then
        if batches[1].payload == payload then
            return "replayed"
        end
        return nil, "batch conflict"
    end

    local stock = sqlite.query(database,
        "SELECT sku, available FROM stock WHERE sku IN ("
            .. table.concat(placeholders, ", ") .. ")", skus)
    if #stock ~= count then
        return nil, "unknown SKU"
    end
    for _, row in ipairs(stock) do
        if row.available < quantities[row.sku] then
            return nil, "insufficient stock"
        end
    end

    local statements = {}
    for index, line in ipairs(lines) do
        statements[index] = {
            sql = "UPDATE stock SET available = available - ? WHERE sku = ?",
            params = {line.qty, line.sku}
        }
    end
    statements[count + 1] = {
        sql = "INSERT INTO batches (id, payload) VALUES (?, ?)",
        params = {request.batch, payload}
    }

    sqlite.transaction(database, statements)
    return "applied"
end

local ok, status, reason = pcall(dispatch)
if not ok then
    error("dispatch failed", 0)
end
if status == nil then
    error(reason, 0)
end
rover.result({status = status})
