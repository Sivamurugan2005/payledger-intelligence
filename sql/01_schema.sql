PRAGMA foreign_keys = ON;
BEGIN;
CREATE TABLE customer (
 customer_id INTEGER PRIMARY KEY, customer_name TEXT NOT NULL,
 city TEXT NOT NULL, joined_on TEXT NOT NULL
);
CREATE TABLE merchant (
 merchant_id INTEGER PRIMARY KEY, merchant_name TEXT NOT NULL,
 category TEXT NOT NULL, fee_bps INTEGER NOT NULL CHECK(fee_bps BETWEEN 0 AND 10000)
);
CREATE TABLE payment (
 payment_id INTEGER PRIMARY KEY, customer_id INTEGER NOT NULL REFERENCES customer,
 merchant_id INTEGER NOT NULL REFERENCES merchant, paid_at TEXT NOT NULL,
 amount_paise INTEGER NOT NULL CHECK(amount_paise > 0),
 fee_paise INTEGER NOT NULL CHECK(fee_paise BETWEEN 0 AND amount_paise),
 method TEXT NOT NULL CHECK(method IN ('UPI','CARD','NETBANKING','WALLET')),
 status TEXT NOT NULL CHECK(status IN ('CAPTURED','FAILED')),
 CHECK(status='CAPTURED' OR fee_paise=0)
);
-- Raw deliveries deliberately allow duplicates and invalid business values.
CREATE TABLE settlement_stage (
 raw_id INTEGER PRIMARY KEY AUTOINCREMENT, event_id TEXT NOT NULL,
 payment_id INTEGER NOT NULL, event_at TEXT NOT NULL,
 event_type TEXT NOT NULL, amount_paise INTEGER NOT NULL
);
CREATE TABLE settlement_event (
 event_id TEXT PRIMARY KEY, raw_id INTEGER NOT NULL UNIQUE REFERENCES settlement_stage,
 payment_id INTEGER NOT NULL REFERENCES payment, event_at TEXT NOT NULL,
 event_type TEXT NOT NULL CHECK(event_type IN ('CREDIT','REVERSAL')),
 amount_paise INTEGER NOT NULL CHECK(amount_paise > 0)
);
CREATE TABLE settlement_reject (
 raw_id INTEGER PRIMARY KEY REFERENCES settlement_stage, reason TEXT NOT NULL
);
CREATE TABLE reporting_config (
 singleton INTEGER PRIMARY KEY CHECK(singleton=1), as_of TEXT NOT NULL,
 sla_hours INTEGER NOT NULL CHECK(sla_hours>0)
);
INSERT INTO reporting_config VALUES (1,'2026-11-01 00:00:00',72);
CREATE INDEX ix_payment_customer_time ON payment(customer_id,paid_at);
CREATE INDEX ix_payment_merchant_time ON payment(merchant_id,paid_at);
CREATE INDEX ix_payment_time ON payment(paid_at);
CREATE INDEX ix_stage_event ON settlement_stage(event_id,raw_id);
CREATE INDEX ix_settlement_payment_time ON settlement_event(payment_id,event_at);
COMMIT;
