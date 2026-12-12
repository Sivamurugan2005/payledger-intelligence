WITH activity AS (SELECT customer_id,substr(paid_at,1,7) AS activity_month FROM payment CROSS JOIN reporting_config WHERE status='CAPTURED' AND paid_at<as_of GROUP BY 1,2),
first_seen AS (SELECT customer_id,MIN(activity_month) AS cohort_month FROM activity GROUP BY customer_id),
cohort_size AS (SELECT cohort_month,COUNT(*) AS customers FROM first_seen GROUP BY cohort_month)
SELECT f.cohort_month,a.activity_month,COUNT(*) AS active_customers,s.customers AS cohort_customers,
 ROUND(100.0*COUNT(*)/s.customers,2) AS retention_pct
FROM activity a JOIN first_seen f USING(customer_id) JOIN cohort_size s USING(cohort_month)
GROUP BY f.cohort_month,a.activity_month,s.customers ORDER BY 1,2;
