-- =============================================================================
-- 04_analysis/04_review_vs_delay.sql
-- Question: How much does a late delivery hurt the review score?
-- Why it matters: this is the link between operations (delay) and customer
-- experience (review). If the drop is steep, delivery is the lever to pull.
-- Techniques: CASE bucketing, conditional aggregation, CORR(), share-of-total
--             window.
-- =============================================================================

CREATE OR REPLACE VIEW analytics.review_by_delay AS
WITH bucketed AS (
    SELECT order_id, review_score, delay_days,
           CASE
               WHEN delay_days <= -15 THEN '01. 15+ days early'
               WHEN delay_days <= -8  THEN '02. 8-14 days early'
               WHEN delay_days <= -1  THEN '03. 1-7 days early'
               WHEN delay_days =  0   THEN '04. On the day'
               WHEN delay_days <= 3   THEN '05. 1-3 days late'
               WHEN delay_days <= 7   THEN '06. 4-7 days late'
               WHEN delay_days <= 14  THEN '07. 8-14 days late'
               ELSE                        '08. 15+ days late'
           END AS delay_bucket
    FROM analytics.order_facts
    WHERE is_delivered AND in_window AND review_score IS NOT NULL
)
SELECT delay_bucket,
       COUNT(*)                                                    AS orders,
       ROUND(100.0 * COUNT(*) / SUM(COUNT(*)) OVER (), 1)          AS pct_of_orders,
       ROUND(AVG(review_score), 2)                                 AS avg_review,
       ROUND(100.0 * AVG((review_score <= 2)::int), 1)             AS pct_1_2_stars,
       ROUND(100.0 * AVG((review_score = 5)::int), 1)              AS pct_5_stars
FROM bucketed
GROUP BY delay_bucket;

SELECT * FROM analytics.review_by_delay ORDER BY delay_bucket;

-- Headline comparison: on time vs late.
SELECT CASE WHEN is_late THEN 'late' ELSE 'on time' END            AS delivery,
       COUNT(*)                                                    AS orders,
       ROUND(AVG(review_score), 2)                                 AS avg_review,
       ROUND(100.0 * AVG((review_score <= 2)::int), 1)             AS pct_1_2_stars
FROM analytics.order_facts
WHERE is_delivered AND in_window AND review_score IS NOT NULL
GROUP BY is_late
ORDER BY delivery;

-- Correlation between delay and score (Pearson). Negative = later is worse.
SELECT ROUND(CORR(delay_days, review_score)::numeric, 3) AS corr_delay_vs_review
FROM analytics.order_facts
WHERE is_delivered AND in_window AND review_score IS NOT NULL;

-- What else drives 1-2 star reviews? Undelivered orders and multi-seller
-- orders (split shipments) are worth checking next to lateness.
SELECT CASE WHEN NOT is_delivered     THEN 'not delivered'
            WHEN is_late              THEN 'delivered late'
            WHEN sellers_count > 1    THEN 'on time, multi-seller'
            ELSE                           'on time, single seller' END AS order_type,
       COUNT(*)                                        AS reviewed_orders,
       ROUND(AVG(review_score), 2)                     AS avg_review,
       ROUND(100.0 * AVG((review_score <= 2)::int), 1) AS pct_1_2_stars
FROM analytics.order_facts
WHERE in_window AND review_score IS NOT NULL
GROUP BY 1
ORDER BY avg_review;
