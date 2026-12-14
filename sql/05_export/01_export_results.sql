-- =============================================================================
-- 05_export/01_export_results.sql
-- Saves the key analysis views to results/*.csv (small files, safe to commit).
-- Handy for screenshots, for Excel, or for Power BI without a DB connection.
-- Run from the repository root (relative paths).
-- =============================================================================
\copy (SELECT * FROM analytics.monthly_revenue ORDER BY purchase_month)         TO 'results/01_monthly_revenue.csv'   WITH (FORMAT csv, HEADER true)
\copy (SELECT * FROM analytics.seller_on_time ORDER BY on_time_rank)            TO 'results/02_seller_on_time.csv'    WITH (FORMAT csv, HEADER true)
\copy (SELECT * FROM analytics.late_by_state ORDER BY late_rank)                TO 'results/03a_late_by_state.csv'    WITH (FORMAT csv, HEADER true)
\copy (SELECT * FROM analytics.late_by_category ORDER BY late_rank)             TO 'results/03b_late_by_category.csv' WITH (FORMAT csv, HEADER true)
\copy (SELECT * FROM analytics.late_by_lane ORDER BY late_rate_pct DESC)        TO 'results/03d_late_by_lane.csv'     WITH (FORMAT csv, HEADER true)
\copy (SELECT * FROM analytics.review_by_delay ORDER BY delay_bucket)           TO 'results/04_review_by_delay.csv'   WITH (FORMAT csv, HEADER true)
\copy (SELECT segment, COUNT(*) AS customers, ROUND(SUM(monetary),2) AS revenue, ROUND(AVG(recency_days)) AS avg_recency_days, ROUND(AVG(monetary),2) AS avg_spend FROM analytics.customer_rfm GROUP BY segment ORDER BY revenue DESC) TO 'results/05_rfm_segments.csv' WITH (FORMAT csv, HEADER true)
\copy (SELECT * FROM analytics.cohort_retention ORDER BY cohort_month, month_number) TO 'results/06_cohort_retention.csv' WITH (FORMAT csv, HEADER true)
\copy (SELECT * FROM analytics.revenue_impact)                                  TO 'results/07_revenue_impact.csv'    WITH (FORMAT csv, HEADER true)
\copy (SELECT check_id, check_type, table_name, description, rows_affected, rule_applied FROM dq.issue_log ORDER BY check_id) TO 'results/dq_issue_log.csv' WITH (FORMAT csv, HEADER true)
\copy (SELECT * FROM dq.row_counts)                                             TO 'results/dq_row_counts.csv'        WITH (FORMAT csv, HEADER true)
\echo 'Exported CSVs to results/'
