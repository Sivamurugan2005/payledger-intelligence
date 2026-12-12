SELECT substr(paid_at,1,7) AS month,COUNT(*) AS captured,
 SUM(overdue_exception) AS overdue_exceptions,SUM(has_late_event) AS payments_with_late_event,
 ROUND(100.0*SUM(overdue_exception)/COUNT(*),2) AS overdue_exception_pct
FROM v_reconciliation GROUP BY 1 ORDER BY 1;
