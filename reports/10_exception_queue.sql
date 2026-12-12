SELECT payment_id,merchant_id,paid_at,due_at,reconciliation_status,overdue_exception,
 expected_paise/100.0 AS expected_inr,settled_paise/100.0 AS settled_inr,variance_paise/100.0 AS variance_inr
FROM v_reconciliation WHERE reconciliation_status!='MATCHED' AND reconciliation_status!='PENDING_WITHIN_SLA'
ORDER BY overdue_exception DESC,ABS(variance_paise) DESC,payment_id;
