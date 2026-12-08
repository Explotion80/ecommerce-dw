-- =============================================
-- Projekt: E-commerce Data Warehouse
-- Krok 8.1: quality - tabele na wyniki testów jakości danych
-- Uruchamiać w bazie: ecommerce_dw (Query Tool, całość: F5)
-- Uruchamiasz RAZ. Ponowne uruchomienie niczego nie psuje
-- (IF NOT EXISTS), a zapisana historia testów zostaje.
--
-- Dlaczego osobny schemat "quality"?
--   raw / staging / dw przebudowujemy od zera przy każdym ETL.
--   Wyniki testów mają ZOSTAĆ, żeby widzieć historię: czy jakość
--   danych się poprawia, czy psuje. Dlatego trzymamy je osobno
--   i nigdy ich nie kasujemy.
-- =============================================

CREATE SCHEMA IF NOT EXISTS quality;

-- ---------------------------------------------
-- 1. dq_runs: jedno uruchomienie testów = jeden wiersz
--    Dzięki temu wszystkie wyniki z jednego przebiegu mają ten sam run_id
--    i łatwo porównać "dziś" z "wczoraj".
-- ---------------------------------------------
CREATE TABLE IF NOT EXISTS quality.dq_runs (
    run_id      SERIAL      PRIMARY KEY,
    started_at  TIMESTAMP   NOT NULL DEFAULT now(),
    note        TEXT                                   -- opcjonalny komentarz, np. 'po zmianie generatora'
);

-- ---------------------------------------------
-- 2. dq_results: jeden test w jednym uruchomieniu = jeden wiersz
-- ---------------------------------------------
CREATE TABLE IF NOT EXISTS quality.dq_results (
    result_id     SERIAL     PRIMARY KEY,
    run_id        INT        NOT NULL REFERENCES quality.dq_runs (run_id),
    tested_at     TIMESTAMP  NOT NULL DEFAULT now(),
    layer         TEXT       NOT NULL CHECK (layer IN ('raw', 'staging', 'dw')),
    table_name    TEXT       NOT NULL,                 -- np. 'fact_sales'
    test_category TEXT       NOT NULL CHECK (test_category IN
                    ('kompletność', 'unikalność', 'integralność', 'zakres', 'uzgodnienie')),
    test_name     TEXT       NOT NULL,                 -- krótka nazwa, np. 'customer_key bez NULL'
    failed_rows   BIGINT     NOT NULL CHECK (failed_rows >= 0),  -- ile rekordów nie przeszło
    status        TEXT       NOT NULL CHECK (status IN ('PASS', 'WARN', 'FAIL')),
    description   TEXT                                 -- co sprawdza test i co znaczy błąd
);

-- szybkie szukanie wyników jednego uruchomienia
CREATE INDEX IF NOT EXISTS ix_dq_results_run ON quality.dq_results (run_id);

-- ---------------------------------------------
-- 3. Widok: wyniki tylko z OSTATNIEGO uruchomienia
--    Z niego skorzysta agent AI i strona "Data Quality" w Power BI.
-- ---------------------------------------------
CREATE OR REPLACE VIEW quality.v_dq_latest AS
SELECT r.*
FROM quality.dq_results r
WHERE r.run_id = (SELECT max(run_id) FROM quality.dq_runs);

-- ---------------------------------------------
-- Kontrola: 3 obiekty w schemacie quality
-- ---------------------------------------------
SELECT table_name AS obiekt, table_type AS typ
FROM information_schema.tables
WHERE table_schema = 'quality'
ORDER BY table_name;
