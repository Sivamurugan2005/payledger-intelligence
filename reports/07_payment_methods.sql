SELECT method,COUNT(*) AS attempts,SUM(status='FAILED') AS failures,
 ROUND(100.0*SUM(status='FAILED')/COUNT(*),2) AS failure_pct,
 ROUND(SUM(CASE WHEN status='CAPTURED' THEN amount_paise ELSE 0 END)/100.0,2) AS captured_inr
FROM payment CROSS JOIN reporting_config WHERE paid_at<as_of GROUP BY method ORDER BY failure_pct DESC;
