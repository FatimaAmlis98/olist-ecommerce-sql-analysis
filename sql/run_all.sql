-- =============================================================================
-- run_all.sql : builds the whole project in one go.
--
--   psql -U postgres -d olist -f sql/run_all.sql
--
-- Run it from the REPOSITORY ROOT (the CSV paths are relative).
-- Takes about 2-4 minutes on a laptop; the 1M-row geolocation file is the
-- slowest part. Safe to re-run: step 1 drops and rebuilds everything.
-- =============================================================================
\set ON_ERROR_STOP on
\pset pager off
\timing on

\echo '=== 1/6  Schemas ==='
\i sql/00_setup/01_schemas.sql
\echo '=== 2/6  Raw tables + CSV load ==='
\i sql/01_load/01_raw_tables.sql
\i sql/01_load/02_copy_raw.sql
\echo '=== 3/6  Data-quality checks (writes dq.issue_log) ==='
\i sql/02_quality/01_dq_checks.sql
\echo '=== 4/6  Clean model: DDL + load with cleaning rules ==='
\i sql/03_clean/01_clean_ddl.sql
\i sql/03_clean/02_build_clean.sql
\echo '=== 5/6  Analysis ==='
\i sql/04_analysis/00_base_views.sql
\i sql/04_analysis/01_monthly_revenue_growth.sql
\i sql/04_analysis/02_seller_on_time_ranking.sql
\i sql/04_analysis/03_late_delivery_breakdown.sql
\i sql/04_analysis/04_review_vs_delay.sql
\i sql/04_analysis/05_rfm_segmentation.sql
\i sql/04_analysis/06_cohort_retention.sql
\i sql/04_analysis/07_revenue_impact.sql
\echo '=== 6/6  Export results to results/*.csv ==='
\i sql/05_export/01_export_results.sql
\echo '=== Done. Connect Power BI to database olist, schema analytics. ==='
