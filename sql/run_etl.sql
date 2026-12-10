-- =============================================
-- Projekt: E-commerce Data Warehouse
-- Pełne przeładowanie hurtowni: raw -> staging -> dw
--
-- UWAGA: ten plik działa w PSQL Tool (konsola psql), NIE w Query Tool.
-- Polecenia zaczynające się od \ to komendy programu psql, a nie SQL.
-- Query Tool w pgAdmin ich nie rozumie i zgłosi błąd składni.
--
-- Jak uruchomić w pgAdmin:
--   1. Kliknij bazę ecommerce_dw prawym przyciskiem -> PSQL Tool
--   2. Wpisz (ścieżka do TWOJEGO folderu repo, ukośniki / także w Windows):
--        \i 'C:/Users/Rob/Documents/GitHub/ecommerce-dw/sql/run_etl.sql'
--   3. Na końcu zobaczysz tabelę kontroli dw: w kolumnie ok same t (TRUE).
--
-- Schemat source (sklep) nie jest częścią ETL: to "system źródłowy".
-- Generator danych uruchamiasz osobno, tylko gdy chcesz nowe dane.
-- =============================================

-- pliki są zapisane w UTF-8 (polskie znaki)
\encoding UTF8
-- wyniki wypisuj od razu, bez zatrzymywania na każdej stronie
\pset pager off
-- przerwij przy pierwszym błędzie (zamiast lecieć dalej na zepsutych danych)
\set ON_ERROR_STOP on
-- nie pokazuj komunikatów typu "tabela nie istnieje, pomijam"
SET client_min_messages = warning;
-- czas wykonania każdego kroku
\timing on

-- \ir = "include relative": wczytaj plik, ścieżka liczona od folderu,
-- w którym leży TEN plik (czyli sql/)

\echo '=== 1/3 raw: kopia źródła ==='
\ir 02_raw/01_load_raw.sql

\echo '=== 2/3 staging: czyszczenie ==='
\ir 03_staging/01_categories_products.sql
\ir 03_staging/02_customers.sql
\ir 03_staging/03_addresses.sql
\ir 03_staging/04_order_items.sql
\ir 03_staging/05_orders.sql

\echo '=== 3/3 dw: schemat gwiazdy ==='
\ir 04_dw/00_reset.sql
\ir 04_dw/01_dim_date.sql
\ir 04_dw/02_dim_customer.sql
\ir 04_dw/03_dim_product.sql
\ir 04_dw/04_dim_location.sql
\ir 04_dw/05_fact_sales.sql

\echo '=== Segmentacja klientów RFM ==='
\ir 04_dw/07_customer_rfm.sql

\echo '=== Kontrola dw (kolumna ok: same t) ==='
\ir 04_dw/06_control.sql
