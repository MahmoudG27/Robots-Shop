INSERT INTO codes (code, name) VALUES ('eg', 'Egypt'), ('ad', 'Andorra');

INSERT INTO cities (country_code, city, name, region, latitude, longitude) VALUES
  ('eg', 'cairo', 'Cairo', '11', 30.044400, 31.235700),
  ('eg', 'alexandria', 'Alexandria', '06', 31.200100, 29.918700),
  ('eg', 'aswan', 'Aswan', '16', 24.088900, 32.899800),
  ('ad', 'andorra la vella', 'Andorra la Vella', '07', 42.506300, 1.521800);

-- 15 matching cities to check the LIMIT 10 in /match
INSERT INTO cities (country_code, city, name, region, latitude, longitude)
SELECT 'eg', CONCAT('giza', x), CONCAT('Giza ', x), '08', 30.0, 31.0
FROM SYSTEM_RANGE(1, 15) AS t(x);
