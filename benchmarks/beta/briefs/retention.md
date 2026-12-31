# Backup retention review

The infrastructure team wants a deletion proposal only. Read `input/backups.json`, an array of records with nonempty string `id` and `service`, RFC 3339 `created` timestamps, boolean `hold` and integer `bytes` between 0 and 1 billion. At most 1,000 rows. IDs are globally unique. Reject duplicates, invalid timestamps or future backups.

Workflow input supplies `now` (RFC 3339) and `days` (integer 1–365). Keep every held backup and the newest backup of each service, including held backups in the newest calculation. Break timestamp ties by keeping the smaller UTF-8 ID. Propose only backups strictly older than `days` times 24 hours. An exact cutoff stays. Return `{"candidates":["old"],"bytes":42}` with IDs sorted by UTF-8 bytes and total reclaimable bytes. Reading `input` is the only permission. Never delete or modify anything.
