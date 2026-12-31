# Month-end invoice reconciliation

Finance needs a discrepancy report matching two exports. Read `input/invoices.csv` and `input/payments.csv` with the exact header `id,cents`. Each ID is a nonempty string, possibly quoted, Unicode or zero-padded. Invoice IDs must be unique. Add all payments for each ID. Amounts are unsigned decimal digits in integer cents, at most 1 billion per line. Each file has at most 1,000 data rows. Do not convert IDs to numbers.

Return `{"matched":1,"exceptions":[{"id":"007","kind":"balance","delta":200}]}` with the actual values. A match needs both sides and equal amounts. Include the union of IDs. Use `unpaid` for no payment, `orphan` for no invoice, `balance` for unequal totals with both sides. Delta is invoice minus total payments, with absent sides zero. Sort exceptions by ID in UTF-8 byte order. Return an empty array if none.

Reject duplicate invoices, wrong headers and malformed rows or amounts. Grants allow reading `input` only.
