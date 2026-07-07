{
  "cells": [
    {
      "id": "704a6ce1-9cdb-40d3-a6ae-7ae22e2317f5",
      "cell_type": "code",
      "metadata": {
        "resultVariableName": "dataframe_8",
        "language": "sql"
      },
      "source": "%%sql -r dataframe_8\nUSE DATABASE MYDB;\nUSE SCHEMA MY_SCHEMA;",
      "outputs": [],
      "execution_count": null
    },
    {
      "id": "eb8fed08-b0d5-4299-9017-12f95d3ee4e1",
      "cell_type": "code",
      "metadata": {
        "resultVariableName": "dataframe_7",
        "language": "sql"
      },
      "source": "%%sql -r dataframe_7\nLIST @MYDB.MY_SCHEMA.SAI;",
      "outputs": [],
      "execution_count": null
    },
    {
      "id": "03c411e7-07ad-433e-829d-f58537819cf1",
      "cell_type": "code",
      "metadata": {
        "resultVariableName": "dataframe_9",
        "language": "sql"
      },
      "source": "%%sql -r dataframe_9\nCREATE OR REPLACE FILE FORMAT my_csv_format\nTYPE = 'CSV'\nFIELD_OPTIONALLY_ENCLOSED_BY = '\"'\nSKIP_HEADER = 1;",
      "outputs": [],
      "execution_count": null
    },
    {
      "id": "6ab92b6b-eb9d-4fef-9883-2fa414215b3d",
      "cell_type": "code",
      "metadata": {
        "resultVariableName": "dataframe_10",
        "language": "sql"
      },
      "source": "%%sql -r dataframe_10\nCREATE OR REPLACE TABLE city_revenue (\n    city STRING,\n    trip_date DATE,\n    total_trips NUMBER,\n    completed_trips NUMBER,\n    total_revenue FLOAT,\n    avg_distance_km FLOAT,\n    avg_trip_duration_min FLOAT,\n    avg_surge_multiplier FLOAT,\n    surge_revenue FLOAT\n);",
      "outputs": [],
      "execution_count": null
    },
    {
      "id": "c5ade91f-e5ac-4728-aeb0-c20052ca9a75",
      "cell_type": "code",
      "metadata": {
        "resultVariableName": "dataframe_11",
        "language": "sql"
      },
      "source": "%%sql -r dataframe_11\nCREATE OR REPLACE TABLE driver_kpis (\n    driver_id STRING,\n    performance_tier STRING,\n    city STRING,\n    year NUMBER,\n    month NUMBER,\n    total_trips NUMBER,\n    completed_trips NUMBER,\n    avg_fare FLOAT,\n    total_earnings FLOAT,\n    avg_driver_rating FLOAT,\n    avg_cleanliness_score FLOAT,\n    avg_punctuality_score FLOAT,\n    avg_communication_score FLOAT\n);",
      "outputs": [],
      "execution_count": null
    },
    {
      "id": "ec99aa96-18b0-441a-9ce6-3f90db5c167c",
      "cell_type": "code",
      "metadata": {
        "resultVariableName": "dataframe_14",
        "language": "sql"
      },
      "source": "%%sql -r dataframe_14\nCREATE OR REPLACE TABLE pricing_effectiveness (\n    vehicle_type STRING,\n    pickup_city STRING,\n    trips_with_surge NUMBER,\n    trips_without_surge NUMBER,\n    avg_fare_surge FLOAT,\n    avg_fare_no_surge FLOAT,\n    avg_driver_rating_during_surge FLOAT,\n    avg_driver_rating_no_surge FLOAT\n);",
      "outputs": [],
      "execution_count": null
    },
    {
      "id": "25f10484-c55e-4416-a940-f1216069eb9f",
      "cell_type": "code",
      "metadata": {
        "resultVariableName": "dataframe_13",
        "language": "sql"
      },
      "source": "%%sql -r dataframe_13\nCOPY INTO city_revenue\nFROM @MYDB.MY_SCHEMA.SAI/city_revenue.csv\nFILE_FORMAT = my_csv_format;",
      "outputs": [],
      "execution_count": null
    },
    {
      "id": "055f1e5c-7311-415c-ae78-417d039e4ebd",
      "cell_type": "code",
      "metadata": {
        "resultVariableName": "dataframe_15",
        "language": "sql"
      },
      "source": "%%sql -r dataframe_15\nCOPY INTO driver_kpis\nFROM @MYDB.MY_SCHEMA.SAI/driver_kpi.csv\nFILE_FORMAT = my_csv_format;",
      "outputs": [],
      "execution_count": null
    },
    {
      "id": "e9981230-dd4e-427e-8d8b-b0222d806bc7",
      "cell_type": "code",
      "metadata": {
        "resultVariableName": "dataframe_16",
        "language": "sql"
      },
      "source": "%%sql -r dataframe_16\nCOPY INTO pricing_effectiveness\nFROM @MYDB.MY_SCHEMA.SAI/pricing_effectiveness.csv\nFILE_FORMAT = my_csv_format;",
      "outputs": [],
      "execution_count": null
    },
    {
      "id": "d8a359a4-f8dd-44ea-ad1e-d30d3bb6af4c",
      "cell_type": "code",
      "metadata": {
        "resultVariableName": "dataframe_17",
        "language": "sql"
      },
      "source": "%%sql -r dataframe_17\nSELECT * FROM city_revenue LIMIT 5;",
      "outputs": [],
      "execution_count": null
    },
    {
      "id": "119cf6b9-1972-4321-80fb-ea24adc53abd",
      "cell_type": "code",
      "metadata": {
        "resultVariableName": "dataframe_18",
        "language": "sql"
      },
      "source": "%%sql -r dataframe_18\n SELECT * FROM pricing_effectiveness LIMIT 5;",
      "outputs": [],
      "execution_count": null
    },
    {
      "id": "0b412284-43df-4415-8b20-a8aff028e21b",
      "cell_type": "code",
      "metadata": {
        "resultVariableName": "dataframe_3",
        "language": "sql"
      },
      "source": "%%sql -r dataframe_3\nCREATE OR REPLACE TABLE city_market_monthly AS\nSELECT\n    c.city,\n    DATE_TRUNC('month', c.trip_date) AS month,\n\n    SUM(c.total_revenue) AS total_monthly_revenue,\n    SUM(c.total_trips) AS total_trips,\n    AVG(c.total_trips) AS avg_daily_trips,\n\n    MAX(c.avg_surge_multiplier) AS peak_surge_multiplier,\n\n    SUM(c.surge_revenue) / NULLIF(SUM(c.total_revenue), 0) AS surge_revenue_share,\n\n    COUNT(DISTINCT CASE \n        WHEN d.completed_trips > 0 THEN d.city || d.year || d.month \n    END) AS active_drivers,\n\n    AVG(d.avg_driver_rating) AS avg_driver_rating\n\nFROM city_revenue c\nLEFT JOIN driver_kpis d\n    ON c.city = d.city\n    AND DATE_TRUNC('month', c.trip_date) = DATE_FROM_PARTS(d.year, d.month, 1)\n\nGROUP BY c.city, DATE_TRUNC('month', c.trip_date);",
      "outputs": [],
      "execution_count": null
    },
    {
      "id": "1293dc91-159c-4a6a-9578-c94dbc22e85b",
      "cell_type": "code",
      "metadata": {
        "resultVariableName": "dataframe_21",
        "language": "sql"
      },
      "source": "%%sql -r dataframe_21\nSELECT * FROM city_market_monthly ORDER BY city, month;",
      "outputs": [],
      "execution_count": null
    },
    {
      "id": "8ded2f22-9dee-4c20-b3ef-f4350fa1dd58",
      "cell_type": "markdown",
      "metadata": {
        "codeCollapsed": true
      },
      "source": "Task 5.2"
    },
    {
      "id": "9a46f1a1-08e8-4aea-b76a-30e304940528",
      "cell_type": "code",
      "metadata": {
        "resultVariableName": "dataframe_20",
        "language": "sql"
      },
      "source": "%%sql -r dataframe_20\nSELECT\n    city,\n    DATE_TRUNC('month', trip_date) AS month,\n    SUM(total_trips) AS total_trips\nFROM city_revenue\nGROUP BY city, DATE_TRUNC('month', trip_date)\nORDER BY city, month;",
      "outputs": [],
      "execution_count": null
    },
    {
      "id": "4e0d502b-0e52-4445-86d7-fa86286b8f03",
      "cell_type": "code",
      "metadata": {
        "resultVariableName": "dataframe_4",
        "language": "sql"
      },
      "source": "%%sql -r dataframe_4\nWITH city_trends AS (\n    SELECT\n        city,\n        DATE_TRUNC('month', trip_date) AS month,\n        AVG(total_trips) AS average_rider_frequency \n    FROM city_revenue\n    GROUP BY city, DATE_TRUNC('month', trip_date)\n),\n\nlagged AS (\n    SELECT *,\n        LAG(average_rider_frequency, 1) OVER (PARTITION BY city ORDER BY month) AS prev1_average_rider_frequency,\n        LAG(average_rider_frequency, 2) OVER (PARTITION BY city ORDER BY month) AS prev2_average_rider_frequency\n    FROM city_trends\n)\n\nSELECT *\nFROM lagged\nWHERE average_rider_frequency < prev1_average_rider_frequency\n  AND prev1_average_rider_frequency < prev2_average_rider_frequency;",
      "outputs": [],
      "execution_count": null
    }
  ],
  "metadata": {},
  "nbformat": 4,
  "nbformat_minor": 5
}