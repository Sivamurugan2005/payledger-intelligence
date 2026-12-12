WITH totals AS (SELECT p.customer_id,c.city,SUM(p.amount_paise) AS spend,COUNT(*) AS payments
 FROM payment p JOIN customer c USING(customer_id) CROSS JOIN reporting_config cfg
 WHERE p.status='CAPTURED' AND p.paid_at<cfg.as_of GROUP BY p.customer_id,c.city),
 ranked AS (SELECT *,DENSE_RANK() OVER(PARTITION BY city ORDER BY spend DESC) AS city_rank FROM totals)
SELECT customer_id,city,payments,spend/100.0 AS spend_inr,city_rank FROM ranked WHERE city_rank<=5 ORDER BY city,city_rank,customer_id;
