-------------------------------------------------------------------------------
-- STEP 1: Star Schema
-------------------------------------------------------------------------------
USE DATABASE LA_DB;
USE SCHEMA LA_SCHEMA;


-- Dimension table with SCD2 for historization
CREATE OR REPLACE TABLE dim_customer (
    customer_id INT,
    customer_name STRING,
    region STRING,
    effective_date DATE,
    end_date DATE,
    is_current BOOLEAN
);

-- Fact table for orders
CREATE OR REPLACE TABLE fact_orders (
    order_id INT,
    customer_id INT,
    order_amount NUMBER,
    order_date DATE
);

-- Load Dimension (Alice moves London → Paris)
INSERT INTO dim_customer VALUES
(1, 'Alice', 'London', '2021-01-01', '2023-05-15', FALSE),
(1, 'Alice', 'Paris',  '2023-05-16', NULL, TRUE),
(2, 'Bob',   'New York','2021-01-01', NULL, TRUE);

-- Load Facts
INSERT INTO fact_orders VALUES
(101, 1, 500, '2022-03-10'),
(102, 1, 300, '2023-06-05'),
(103, 2, 700, '2022-09-15');

-- Example BI Query
SELECT d.region, SUM(f.order_amount) AS total_sales
FROM fact_orders f
JOIN dim_customer d ON f.customer_id = d.customer_id
WHERE d.is_current = TRUE
GROUP BY d.region;

-------------------------------------------------------------------------------
-- STEP 1: HUBS
-------------------------------------------------------------------------------

-- Hub for Customers
CREATE OR REPLACE TABLE hub_customer (
    customer_hk STRING,
    customer_id INT,
    ldts TIMESTAMP,
    rsrc STRING
);

-- Hub for Orders
CREATE OR REPLACE TABLE hub_order (
    order_hk STRING,
    order_id INT,
    ldts TIMESTAMP,
    rsrc STRING
);

-------------------------------------------------------------------------------
-- STEP 2: SATELLITES
-------------------------------------------------------------------------------

-- Satellite for Customer Attributes
CREATE OR REPLACE TABLE sat_customer_details (
    customer_hk STRING,
    customer_name STRING,
    region STRING,
    hash_diff STRING,
    ldts TIMESTAMP,
    rsrc STRING
);

-------------------------------------------------------------------------------
-- STEP 3: LINK
-------------------------------------------------------------------------------

-- Link between Customers and Orders
CREATE OR REPLACE TABLE link_customer_order (
    link_hk STRING,
    customer_hk STRING,
    order_hk STRING,
    ldts TIMESTAMP,
    rsrc STRING
);

-------------------------------------------------------------------------------
-- STEP 4: LOAD HUBS
-------------------------------------------------------------------------------

-- Load Customers
INSERT INTO hub_customer
SELECT MD5(TO_VARCHAR(customer_id)) AS customer_hk,
       customer_id,
       CURRENT_TIMESTAMP,
       'CRM'
FROM (SELECT 1 AS customer_id UNION ALL SELECT 2);

-- Load Orders
INSERT INTO hub_order
SELECT MD5(TO_VARCHAR(order_id)) AS order_hk,
       order_id,
       CURRENT_TIMESTAMP,
       'CRM'
FROM (SELECT 101 AS order_id UNION ALL
      SELECT 102 UNION ALL
      SELECT 103);

-------------------------------------------------------------------------------
-- STEP 5: LOAD SATELLITE (with historization and HASH_DIFF)
-------------------------------------------------------------------------------

INSERT INTO sat_customer_details
SELECT 
   MD5(TO_VARCHAR(customer_id)) AS customer_hk,
   customer_name,
   region,
   MD5(UPPER(TRIM(customer_name || '|' || region))) AS hash_diff,
   ldts,
   rsrc
FROM (
    SELECT 1 AS customer_id, 'Alice' AS customer_name, 'London' AS region,
           '2021-01-01 10:00:00'::timestamp AS ldts, 'CRM' AS rsrc
    UNION ALL
    SELECT 1, 'Alice', 'Paris',
           '2023-05-16 09:30:00'::timestamp, 'CRM'
    UNION ALL
    SELECT 2, 'Bob', 'New York',
           '2021-01-01 11:00:00'::timestamp, 'CRM'
);

-------------------------------------------------------------------------------
-- STEP 6: LOAD LINK (use Hub Hash Keys to create Link_HK)
-------------------------------------------------------------------------------

-- Alice → Orders 101, 102
INSERT INTO link_customer_order
SELECT 
   MD5(c.customer_hk || '|' || o.order_hk) AS link_hk,
   c.customer_hk,
   o.order_hk,
   CURRENT_TIMESTAMP,
   'CRM'
FROM (SELECT * FROM hub_customer WHERE customer_id = 1) c
JOIN (SELECT * FROM hub_order WHERE order_id IN (101,102)) o ON TRUE

UNION ALL

-- Bob → Order 103
SELECT 
   MD5(c.customer_hk || '|' || o.order_hk) AS link_hk,
   c.customer_hk,
   o.order_hk,
   CURRENT_TIMESTAMP,
   'CRM'
FROM (SELECT * FROM hub_customer WHERE customer_id = 2) c
JOIN (SELECT * FROM hub_order WHERE order_id = 103) o ON TRUE;

-------------------------------------------------------------------------------
-- STEP 7: PIT TABLES (Current State Snapshot)
-------------------------------------------------------------------------------

-- PIT for Customer Attributes (latest Satellite row)
CREATE OR REPLACE TABLE pit_customer_details AS
SELECT customer_hk,
       customer_name,
       region,
       ldts AS snapshot_dts
FROM (
    SELECT s.*,
           ROW_NUMBER() OVER (PARTITION BY customer_hk ORDER BY ldts DESC) AS rn
    FROM sat_customer_details s
)
WHERE rn = 1;

-- PIT for Customer Orders (latest Link row)
CREATE OR REPLACE TABLE pit_customer_orders AS
SELECT customer_hk,
       order_hk,
       ldts AS snapshot_dts
FROM (
    SELECT l.*,
           ROW_NUMBER() OVER (PARTITION BY customer_hk, order_hk ORDER BY ldts DESC) AS rn
    FROM link_customer_order l
)
WHERE rn = 1;

-------------------------------------------------------------------------------
-- STEP 8: BUSINESS VAULT VIEW (Reporting-Friendly)
-------------------------------------------------------------------------------

CREATE OR REPLACE VIEW vw_customer_orders AS
SELECT d.customer_name, d.region, o.order_hk
FROM pit_customer_details d
JOIN pit_customer_orders o USING (customer_hk);

-- Query like BI / Star Schema
SELECT region, COUNT(order_hk) AS num_orders
FROM vw_customer_orders
GROUP BY region;
