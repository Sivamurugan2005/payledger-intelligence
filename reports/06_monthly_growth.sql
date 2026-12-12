WITH monthly AS (SELECT substr(payment_day,1,7) AS month,SUM(captured_paise) AS gross,SUM(fee_paise) AS fees FROM v_daily_kpi GROUP BY 1),
prev AS (SELECT *,LAG(gross) OVER(ORDER BY month) AS previous_gross FROM monthly)
SELECT month,gross/100.0 AS gross_inr,fees/100.0 AS fees_inr,
 ROUND(100.0*(gross-previous_gross)/NULLIF(previous_gross,0),2) AS mom_growth_pct FROM prev ORDER BY month;
