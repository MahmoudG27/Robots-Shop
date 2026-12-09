-- Same tables as infra/db-init/mysql/init.sql (cities DB)
CREATE TABLE codes (
  id INT AUTO_INCREMENT PRIMARY KEY,
  code VARCHAR(2) NOT NULL,
  name VARCHAR(100) NOT NULL
);

CREATE TABLE cities (
  id INT AUTO_INCREMENT PRIMARY KEY,
  country_code VARCHAR(2) NOT NULL,
  city VARCHAR(100) NOT NULL,
  name VARCHAR(100) NOT NULL,
  region VARCHAR(10) NOT NULL,
  latitude DECIMAL(10,6) NOT NULL,
  longitude DECIMAL(10,6) NOT NULL
);
