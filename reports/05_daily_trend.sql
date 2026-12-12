SELECT payment_day,attempts,captured,failed,success_pct,captured_paise/100.0 AS captured_inr,
 ROUND(AVG(captured_paise) OVER(ORDER BY payment_day ROWS BETWEEN 6 PRECEDING AND CURRENT ROW)/100.0,2) AS rolling_7_observed_days_inr
FROM v_daily_kpi ORDER BY payment_day;
