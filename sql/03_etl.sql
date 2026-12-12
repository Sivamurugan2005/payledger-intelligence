-- First arrival wins, including invalid first arrivals. New deliveries can be appended
-- and this script rerun safely; old classifications are immutable in this append-only model.
BEGIN IMMEDIATE;
DROP TABLE IF EXISTS temp.classified;
CREATE TEMP TABLE classified AS
WITH ranked AS (
 SELECT s.*, ROW_NUMBER() OVER(PARTITION BY event_id ORDER BY raw_id) AS arrival_rank
 FROM settlement_stage s
)
SELECT r.*, CASE
 WHEN arrival_rank>1 THEN 'DUPLICATE_EVENT'
 WHEN p.payment_id IS NULL THEN 'UNKNOWN_PAYMENT'
 WHEN p.status!='CAPTURED' THEN 'PAYMENT_NOT_CAPTURED'
 WHEN r.amount_paise<=0 THEN 'INVALID_AMOUNT'
 WHEN r.event_type NOT IN ('CREDIT','REVERSAL') THEN 'INVALID_EVENT_TYPE'
 WHEN datetime(r.event_at) IS NULL OR datetime(r.event_at)!=r.event_at THEN 'INVALID_TIMESTAMP'
 WHEN r.event_at<p.paid_at THEN 'EVENT_BEFORE_PAYMENT'
 ELSE NULL END AS reason
FROM ranked r LEFT JOIN payment p ON p.payment_id=r.payment_id;
INSERT INTO settlement_event(event_id,raw_id,payment_id,event_at,event_type,amount_paise)
SELECT event_id,raw_id,payment_id,event_at,event_type,amount_paise FROM classified WHERE reason IS NULL
ON CONFLICT(event_id) DO NOTHING;
INSERT INTO settlement_reject(raw_id,reason)
SELECT raw_id,reason FROM classified WHERE reason IS NOT NULL
ON CONFLICT(raw_id) DO NOTHING;
DROP TABLE temp.classified;
COMMIT;
