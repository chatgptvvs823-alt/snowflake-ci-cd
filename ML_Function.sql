
-- ========================================================
-- 1. Generate synthetic training data
-- Three classes: not_interested, add_to_wishlist, purchase
-- ========================================================
CREATE OR REPLACE TABLE training_purchase_data AS
    SELECT
        CAST(UNIFORM(0, 4, RANDOM()) AS VARCHAR) AS user_interest_score,
        UNIFORM(0, 3, RANDOM()) AS user_rating,
        'not_interested' AS class
    FROM TABLE(GENERATOR(ROWCOUNT => 100))
    UNION ALL
    SELECT
        CAST(UNIFORM(4, 7, RANDOM()) AS VARCHAR),
        UNIFORM(3, 7, RANDOM()),
        'add_to_wishlist' AS class
    FROM TABLE(GENERATOR(ROWCOUNT => 100))
    UNION ALL
    SELECT
        CAST(UNIFORM(7, 10, RANDOM()) AS VARCHAR),
        UNIFORM(7, 10, RANDOM()),
        'purchase' AS class
    FROM TABLE(GENERATOR(ROWCOUNT => 100));

-- Peek training data
SELECT * FROM training_purchase_data ORDER BY RANDOM() LIMIT 5;

-- ========================================================
-- 2. Generate synthetic prediction (scoring) data
-- (no class column here, only features)
-- ========================================================
CREATE OR REPLACE TABLE prediction_purchase_data AS
    SELECT
        CAST(UNIFORM(0, 4, RANDOM()) AS VARCHAR) AS user_interest_score,
        UNIFORM(0, 3, RANDOM()) AS user_rating
    FROM TABLE(GENERATOR(ROWCOUNT => 50))
    UNION ALL
    SELECT
        CAST(UNIFORM(4, 7, RANDOM()) AS VARCHAR),
        UNIFORM(3, 7, RANDOM())
    FROM TABLE(GENERATOR(ROWCOUNT => 50))
    UNION ALL
    SELECT
        CAST(UNIFORM(7, 10, RANDOM()) AS VARCHAR),
        UNIFORM(7, 10, RANDOM())
    FROM TABLE(GENERATOR(ROWCOUNT => 50));

-- Peek prediction data
SELECT * FROM prediction_purchase_data ORDER BY RANDOM() LIMIT 5;

-- ========================================================
-- 3. Create view for multiclass training
-- ========================================================
CREATE OR REPLACE VIEW multiclass_classification_view AS
SELECT user_interest_score, user_rating, class
FROM training_purchase_data;

-- Inspect view
SELECT * FROM multiclass_classification_view ORDER BY RANDOM() LIMIT 5;

-- ========================================================
-- 4. Train the multiclass classification model
-- Creates schema-level model object "model_multi"
-- NOTE: Requires Snowflake ML functions feature
-- ========================================================
CREATE OR REPLACE SNOWFLAKE.ML.CLASSIFICATION model_multi(
    INPUT_DATA     => SYSTEM$REFERENCE('view', 'multiclass_classification_view'),
    TARGET_COLNAME => 'class'
);

-- ========================================================
-- 5. Diagnostic: inspect raw model output for one row
-- Helps identify JSON keys to extract
-- ========================================================
SELECT model_multi!PREDICT(INPUT_DATA => {*}) AS raw_output
FROM prediction_purchase_data
LIMIT 10;

-- ========================================================
-- 6. Score all prediction rows & parse outputs
-- Save results into a scored_predictions_class table
-- ========================================================
CREATE OR REPLACE TABLE scored_predictions_class AS
WITH preds AS (
  SELECT
    p.*,
    model_multi!PREDICT(INPUT_DATA => {*}) AS raw_multi
  FROM prediction_purchase_data p
)
SELECT
  p.*,
  raw_multi:class::STRING                             AS predicted_class,  -- top predicted class
  raw_multi:probability:not_interested::FLOAT         AS prob_not_interested,
  raw_multi:probability:add_to_wishlist::FLOAT        AS prob_add_to_wishlist,
  raw_multi:probability:purchase::FLOAT               AS prob_purchase
FROM preds p;


-- ========================================================
-- 7. Inspect final scored results
-- ========================================================
SELECT * FROM scored_predictions_class LIMIT 20;

-- ========================================================
-- 8. Optional: show models available in this schema
-- ========================================================
SHOW SNOWFLAKE.ML.CLASSIFICATION IN SCHEMA la_db.la_schema;



-- ========================================================
-- 9. Optional: check query history for ML-related commands
-- (useful for audit / debugging)
-- ========================================================
SELECT QUERY_ID,
       START_TIME,
       USER_NAME,
       ROLE_NAME,
       WAREHOUSE_NAME,
       QUERY_TEXT
FROM SNOWFLAKE.ACCOUNT_USAGE.QUERY_HISTORY
WHERE QUERY_TEXT ILIKE '%SNOWFLAKE.ML.%'
   OR QUERY_TEXT ILIKE '%!PREDICT%'
ORDER BY START_TIME DESC
LIMIT 50;
