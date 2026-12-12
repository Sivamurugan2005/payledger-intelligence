-- Reporting timestamps are UTC. The as-of boundary is exclusive.
CREATE VIEW v_reconciliation AS
WITH ledger AS (
 SELECT s.payment_id, COUNT(*) AS event_count,
 SUM(CASE WHEN s.event_type='CREDIT' THEN s.amount_paise ELSE -s.amount_paise END) AS settled_paise,
 MIN(s.event_at) AS first_event_at, MAX(s.event_at) AS last_event_at
 FROM settlement_event s CROSS JOIN reporting_config c WHERE s.event_at<c.as_of GROUP BY s.payment_id
), base AS (
 SELECT p.*,p.amount_paise-p.fee_paise AS expected_paise,
 COALESCE(l.settled_paise,0) AS settled_paise, COALESCE(l.event_count,0) AS event_count,
 l.first_event_at,l.last_event_at,datetime(p.paid_at,printf('+%d hours',c.sla_hours)) AS due_at,c.as_of
 FROM payment p CROSS JOIN reporting_config c LEFT JOIN ledger l USING(payment_id)
 WHERE p.status='CAPTURED' AND p.paid_at<c.as_of
)
SELECT *,expected_paise-settled_paise AS variance_paise,
 CASE WHEN settled_paise=expected_paise THEN 'MATCHED'
 WHEN settled_paise>expected_paise THEN 'OVERPAID'
 WHEN event_count=0 AND as_of<=due_at THEN 'PENDING_WITHIN_SLA'
 WHEN event_count=0 THEN 'MISSING_OVERDUE'
 WHEN settled_paise=0 THEN 'ZERO_NET_SETTLEMENT'
 WHEN settled_paise<0 THEN 'NEGATIVE_NET_SETTLEMENT'
 ELSE 'UNDERPAID' END AS reconciliation_status,
 CASE WHEN as_of>due_at AND settled_paise!=expected_paise THEN 1 ELSE 0 END AS overdue_exception,
 CASE WHEN last_event_at>due_at THEN 1 ELSE 0 END AS has_late_event
FROM base;
-- Risk flags are heuristic signals, NOT confirmed fraud or an ML prediction.
CREATE VIEW v_payment_risk AS
WITH features AS (
 SELECT p.*,
 COUNT(*) OVER(PARTITION BY customer_id ORDER BY unixepoch(paid_at) RANGE BETWEEN 600 PRECEDING AND CURRENT ROW) AS attempts_10m,
 SUM(CASE WHEN status='FAILED' THEN 1 ELSE 0 END) OVER(PARTITION BY customer_id ORDER BY unixepoch(paid_at) RANGE BETWEEN 600 PRECEDING AND CURRENT ROW) AS failures_10m
 FROM payment p CROSS JOIN reporting_config c WHERE paid_at<c.as_of
), flags AS (
 SELECT *,CASE WHEN amount_paise>=10000000 THEN 1 ELSE 0 END AS high_amount,
 CASE WHEN attempts_10m>=5 THEN 1 ELSE 0 END AS velocity_flag,
 CASE WHEN failures_10m>=3 THEN 1 ELSE 0 END AS repeated_failure_flag FROM features
)
SELECT *, 40*high_amount+40*velocity_flag+20*repeated_failure_flag AS risk_score,
 CASE WHEN 40*high_amount+40*velocity_flag+20*repeated_failure_flag>=80 THEN 'HIGH'
 WHEN high_amount+velocity_flag+repeated_failure_flag>0 THEN 'REVIEW' ELSE 'NORMAL' END AS risk_band
FROM flags;
CREATE VIEW v_daily_kpi AS
SELECT date(paid_at) AS payment_day, COUNT(*) AS attempts,
 SUM(status='CAPTURED') AS captured, SUM(status='FAILED') AS failed,
 ROUND(100.0*SUM(status='CAPTURED')/COUNT(*),2) AS success_pct,
 SUM(CASE WHEN status='CAPTURED' THEN amount_paise ELSE 0 END) AS captured_paise,
 SUM(fee_paise) AS fee_paise
FROM payment CROSS JOIN reporting_config WHERE paid_at<as_of GROUP BY date(paid_at);
CREATE VIEW v_merchant_exposure AS
SELECT m.merchant_id,m.merchant_name,m.category,COUNT(*) AS captured_count,
 SUM(r.expected_paise) AS expected_paise, SUM(r.settled_paise) AS settled_paise,
 SUM(CASE WHEN r.overdue_exception=1 AND r.variance_paise>0 THEN r.variance_paise ELSE 0 END) AS overdue_shortfall_paise,
 SUM(CASE WHEN r.variance_paise<0 THEN -r.variance_paise ELSE 0 END) AS overpayment_paise,
 SUM(r.overdue_exception) AS overdue_count
FROM v_reconciliation r JOIN merchant m USING(merchant_id) GROUP BY m.merchant_id;
