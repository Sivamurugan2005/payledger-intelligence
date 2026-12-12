SELECT (SELECT COUNT(*) FROM payment p CROSS JOIN reporting_config c WHERE p.paid_at<c.as_of) AS attempts,
 COUNT(*) AS captured_payments,
 ROUND(SUM(amount_paise)/100.0,2) AS gross_inr,
 ROUND(SUM(fee_paise)/100.0,2) AS fees_inr,
 ROUND(SUM(expected_paise)/100.0,2) AS expected_inr,
 ROUND(SUM(settled_paise)/100.0,2) AS settled_inr,
 ROUND(100.0*SUM(reconciliation_status='MATCHED')/COUNT(*),2) AS match_pct,
 SUM(overdue_exception) AS overdue_exceptions,
 ROUND(SUM(CASE WHEN overdue_exception=1 AND variance_paise>0 THEN variance_paise ELSE 0 END)/100.0,2) AS overdue_shortfall_inr
FROM v_reconciliation;
