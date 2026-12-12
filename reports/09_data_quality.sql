SELECT reason,COUNT(*) AS rejected_deliveries FROM settlement_reject GROUP BY reason ORDER BY rejected_deliveries DESC,reason;
