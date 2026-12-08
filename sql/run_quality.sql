-- =============================================
-- Projekt: E-commerce Data Warehouse
-- Krok 8.5: uruchomienie WSZYSTKICH testów jakości danych jednym poleceniem
--
-- UWAGA: tak jak run_etl.sql, ten plik działa w PSQL Tool, NIE w Query Tool
-- (polecenia zaczynające się od \ rozumie tylko konsola psql).
--
-- Jak uruchomić w pgAdmin:
--   1. Prawy przycisk na bazie ecommerce_dw -> PSQL Tool
--   2. Wpisz (ścieżka do TWOJEGO repo, ukośniki /):
--        \i 'C:/Users/Rob/Documents/GitHub/ecommerce-dw/sql/run_quality.sql'
--   3. Na końcu zobaczysz podsumowanie PASS / WARN / FAIL
--      i listę testów, które nie przeszły.
--
-- Typowa kolejność pracy: najpierw run_etl.sql, potem run_quality.sql.
-- =============================================

\encoding UTF8
\pset pager off
\set ON_ERROR_STOP on
SET client_min_messages = warning;

-- tabele wyników (IF NOT EXISTS: nic nie kasuje, historia zostaje)
\ir 05_quality/01_create_dq_tables.sql

\echo '=== Nowy przebieg testów ==='
\ir 05_quality/02_start_run.sql

-- każdy plik pokaże swoją tabelkę wyników; najważniejsze jest podsumowanie na końcu
\echo '=== 1/5 kompletność ==='
\ir 05_quality/03_test_completeness.sql
\echo '=== 2/5 unikalność ==='
\ir 05_quality/04_test_uniqueness.sql
\echo '=== 3/5 integralność ==='
\ir 05_quality/05_test_integrity.sql
\echo '=== 4/5 zakresy ==='
\ir 05_quality/06_test_ranges.sql
\echo '=== 5/5 uzgodnienie warstw ==='
\ir 05_quality/07_test_reconciliation.sql

-- Polskie znaki w konsoli PSQL Tool na Windows: konsola pokazuje tekst
-- w kodowaniu WIN1250, a my dotąd rozmawialiśmy z bazą w UTF8 (bo pliki są
-- w UTF8). Dane w tabelach są zapisane poprawnie, psuje się tylko WYŚWIETLANIE.
-- Na podsumowanie przełączamy więc wyjście na WIN1250. Nagłówki \echo są
-- bez polskich znaków, bo \echo wypisuje bajty z pliku bez przeliczania.
-- (Na Macu / Linuksie usuń linię \encoding WIN1250.)
\encoding WIN1250

\echo '=== PODSUMOWANIE: liczba testow wg statusu ==='
SELECT run_id,
       count(*)                                AS testow,
       count(*) FILTER (WHERE status = 'PASS') AS pass,
       count(*) FILTER (WHERE status = 'WARN') AS warn,
       count(*) FILTER (WHERE status = 'FAIL') AS fail
FROM quality.v_dq_latest
GROUP BY run_id;

\echo '=== Testy, ktore nie przeszly (najpierw FAIL) ==='
SELECT status, layer, table_name, test_name, failed_rows
FROM quality.v_dq_latest
WHERE status <> 'PASS'
ORDER BY status = 'WARN', layer, table_name;   -- FALSE (czyli FAIL) idzie pierwsze
