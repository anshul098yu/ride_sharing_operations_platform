CREATE DATABASE RideCO;
USE RideCo;

USE ROLE ACCOUNTADMIN;

CREATE OR REPLACE STORAGE INTEGRATION azure_gold_int
  TYPE = EXTERNAL_STAGE
  STORAGE_PROVIDER = AZURE
  ENABLED = TRUE
  AZURE_TENANT_ID = '60e01583-2f8b-44ba-8005-2bfda4e7dc05'
  STORAGE_ALLOWED_LOCATIONS = ('azure://teamshinzo.blob.core.windows.net/gold');

DESC STORAGE INTEGRATION azure_gold_int;

CREATE OR REPLACE STAGE azure_gold_stage
  STORAGE_INTEGRATION = azure_gold_int
  URL = 'azure://teamshinzo.blob.core.windows.net/gold';

LIST @azure_gold_stage;

-- DRIVER_KPIS Table
CREATE OR REPLACE TABLE DRIVER_KPIS (
    driver_id STRING,
    performance_tier STRING,
    city STRING,
    year INTEGER,
    month INTEGER,
    total_trips INTEGER,
    completed_trips INTEGER,
    avg_fare FLOAT,
    total_earnings FLOAT,
    avg_driver_rating FLOAT,
    avg_cleanliness_score FLOAT,
    avg_punctuality_score FLOAT,
    avg_communication_score FLOAT
);

-- CITY_REVENUE Table
CREATE OR REPLACE TABLE city_revenue (
    city STRING,
    trip_date DATE,
    total_trips INTEGER,
    completed_trips INTEGER,
    total_revenue FLOAT,
    avg_distance_km FLOAT,
    avg_trip_duration_min FLOAT,
    avg_surge_multiplier FLOAT,
    surge_revenue FLOAT
);

-- Price_effectiveness TABLE
CREATE TABLE price_effectiveness (
    vehicle_type STRING,
    pickup_city STRING,
    trips_with_surge NUMBER,
    trips_without_surge NUMBER,
    avg_fare_surge FLOAT,
    avg_fare_no_surge FLOAT,
    avg_driver_rating_during_surge FLOAT,
    avg_driver_rating_no_surge FLOAT
);

-- 1. Create a CSV File Format
CREATE OR REPLACE FILE FORMAT rideco_csv_format
  TYPE = 'CSV'
  FIELD_DELIMITER = ','
  SKIP_HEADER = 1
  NULL_IF = ('NULL', 'null', '')
  EMPTY_FIELD_AS_NULL = TRUE;

-- 2. Load the data from the CSVs in your Azure Stage
COPY INTO DRIVER_KPIS
FROM @azure_gold_stage/driver_kpi.csv
FILE_FORMAT = (FORMAT_NAME = 'rideco_csv_format');

COPY INTO CITY_REVENUE
FROM @azure_gold_stage/city_revenue.csv
FILE_FORMAT = (FORMAT_NAME = 'rideco_csv_format');

COPY INTO PRICE_EFFECTIVENESS
FROM @azure_gold_stage/pricing_effectiveness.csv
FILE_FORMAT = (FORMAT_NAME = 'rideco_csv_format');

-- 4.2 a
WITH latest_day AS (
    SELECT MAX(trip_date) AS max_date
    FROM CITY_REVENUE
)
SELECT 
    c.city,
    SUM(c.total_trips) AS total_trips,
    SUM(c.completed_trips) AS completed_trips,
    
    -- Completion Rate
    SUM(c.completed_trips) * 1.0 / NULLIF(SUM(c.total_trips), 0) AS completion_rate,
    
    SUM(c.total_revenue) AS total_revenue,
    SUM(c.surge_revenue) AS surge_revenue,
    
    -- Surge Revenue %
    SUM(c.surge_revenue) * 100.0 / NULLIF(SUM(c.total_revenue), 0) AS surge_revenue_pct,
    
    AVG(c.total_revenue / NULLIF(c.total_trips, 0)) AS avg_fare,
    
    AVG(c.avg_trip_duration_min) AS avg_trip_duration_min

FROM CITY_REVENUE c
JOIN latest_day l
    ON c.trip_date = l.max_date

GROUP BY c.city
ORDER BY total_revenue DESC;

-- 4.2 b
WITH driver_metrics AS (
    SELECT 
        driver_id,
        performance_tier,
        city,
        year,
        month,
        total_trips,
        completed_trips,
        
        -- Cancellation Rate
        (total_trips - completed_trips) * 1.0 / NULLIF(total_trips, 0) AS cancellation_rate,
        
        avg_driver_rating
    FROM DRIVER_KPIS
),
latest_month AS (
    SELECT MAX(year * 100 + month) AS max_ym
    FROM DRIVER_KPIS
),
driver_tenure AS (
    SELECT 
        driver_id,
        MIN(year * 100 + month) AS first_active_month
    FROM DRIVER_KPIS
    GROUP BY driver_id
)
SELECT 
    dm.driver_id,
    dm.performance_tier,
    dm.city,
    dm.total_trips,
    dm.cancellation_rate,
    dm.avg_driver_rating
FROM driver_metrics dm
JOIN latest_month lm
    ON (dm.year * 100 + dm.month) = lm.max_ym
JOIN driver_tenure dt
    ON dm.driver_id = dt.driver_id

WHERE 
    (
        dm.cancellation_rate > 0.10
        OR dm.avg_driver_rating < 4.2
    )
    AND 
    -- More than 6 months active
    (lm.max_ym - dt.first_active_month) > 6

ORDER BY dm.cancellation_rate DESC;

--4.2 c
WITH weekly_revenue AS (
    SELECT 
        city,
        DATE_TRUNC('WEEK', trip_date) AS week_start_date,
        SUM(total_revenue) AS weekly_revenue
    FROM CITY_REVENUE
    GROUP BY city, DATE_TRUNC('WEEK', trip_date)
)
SELECT 
    city,
    week_start_date,
    weekly_revenue,
    
    -- Previous Week Revenue
    LAG(weekly_revenue) OVER (
        PARTITION BY city 
        ORDER BY week_start_date
    ) AS previous_week_revenue,
    
    -- Growth %
    (
        (weekly_revenue - LAG(weekly_revenue) OVER (
            PARTITION BY city ORDER BY week_start_date
        )) * 100.0
        / NULLIF(LAG(weekly_revenue) OVER (
            PARTITION BY city ORDER BY week_start_date
        ), 0)
    ) AS growth_rate_pct

FROM weekly_revenue
ORDER BY city, week_start_date;