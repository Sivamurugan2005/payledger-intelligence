SELECT payment_id,customer_id,merchant_id,paid_at,status,amount_paise/100.0 AS amount_inr,
 attempts_10m,failures_10m,high_amount,velocity_flag,repeated_failure_flag,risk_score,risk_band
FROM v_payment_risk WHERE risk_band!='NORMAL' ORDER BY risk_score DESC,paid_at DESC,payment_id;
