SELECT merchant_id,merchant_name,category,captured_count,overdue_count,
 ROUND(overdue_shortfall_paise/100.0,2) AS overdue_shortfall_inr,
 ROUND(overpayment_paise/100.0,2) AS overpayment_inr,
 DENSE_RANK() OVER(ORDER BY overdue_shortfall_paise DESC) AS exposure_rank
FROM v_merchant_exposure ORDER BY exposure_rank,merchant_id LIMIT 20;
