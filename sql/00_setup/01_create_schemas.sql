CREATE SCHEMA IF NOT EXISTS source;
CREATE SCHEMA IF NOT EXISTS raw;
CREATE SCHEMA IF NOT EXISTS staging;
CREATE SCHEMA IF NOT EXISTS dw;

COMMENT ON SCHEMA source  IS 'Symulowany system sklepu - dane źródłowe (z celowymi błędami)';
COMMENT ON SCHEMA raw     IS 'Surowa kopia danych ze źródła 1:1, bez zmian';
COMMENT ON SCHEMA staging IS 'Dane po czyszczeniu, walidacji i transformacji';
COMMENT ON SCHEMA dw      IS 'Hurtownia danych - schemat gwiazdy dla Power BI';

-- Sprawdzenie
SELECT schema_name
FROM information_schema.schemata
WHERE schema_name IN ('source', 'raw', 'staging', 'dw')
ORDER BY schema_name;