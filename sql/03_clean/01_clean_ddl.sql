-- =============================================================================
-- 03_clean/01_clean_ddl.sql
-- Typed, constrained tables. This is the model every analysis query uses.
--
-- Type choices (and why):
--   * IDs are 32-char hex hashes          -> CHAR(32)
--   * Zip prefixes keep leading zeros     -> CHAR(5)  (never INTEGER)
--   * Money                               -> NUMERIC(10,2) (exact, no float rounding)
--   * Event times have no time zone in the source (Brazil local time)
--                                         -> TIMESTAMP (without time zone)
--   * Small counts                        -> SMALLINT / INTEGER
-- Keys:
--   * Composite PKs where the grain is "one row per order line/payment/review".
--   * FKs on every relationship that is complete in the data. Customers ->
--     geolocation is NOT an FK because 279 customer zips have no geo point
--     (see dq.issue_log O08).
-- Indexes:
--   * PostgreSQL does not index FK columns automatically, so we add one for
--     every FK used in joins, plus the date/status columns used in filters.
-- =============================================================================

CREATE TABLE clean.category_translation (
    product_category_name         VARCHAR(60) PRIMARY KEY,
    product_category_name_english VARCHAR(60) NOT NULL
);

CREATE TABLE clean.geolocation (
    zip_code_prefix CHAR(5)      PRIMARY KEY,
    lat             NUMERIC(9,6) NOT NULL,
    lng             NUMERIC(9,6) NOT NULL,
    city            VARCHAR(60),
    state           CHAR(2),
    n_points        INTEGER      NOT NULL   -- how many raw points were averaged
);

CREATE TABLE clean.customers (
    customer_id        CHAR(32)    PRIMARY KEY,   -- one per ORDER (see D03)
    customer_unique_id CHAR(32)    NOT NULL,      -- one per PERSON
    zip_code_prefix    CHAR(5)     NOT NULL,
    city               VARCHAR(60) NOT NULL,
    state              CHAR(2)     NOT NULL
);
CREATE INDEX ix_customers_unique_id ON clean.customers (customer_unique_id);
CREATE INDEX ix_customers_state     ON clean.customers (state);

CREATE TABLE clean.sellers (
    seller_id       CHAR(32)    PRIMARY KEY,
    zip_code_prefix CHAR(5)     NOT NULL,
    city            VARCHAR(60) NOT NULL,
    state           CHAR(2)     NOT NULL
);
CREATE INDEX ix_sellers_state ON clean.sellers (state);

CREATE TABLE clean.products (
    product_id                 CHAR(32)    PRIMARY KEY,
    product_category_name      VARCHAR(60) NOT NULL
        REFERENCES clean.category_translation (product_category_name),
    product_name_length        SMALLINT,   -- fixed typo: "lenght" in source
    product_description_length INTEGER,
    product_photos_qty         SMALLINT,
    product_weight_g           INTEGER CHECK (product_weight_g > 0),
    product_length_cm          SMALLINT,
    product_height_cm          SMALLINT,
    product_width_cm           SMALLINT
);
CREATE INDEX ix_products_category ON clean.products (product_category_name);

CREATE TABLE clean.orders (
    order_id                      CHAR(32)    PRIMARY KEY,
    customer_id                   CHAR(32)    NOT NULL REFERENCES clean.customers (customer_id),
    order_status                  VARCHAR(20) NOT NULL,
    order_purchase_timestamp      TIMESTAMP   NOT NULL,
    order_approved_at             TIMESTAMP,
    order_delivered_carrier_date  TIMESTAMP,
    order_delivered_customer_date TIMESTAMP,
    order_estimated_delivery_date TIMESTAMP   NOT NULL,
    CONSTRAINT ck_orders_delivered_after_purchase
        CHECK (order_delivered_customer_date >= order_purchase_timestamp),
    CONSTRAINT ck_orders_carrier_after_purchase
        CHECK (order_delivered_carrier_date >= order_purchase_timestamp)
);
CREATE INDEX ix_orders_customer ON clean.orders (customer_id);
CREATE INDEX ix_orders_purchase ON clean.orders (order_purchase_timestamp);
CREATE INDEX ix_orders_status   ON clean.orders (order_status);

CREATE TABLE clean.order_items (
    order_id            CHAR(32)      NOT NULL REFERENCES clean.orders (order_id),
    order_item_id       SMALLINT      NOT NULL,
    product_id          CHAR(32)      NOT NULL REFERENCES clean.products (product_id),
    seller_id           CHAR(32)      NOT NULL REFERENCES clean.sellers (seller_id),
    shipping_limit_date TIMESTAMP     NOT NULL,
    price               NUMERIC(10,2) NOT NULL CHECK (price > 0),
    freight_value       NUMERIC(10,2) NOT NULL CHECK (freight_value >= 0),
    PRIMARY KEY (order_id, order_item_id)
);
CREATE INDEX ix_items_product ON clean.order_items (product_id);
CREATE INDEX ix_items_seller  ON clean.order_items (seller_id);

CREATE TABLE clean.order_payments (
    order_id             CHAR(32)      NOT NULL REFERENCES clean.orders (order_id),
    payment_sequential   SMALLINT      NOT NULL,
    payment_type         VARCHAR(20)   NOT NULL,
    payment_installments SMALLINT      NOT NULL CHECK (payment_installments >= 1),
    payment_value        NUMERIC(10,2) NOT NULL CHECK (payment_value >= 0),
    PRIMARY KEY (order_id, payment_sequential)
);

CREATE TABLE clean.order_reviews (
    review_id               CHAR(32)  NOT NULL,
    order_id                CHAR(32)  NOT NULL REFERENCES clean.orders (order_id),
    review_score            SMALLINT  NOT NULL CHECK (review_score BETWEEN 1 AND 5),
    review_comment_title    TEXT,
    review_comment_message  TEXT,
    review_creation_date    TIMESTAMP NOT NULL,
    review_answer_timestamp TIMESTAMP,
    PRIMARY KEY (review_id, order_id)   -- review_id alone repeats (see D06)
);
CREATE INDEX ix_reviews_order ON clean.order_reviews (order_id);
