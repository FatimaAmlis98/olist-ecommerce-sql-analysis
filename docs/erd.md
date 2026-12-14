# Entity-relationship diagram

The `clean` schema. GitHub renders this Mermaid diagram automatically.

```mermaid
erDiagram
    CUSTOMERS ||--o{ ORDERS : "places (1 customer_id per order)"
    ORDERS ||--|{ ORDER_ITEMS : contains
    ORDERS ||--o{ ORDER_PAYMENTS : "paid by"
    ORDERS ||--o{ ORDER_REVIEWS : "reviewed in"
    PRODUCTS ||--o{ ORDER_ITEMS : "sold as"
    SELLERS ||--o{ ORDER_ITEMS : fulfils
    CATEGORY_TRANSLATION ||--o{ PRODUCTS : classifies
    GEOLOCATION |o..o{ CUSTOMERS : "zip lookup (soft, no FK)"
    GEOLOCATION |o..o{ SELLERS : "zip lookup (soft, no FK)"

    CUSTOMERS {
        char32 customer_id PK
        char32 customer_unique_id "the real person"
        char5 zip_code_prefix
        varchar city
        char2 state
    }
    ORDERS {
        char32 order_id PK
        char32 customer_id FK
        varchar order_status
        timestamp order_purchase_timestamp
        timestamp order_approved_at
        timestamp order_delivered_carrier_date
        timestamp order_delivered_customer_date
        timestamp order_estimated_delivery_date
    }
    ORDER_ITEMS {
        char32 order_id PK,FK
        smallint order_item_id PK
        char32 product_id FK
        char32 seller_id FK
        timestamp shipping_limit_date
        numeric price
        numeric freight_value
    }
    ORDER_PAYMENTS {
        char32 order_id PK,FK
        smallint payment_sequential PK
        varchar payment_type
        smallint payment_installments
        numeric payment_value
    }
    ORDER_REVIEWS {
        char32 review_id PK
        char32 order_id PK,FK
        smallint review_score "1 to 5"
        text review_comment_title
        text review_comment_message
        timestamp review_creation_date
        timestamp review_answer_timestamp
    }
    PRODUCTS {
        char32 product_id PK
        varchar product_category_name FK
        smallint product_name_length
        int product_description_length
        smallint product_photos_qty
        int product_weight_g
        smallint product_length_cm
        smallint product_height_cm
        smallint product_width_cm
    }
    SELLERS {
        char32 seller_id PK
        char5 zip_code_prefix
        varchar city
        char2 state
    }
    CATEGORY_TRANSLATION {
        varchar product_category_name PK
        varchar product_category_name_english
    }
    GEOLOCATION {
        char5 zip_code_prefix PK
        numeric lat
        numeric lng
        varchar city
        char2 state
        int n_points
    }
```

## Grain of each table

| Table | One row per | Key |
|---|---|---|
| customers | customer **per order** | `customer_id` |
| orders | order | `order_id` |
| order_items | item line in an order | `(order_id, order_item_id)` |
| order_payments | payment in an order (vouchers can split a payment) | `(order_id, payment_sequential)` |
| order_reviews | review of an order | `(review_id, order_id)` |
| products | product | `product_id` |
| sellers | seller | `seller_id` |
| category_translation | Portuguese category | `product_category_name` |
| geolocation | zip prefix (aggregated) | `zip_code_prefix` |

Geolocation is linked by zip only, without a foreign key, because 279 customer zips and 8 seller zips have no GPS point (dq check O08).
