-- 1. Create Database and Schema
CREATE DATABASE IF NOT EXISTS RIDECO;
CREATE SCHEMA IF NOT EXISTS RIDECO.OPS;
USE DATABASE RIDECO;
USE SCHEMA OPS;

-- 2. Create an internal stage 
CREATE OR REPLACE STAGE rideco_stage;

-- SILVER: DRIVERS 
CREATE OR REPLACE TABLE DRIVERS_SILVER (
    driver_id         VARCHAR,
    first_name        VARCHAR,
    last_name         VARCHAR,
    city              VARCHAR,
    vehicle_type      VARCHAR,
    vehicle_year      INTEGER,
    license_plate     VARCHAR,
    rating            FLOAT,
    total_trips       INTEGER,
    join_date         DATE,
    is_active         BOOLEAN,
    acceptance_rate   FLOAT,
    cancellation_rate FLOAT,
    years_on_platform FLOAT,
    performance_tier  VARCHAR
);

COPY INTO DRIVERS_SILVER
FROM (
    SELECT 
        $1, $2, $3, $4, $5, $6, $7, $8, $9, $10, $11, $12, $13,
        DATEDIFF(DAY, $10, CURRENT_DATE)::FLOAT / 365.25 AS years_on_platform,
        CASE 
            WHEN $8 >= 4.7 THEN 'Gold'
            WHEN $8 >= 4.4 THEN 'Silver'
            ELSE 'Bronze'
        END AS performance_tier
    FROM @rideco_stage/drivers.csv
)
FILE_FORMAT = (TYPE = CSV SKIP_HEADER = 1 FIELD_OPTIONALLY_ENCLOSED_BY = '"')
ON_ERROR = CONTINUE;


-- SILVER: TRIPS (adds derived columns + filters out 'In Progress')
CREATE OR REPLACE TABLE TRIPS_SILVER (
    trip_id             VARCHAR,
    driver_id           VARCHAR,
    rider_id            VARCHAR,
    pickup_city         VARCHAR,
    pickup_lat          FLOAT,
    pickup_lon          FLOAT,
    dropoff_lat         FLOAT,
    dropoff_lon         FLOAT,
    trip_start_time     TIMESTAMP,
    trip_duration_min   INTEGER,
    distance_km         FLOAT,
    vehicle_type        VARCHAR,
    status              VARCHAR,
    base_fare           FLOAT,
    surge_multiplier    FLOAT,
    total_fare          FLOAT,
    tip_amount          FLOAT,
    driver_rating       FLOAT,
    rider_rating        FLOAT,
    payment_method      VARCHAR,
    is_surge            BOOLEAN,
    trip_date           DATE,
    trip_hour           INTEGER,
    trip_day_of_week    INTEGER,
    driver_earnings     FLOAT
);

COPY INTO TRIPS_SILVER
FROM (
    SELECT 
        $1, $2, $3, $4, $5, $6, $7, $8, 
        TRY_TO_TIMESTAMP($9) AS trip_start_time,
        $10, $11, $12, $13, $14, $15, $16, $17, $18, $19, $20, $21,
        DATE(TRY_TO_TIMESTAMP($9)) AS trip_date,
        HOUR(TRY_TO_TIMESTAMP($9)) AS trip_hour,
        DAYOFWEEKISO(TRY_TO_TIMESTAMP($9)) AS trip_day_of_week,
        $16 * 0.75 AS driver_earnings
    FROM @rideco_stage/trips.csv
)
FILE_FORMAT = (TYPE = CSV SKIP_HEADER = 1 FIELD_OPTIONALLY_ENCLOSED_BY = '"')
WHERE $13 != 'In Progress'      -- filter as required in Task 3.1
ON_ERROR = CONTINUE;


-- SILVER: RATINGS (enriched with pickup_city and vehicle_type via join)
CREATE OR REPLACE TABLE RATINGS_SILVER (
    rating_id            VARCHAR,
    trip_id              VARCHAR,
    driver_id            VARCHAR,
    rider_id             VARCHAR,
    rating_by            VARCHAR,
    rating_value         FLOAT,
    review_text          VARCHAR,
    cleanliness_score    INTEGER,
    punctuality_score    INTEGER,
    communication_score  INTEGER,
    rating_timestamp     TIMESTAMP,
    pickup_city          VARCHAR,
    vehicle_type         VARCHAR
);

-- First load raw ratings
CREATE TEMP TABLE TEMP_RATINGS AS
SELECT * FROM @rideco_stage/ratings.csv
(FILE_FORMAT => ' (TYPE = CSV SKIP_HEADER = 1 FIELD_OPTIONALLY_ENCLOSED_BY = ''"'') ');

INSERT INTO RATINGS_SILVER
SELECT 
    r.$1, r.$2, r.$3, r.$4, r.$5, r.$6, r.$7, r.$8, r.$9, r.$10, r.$11,
    t.pickup_city,
    t.vehicle_type
FROM TEMP_RATINGS r
LEFT JOIN TRIPS_SILVER t ON r.$2 = t.trip_id;   -- join on trip_id


-- SILVER: PRICING (direct copy)
CREATE OR REPLACE TABLE PRICING_SILVER (
    pricing_id        VARCHAR,
    vehicle_type      VARCHAR,
    city              VARCHAR,
    base_fare         FLOAT,
    per_km_rate       FLOAT,
    per_minute_rate   FLOAT,
    surge_multiplier  FLOAT,
    minimum_fare      FLOAT,
    cancellation_fee  FLOAT,
    effective_from    DATE,
    effective_to      DATE
);

COPY INTO PRICING_SILVER
FROM @rideco_stage/pricing.csv
FILE_FORMAT = (TYPE = CSV SKIP_HEADER = 1 FIELD_OPTIONALLY_ENCLOSED_BY = '"')
ON_ERROR = CONTINUE;

-- GOLD: DRIVER_KPIS (one row per driver per month)
CREATE OR REPLACE TABLE DRIVER_KPIS (
    driver_id                 VARCHAR,
    performance_tier          VARCHAR,
    city                      VARCHAR,
    year                      INTEGER,
    month                     INTEGER,
    total_trips               INTEGER,
    completed_trips           INTEGER,
    cancellation_rate         FLOAT,
    avg_fare                  FLOAT,
    total_earnings            FLOAT,
    avg_driver_rating         FLOAT,
    avg_cleanliness_score     FLOAT,
    avg_punctuality_score     FLOAT,
    avg_communication_score   FLOAT
);

INSERT INTO DRIVER_KPIS
SELECT 
    d.driver_id,
    d.performance_tier,
    d.city,
    YEAR(t.trip_start_time) AS year,
    MONTH(t.trip_start_time) AS month,
    COUNT(*) AS total_trips,
    SUM(CASE WHEN t.status = 'Completed' THEN 1 ELSE 0 END) AS completed_trips,
    AVG(CASE WHEN t.status != 'Completed' THEN 1.0 ELSE 0.0 END) AS cancellation_rate,
    AVG(t.total_fare) AS avg_fare,
    SUM(t.driver_earnings) AS total_earnings,
    AVG(t.driver_rating) AS avg_driver_rating,
    AVG(r.cleanliness_score) AS avg_cleanliness_score,
    AVG(r.punctuality_score) AS avg_punctuality_score,
    AVG(r.communication_score) AS avg_communication_score
FROM TRIPS_SILVER t
JOIN DRIVERS_SILVER d ON t.driver_id = d.driver_id
LEFT JOIN RATINGS_SILVER r ON t.trip_id = r.trip_id AND r.rating_by = 'rider'
GROUP BY d.driver_id, d.performance_tier, d.city, YEAR(t.trip_start_time), MONTH(t.trip_start_time);


-- GOLD: CITY_REVENUE (one row per city per day)
CREATE OR REPLACE TABLE CITY_REVENUE (
    city                     VARCHAR,
    date                     DATE,
    total_trips              INTEGER,
    completed_trips          INTEGER,
    surge_trips              INTEGER,
    total_revenue            FLOAT,
    surge_revenue            FLOAT,
    avg_fare                 FLOAT,
    avg_trip_duration_min    FLOAT,
    avg_distance_km          FLOAT,
    avg_surge_multiplier     FLOAT
);

INSERT INTO CITY_REVENUE
SELECT 
    pickup_city AS city,
    trip_date AS date,
    COUNT(*) AS total_trips,
    SUM(CASE WHEN status = 'Completed' THEN 1 ELSE 0 END) AS completed_trips,
    SUM(CASE WHEN is_surge = TRUE THEN 1 ELSE 0 END) AS surge_trips,
    SUM(total_fare) AS total_revenue,
    SUM(CASE WHEN is_surge = TRUE THEN total_fare ELSE 0 END) AS surge_revenue,
    AVG(total_fare) AS avg_fare,
    AVG(trip_duration_min) AS avg_trip_duration_min,
    AVG(distance_km) AS avg_distance_km,
    AVG(surge_multiplier) AS avg_surge_multiplier
FROM TRIPS_SILVER
GROUP BY pickup_city, trip_date;


-- GOLD: PRICING_EFFECTIVENESS
CREATE OR REPLACE TABLE PRICING_EFFECTIVENESS (
    vehicle_type                VARCHAR,
    city                        VARCHAR,
    trips_with_surge            INTEGER,
    trips_without_surge         INTEGER,
    avg_fare_surge              FLOAT,
    avg_fare_no_surge           FLOAT,
    revenue_uplift_pct          FLOAT,
    avg_driver_rating_during_surge   FLOAT,
    avg_driver_rating_no_surge       FLOAT
);

INSERT INTO PRICING_EFFECTIVENESS
SELECT 
    vehicle_type,
    pickup_city AS city,
    SUM(CASE WHEN is_surge = TRUE THEN 1 ELSE 0 END) AS trips_with_surge,
    SUM(CASE WHEN is_surge = FALSE THEN 1 ELSE 0 END) AS trips_without_surge,
    AVG(CASE WHEN is_surge = TRUE THEN total_fare ELSE NULL END) AS avg_fare_surge,
    AVG(CASE WHEN is_surge = FALSE THEN total_fare ELSE NULL END) AS avg_fare_no_surge,
    (AVG(CASE WHEN is_surge = TRUE THEN total_fare ELSE NULL END) / 
     NULLIF(AVG(CASE WHEN is_surge = FALSE THEN total_fare ELSE NULL END), 0) - 1) * 100 AS revenue_uplift_pct,
    AVG(CASE WHEN is_surge = TRUE THEN driver_rating ELSE NULL END) AS avg_driver_rating_during_surge,
    AVG(CASE WHEN is_surge = FALSE THEN driver_rating ELSE NULL END) AS avg_driver_rating_no_surge
FROM TRIPS_SILVER
GROUP BY vehicle_type, pickup_city;

-- Create masking policies
CREATE OR REPLACE MASKING POLICY first_name_mask AS (val STRING) 
RETURNS STRING -> '***';

CREATE OR REPLACE MASKING POLICY last_name_mask AS (val STRING) 
RETURNS STRING -> '***';

CREATE OR REPLACE MASKING POLICY license_plate_mask AS (val STRING) 
RETURNS STRING -> '***';

-- Apply them to DRIVERS_SILVER
ALTER TABLE DRIVERS_SILVER MODIFY COLUMN first_name 
    SET MASKING POLICY first_name_mask;

ALTER TABLE DRIVERS_SILVER MODIFY COLUMN last_name 
    SET MASKING POLICY last_name_mask;

ALTER TABLE DRIVERS_SILVER MODIFY COLUMN license_plate 
    SET MASKING POLICY license_plate_mask;

    -- a) Pareto / Lorenz concentration of revenue (80/20 analysis)
WITH driver_earnings AS (
    SELECT 
        driver_id,
        SUM(driver_earnings) AS total_earnings
    FROM TRIPS_SILVER
    GROUP BY driver_id
),
cumulative AS (
    SELECT 
        driver_id,
        total_earnings,
        SUM(total_earnings) OVER (ORDER BY total_earnings DESC) AS cumulative_earnings,
        SUM(total_earnings) OVER () AS grand_total,
        (SUM(total_earnings) OVER (ORDER BY total_earnings DESC) / 
         SUM(total_earnings) OVER ()) * 100 AS cumulative_pct
    FROM driver_earnings
)
SELECT 
    COUNT(*) AS drivers_needed_for_80pct,
    ROUND(MAX(cumulative_pct), 2) AS pct_revenue_covered
FROM cumulative
WHERE cumulative_pct <= 80;


-- b) Time Travel demo
-- 1. Insert a bad row
INSERT INTO CITY_REVENUE (city, date, total_revenue)
VALUES ('TestCity', CURRENT_DATE(), 999999999);

-- 2. Query 5 minutes ago (before the bad row)
SELECT * FROM CITY_REVENUE
AT (OFFSET => -300)   -- 300 seconds = 5 minutes ago
WHERE city = 'TestCity';

-- You should see ZERO rows → proves Time Travel works!


-- c) Create Secure Data Share for CITY_REVENUE
CREATE OR REPLACE SHARE rideco_city_share;

GRANT USAGE ON DATABASE RIDECO TO SHARE rideco_city_share;
GRANT USAGE ON SCHEMA RIDECO.OPS TO SHARE rideco_city_share;
GRANT SELECT ON TABLE RIDECO.OPS.CITY_REVENUE TO SHARE rideco_city_share;

-- (Optional) Add comment for your submission
ALTER SHARE rideco_city_share SET COMMENT = 'Secure share of CITY_REVENUE table for Task 6';