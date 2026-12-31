# Warehouse dispatch with replay protection

Workflow input is `{"batch":"B7","lines":[{"sku":"A","qty":2}]}`. A batch has a nonempty string ID and 1 to 50 distinct nonempty string SKUs with positive integer quantities up to 1000. Use the existing `warehouse.db`. Tables are `stock(sku TEXT PRIMARY KEY, available INTEGER NOT NULL CHECK(available>=0))` and `batches(id TEXT PRIMARY KEY, payload TEXT NOT NULL)`. The payload is the compact Roverlang `json.encode` of the ordered lines array. No concurrent writers in this exercise.

Check every SKU exists. Apply all decrements and record the batch atomically. Use bound SQL parameters. Reject shortages, unknown items, duplicate lines and conflicting reuse of the ID without leaving any changes. An identical replay must return `{"status":"replayed"}` even if the remaining stock can no longer satisfy it. A new success returns `{"status":"applied"}`. Only database read and write grants for that file are available.
