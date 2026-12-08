-- Create the station table
CREATE TABLE station (
    station_id INTEGER PRIMARY KEY,
    station_code VARCHAR(20) NOT NULL UNIQUE,
    station_name VARCHAR(100) NOT NULL,
    city VARCHAR(100) NOT NULL,
    latitude NUMERIC(9,6) NOT NULL,
    longitude NUMERIC(9,6) NOT NULL,

    CONSTRAINT chk_latitude
        CHECK (latitude BETWEEN -90 AND 90),

    CONSTRAINT chk_longitude
        CHECK (longitude BETWEEN -180 AND 180)
);

-- Create the sensor type table
CREATE TABLE sensor_type (
    type_id INTEGER PRIMARY KEY,
    type_name VARCHAR(50) NOT NULL UNIQUE,
    unit VARCHAR(20) NOT NULL
);

-- Create the technician table
CREATE TABLE technician (
    technician_id INTEGER PRIMARY KEY,
    first_name VARCHAR(50) NOT NULL,
    last_name VARCHAR(50) NOT NULL,
    email VARCHAR(100) NOT NULL UNIQUE
);

-- Create the sensor table
CREATE TABLE sensor (
    sensor_id INTEGER PRIMARY KEY,
    station_id INTEGER NOT NULL,
    type_id INTEGER NOT NULL,
    installation_date DATE NOT NULL,
    upper_threshold NUMERIC(10,2) NOT NULL,

    FOREIGN KEY (station_id)
        REFERENCES station(station_id),

    FOREIGN KEY (type_id)
        REFERENCES sensor_type(type_id)
);

-- Create the measurement table
CREATE TABLE measurement (
    measurement_id INTEGER PRIMARY KEY,
    sensor_id INTEGER NOT NULL,
    measured_at TIMESTAMP NOT NULL,
    value NUMERIC(10,2),
    quality_status VARCHAR(10) NOT NULL,

    FOREIGN KEY (sensor_id)
        REFERENCES sensor(sensor_id),

    UNIQUE (sensor_id, measured_at),

    CONSTRAINT chk_quality_status
        CHECK (quality_status IN ('valid', 'invalid', 'missing')),

    CONSTRAINT chk_measurement_value
        CHECK (
            (quality_status = 'missing' AND value IS NULL)
            OR
            (quality_status IN ('valid', 'invalid') AND value IS NOT NULL)
        )
);

-- Create the alert table
CREATE TABLE alert (
    alert_id INTEGER PRIMARY KEY,
    measurement_id INTEGER NOT NULL UNIQUE,
    created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
    threshold_used NUMERIC(10,2) NOT NULL,

    FOREIGN KEY (measurement_id)
        REFERENCES measurement(measurement_id)
);

-- Create the maintenance table
CREATE TABLE maintenance (
    maintenance_id INTEGER PRIMARY KEY,
    sensor_id INTEGER NOT NULL,
    start_at TIMESTAMP NOT NULL,
    end_at TIMESTAMP,
    maintenance_type VARCHAR(50) NOT NULL,
    description TEXT,

    FOREIGN KEY (sensor_id)
        REFERENCES sensor(sensor_id),

    CONSTRAINT chk_maintenance_dates
        CHECK (end_at IS NULL OR end_at >= start_at)
);

-- Create the table linking maintenance and technicians
CREATE TABLE maintenance_technician (
    maintenance_id INTEGER,
    technician_id INTEGER,

    PRIMARY KEY (maintenance_id, technician_id),

    FOREIGN KEY (maintenance_id)
        REFERENCES maintenance(maintenance_id),

    FOREIGN KEY (technician_id)
        REFERENCES technician(technician_id)
);
-- Personal Business Rule (BR12)

-- Create a function to generate alerts
CREATE OR REPLACE FUNCTION trg_fn_alert()
RETURNS trigger
LANGUAGE plpgsql
AS $$
BEGIN
    IF EXISTS (
        SELECT 1
        FROM sensor
        WHERE sensor_id = NEW.sensor_id
        AND NEW.quality_status = 'valid'
        AND NEW.value > upper_threshold
    ) THEN
        INSERT INTO alert
            (alert_id, measurement_id, threshold_used)
        VALUES (
            NEW.measurement_id,
            NEW.measurement_id,
            (SELECT upper_threshold
             FROM sensor
             WHERE sensor_id = NEW.sensor_id)
        );
    END IF;

    RETURN NULL;
END;
$$;

-- Run the function after each new measurement
CREATE TRIGGER trg_alert
AFTER INSERT ON measurement
FOR EACH ROW
EXECUTE FUNCTION trg_fn_alert();

-- Part: Data import
-- Import CSV files from the data folder.

COPY station
FROM 'C:/KHERFI_LARBAOUI_ADB_Project/data/station.csv'
WITH (FORMAT CSV, HEADER TRUE, ENCODING 'UTF8');

COPY sensor_type
FROM 'C:/KHERFI_LARBAOUI_ADB_Project/data/sensor_type.csv'
WITH (FORMAT CSV, HEADER TRUE, ENCODING 'UTF8');

COPY technician
FROM 'C:/KHERFI_LARBAOUI_ADB_Project/data/technician.csv'
WITH (FORMAT CSV, HEADER TRUE, ENCODING 'UTF8');

COPY sensor
FROM 'C:/KHERFI_LARBAOUI_ADB_Project/data/sensor.csv'
WITH (FORMAT CSV, HEADER TRUE, ENCODING 'UTF8');

COPY maintenance
FROM 'C:/KHERFI_LARBAOUI_ADB_Project/data/maintenance.csv'
WITH (FORMAT CSV, HEADER TRUE, ENCODING 'UTF8');

COPY maintenance_technician
FROM 'C:/KHERFI_LARBAOUI_ADB_Project/data/maintenance_technician.csv'
WITH (FORMAT CSV, HEADER TRUE, ENCODING 'UTF8');

COPY measurement
FROM 'C:/KHERFI_LARBAOUI_ADB_Project/data/measurement.csv'
WITH (FORMAT CSV, HEADER TRUE, ENCODING 'UTF8');

-- Part: Queries and analysis
-- Q1:Which city has the highest average temperature during the observation period?

SELECT st.city, ROUND(AVG(m.value), 2) AS avg_temperature
FROM station st
JOIN sensor s ON st.station_id = s.station_id
JOIN measurement m ON s.sensor_id = m.sensor_id
JOIN sensor_type t ON s.type_id = t.type_id
WHERE t.type_name = 'Temperature'
AND m.quality_status = 'valid'
GROUP BY st.city
ORDER BY avg_temperature DESC;


-- Q2:Which sensors have more than 15 invalid or missing measurements?

SELECT s.sensor_id, st.city, t.type_name,
       COUNT(*) AS problematic_measurements
FROM sensor s
JOIN station st ON s.station_id = st.station_id
JOIN sensor_type t ON s.type_id = t.type_id
JOIN measurement m ON s.sensor_id = m.sensor_id
WHERE m.quality_status IN ('invalid', 'missing')
GROUP BY s.sensor_id, st.city, t.type_name
HAVING COUNT(*) > 15
ORDER BY problematic_measurements DESC;


-- Q3:Which city generated the most weather alerts?

SELECT st.city, COUNT(a.alert_id) AS total_alerts
FROM station st
JOIN sensor s ON st.station_id = s.station_id
JOIN measurement m ON s.sensor_id = m.sensor_id
LEFT JOIN alert a ON m.measurement_id = a.measurement_id
GROUP BY st.city
ORDER BY total_alerts DESC;


-- Q4:Which day was the hottest in Biskra between 
--July 1 and July 5, 2026, based on the average temperature?

SELECT EXTRACT(DAY FROM m.measured_at) AS july_day,
       ROUND(AVG(m.value), 2) AS avg_temperature
FROM measurement m
JOIN sensor s ON m.sensor_id = s.sensor_id
JOIN station st ON s.station_id = st.station_id
JOIN sensor_type t ON s.type_id = t.type_id
WHERE st.city = 'Biskra'
AND t.type_name = 'Temperature'
AND m.quality_status = 'valid'
AND CAST(m.measured_at AS DATE)
    BETWEEN '2026-07-01' AND '2026-07-05'
GROUP BY EXTRACT(DAY FROM m.measured_at)
ORDER BY avg_temperature DESC;


-- Q5: Which technicians performed the most
-- maintenance interventions?

SELECT t.technician_id, t.first_name, t.last_name,
       COUNT(mt.maintenance_id) AS total_interventions
FROM technician t
LEFT JOIN maintenance_technician mt
ON t.technician_id = mt.technician_id
GROUP BY t.technician_id, t.first_name, t.last_name
ORDER BY total_interventions DESC;


-- Q6: Which maintenance interventions
-- have no assigned technician?

SELECT maintenance_id, sensor_id, start_at,
       maintenance_type
FROM maintenance
WHERE maintenance_id NOT IN (
    SELECT maintenance_id
    FROM maintenance_technician
)
ORDER BY start_at;


-- Q7: Which city recorded the most rainfall
-- between July 6 and July 10, 2026?

SELECT st.city, ROUND(SUM(m.value), 2) AS total_rainfall
FROM measurement m
JOIN sensor s ON m.sensor_id = s.sensor_id
JOIN station st ON s.station_id = st.station_id
JOIN sensor_type t ON s.type_id = t.type_id
WHERE t.type_name = 'Precipitation'
AND m.quality_status = 'valid'
AND CAST(m.measured_at AS DATE)
    BETWEEN '2026-07-06' AND '2026-07-10'
GROUP BY st.city
ORDER BY total_rainfall DESC;


-- Q8: Average wind speed by city

CREATE VIEW wind_speed_summary AS
SELECT st.city,
       ROUND(AVG(m.value), 2) AS avg_wind_speed,
       MAX(m.value) AS max_wind_speed
FROM station st
JOIN sensor s ON st.station_id = s.station_id
JOIN measurement m ON s.sensor_id = m.sensor_id
JOIN sensor_type t ON s.type_id = t.type_id
WHERE t.type_name = 'Wind Speed'
AND m.quality_status = 'valid'
GROUP BY st.city;

SELECT *
FROM wind_speed_summary
ORDER BY avg_wind_speed DESC;

-- Final database verification

SELECT 'station' AS table_name, COUNT(*) AS total_rows FROM station
UNION ALL
SELECT 'sensor_type', COUNT(*) FROM sensor_type
UNION ALL
SELECT 'technician', COUNT(*) FROM technician
UNION ALL
SELECT 'sensor', COUNT(*) FROM sensor
UNION ALL
SELECT 'maintenance', COUNT(*) FROM maintenance
UNION ALL
SELECT 'maintenance_technician', COUNT(*) FROM maintenance_technician
UNION ALL
SELECT 'measurement', COUNT(*) FROM measurement
UNION ALL
SELECT 'alert', COUNT(*) FROM alert;