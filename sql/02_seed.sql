-- Reproducible synthetic data, no external download needed.
BEGIN;
WITH RECURSIVE n(i) AS (SELECT 1 UNION ALL SELECT i+1 FROM n WHERE i<5000)
INSERT INTO customer SELECT i, printf('Customer %05d',i),
 CASE i%6 WHEN 0 THEN 'Chennai' WHEN 1 THEN 'Bengaluru' WHEN 2 THEN 'Mumbai' WHEN 3 THEN 'Hyderabad' WHEN 4 THEN 'Delhi' ELSE 'Pune' END,
 date('2024-01-01',printf('+%d days',(i*47)%570)) FROM n;
WITH RECURSIVE n(i) AS (SELECT 1 UNION ALL SELECT i+1 FROM n WHERE i<250)
INSERT INTO merchant SELECT i, printf('Merchant %03d',i),
 CASE i%5 WHEN 0 THEN 'Retail' WHEN 1 THEN 'Food' WHEN 2 THEN 'Travel' WHEN 3 THEN 'Electronics' ELSE 'Services' END,
 50+(i%7)*25 FROM n;
WITH RECURSIVE n(i) AS (SELECT 1 UNION ALL SELECT i+1 FROM n WHERE i<25000),
base AS (
 SELECT i, CASE WHEN i>24970 THEN 1 ELSE 1+((i*7919+i/17)%5000) END AS cid,
 1+((i*137+i/11)%250) AS mid,
 CASE WHEN i>24970 THEN datetime('2026-10-28 15:00:00',printf('+%d seconds',(i-24971)*4))
 ELSE datetime('2026-08-01',printf('+%d minutes',((i*7919+i/13*37)%129600))) END AS ts,
 CASE WHEN i%97=0 OR i>24970 THEN 10000000+(i*53)%5000000 ELSE 10000+((i*17389+i/19*31)%990000) END AS amt,
 CASE (i+i/7)%4 WHEN 0 THEN 'UPI' WHEN 1 THEN 'CARD' WHEN 2 THEN 'NETBANKING' ELSE 'WALLET' END AS method,
 CASE WHEN i%13=0 THEN 'FAILED' ELSE 'CAPTURED' END AS status FROM n
)
INSERT INTO payment SELECT i,cid,mid,ts,amt,
 CASE WHEN status='CAPTURED' THEN (amt*m.fee_bps+5000)/10000 ELSE 0 END,method,status
 FROM base JOIN merchant m ON m.merchant_id=mid;
-- Settlement scenarios are based on payment_id modulo 100, independent of failure rule.
-- 0..5 missing; 6..10 short; 11..13 over; 14..17 split; 18..19 reversed;
-- 20..21 late; remaining exact. Events after reporting cutoff are retained, not counted early.
INSERT INTO settlement_stage(event_id,payment_id,event_at,event_type,amount_paise)
SELECT printf('EV-%06d-A',payment_id),payment_id,
 datetime(paid_at, CASE WHEN payment_id%100 BETWEEN 20 AND 21 THEN '+5 days' ELSE '+1 day' END),'CREDIT',
 CASE WHEN payment_id%100 BETWEEN 6 AND 10 THEN (amount_paise-fee_paise)*8/10
 WHEN payment_id%100 BETWEEN 11 AND 13 THEN amount_paise-fee_paise+5000
 WHEN payment_id%100 BETWEEN 14 AND 17 THEN (amount_paise-fee_paise)/2
 ELSE amount_paise-fee_paise END
FROM payment WHERE status='CAPTURED' AND payment_id%100>=6;
INSERT INTO settlement_stage(event_id,payment_id,event_at,event_type,amount_paise)
SELECT printf('EV-%06d-B',payment_id),payment_id,datetime(paid_at,'+2 days'),'CREDIT',
 amount_paise-fee_paise-(amount_paise-fee_paise)/2 FROM payment
WHERE status='CAPTURED' AND payment_id%100 BETWEEN 14 AND 17;
INSERT INTO settlement_stage(event_id,payment_id,event_at,event_type,amount_paise)
SELECT printf('EV-%06d-R',payment_id),payment_id,datetime(paid_at,'+2 days'),'REVERSAL',
 amount_paise-fee_paise FROM payment WHERE status='CAPTURED' AND payment_id%100 BETWEEN 18 AND 19;
-- Replay source deliveries, including a conflicting duplicate (first arrival wins).
INSERT INTO settlement_stage(event_id,payment_id,event_at,event_type,amount_paise)
SELECT event_id,payment_id,event_at,event_type,amount_paise FROM settlement_stage WHERE raw_id%101=0;
INSERT INTO settlement_stage(event_id,payment_id,event_at,event_type,amount_paise)
SELECT event_id,payment_id,event_at,event_type,amount_paise+100 FROM settlement_stage WHERE raw_id=1;
INSERT INTO settlement_stage(event_id,payment_id,event_at,event_type,amount_paise) VALUES
 ('BAD-UNKNOWN',999999,'2026-10-01 00:00:00','CREDIT',5000),
 ('BAD-AMOUNT',1,'2026-10-01 00:00:00','CREDIT',-500),
 ('BAD-TYPE',1,'2026-10-01 00:00:00','OTHER',500),
 ('BAD-TIME',1,'not-a-date','CREDIT',500),
 ('BAD-EARLY',1,'2020-01-01 00:00:00','CREDIT',500),
 ('BAD-FAILED',13,'2026-12-01 00:00:00','CREDIT',500);
COMMIT;
