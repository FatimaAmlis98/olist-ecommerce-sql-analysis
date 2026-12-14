SET client_min_messages = warning;  -- hide "does not exist, skipping" notices

-- =============================================================================
-- 00_setup/01_schemas.sql
-- Creates the four schemas used by the project. Re-runnable: drops everything
-- first so a fresh run always starts from a clean slate.
--
--   raw       : CSVs loaded "as is", every column TEXT. Loading can never fail
--               on a bad value, so we can inspect problems instead of hitting
--               a COPY error halfway through.
--   dq        : the data-quality issue log.
--   clean     : typed tables with primary keys, foreign keys and indexes.
--               Built from raw after the cleaning rules are applied.
--   analytics : views that answer the business questions (and feed Power BI).
-- =============================================================================

DROP SCHEMA IF EXISTS analytics CASCADE;
DROP SCHEMA IF EXISTS clean     CASCADE;
DROP SCHEMA IF EXISTS dq        CASCADE;
DROP SCHEMA IF EXISTS raw       CASCADE;

CREATE SCHEMA raw;
CREATE SCHEMA dq;
CREATE SCHEMA clean;
CREATE SCHEMA analytics;
