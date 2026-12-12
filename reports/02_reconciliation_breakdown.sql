SELECT reconciliation_status,COUNT(*) AS payments,
 ROUND(SUM(expected_paise)/100.0,2) AS expected_inr,
 ROUND(SUM(settled_paise)/100.0,2) AS settled_inr,
 ROUND(SUM(variance_paise)/100.0,2) AS net_variance_inr
FROM v_reconciliation GROUP BY reconciliation_status ORDER BY payments DESC;
