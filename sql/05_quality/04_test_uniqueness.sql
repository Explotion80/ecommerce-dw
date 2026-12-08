-- =============================================
-- Projekt: E-commerce Data Warehouse
-- Krok 8.2c: quality - testy UNIKALNOŚCI (czy klucze się nie powtarzają)
-- Uruchamiać w bazie: ecommerce_dw (Query Tool, całość: F5)
-- Wymaga: 02_start_run.sql (wyniki trafiają do najnowszego run_id)
--
-- Sposób liczenia: count(*) - count(DISTINCT klucz) = ile jest
-- "nadmiarowych" kopii. Przykład: id 7 występuje 3 razy -> 2 nadmiarowe.
--
-- W staging i dw klucze mają PRIMARY KEY / UNIQUE, więc baza i tak nie
-- wpuści duplikatu. Testujemy je mimo to: test zapisuje dowód w historii,
-- a gdyby ktoś kiedyś usunął ograniczenie z tabeli, od razu to wyłapie.
-- =============================================

INSERT INTO quality.dq_results
       (run_id, layer, table_name, test_category, test_name, failed_rows, status, description)
SELECT (SELECT max(run_id) FROM quality.dq_runs),
       t.layer, t.table_name, 'unikalność', t.test_name, t.failed_rows,
       CASE WHEN t.failed_rows = 0 THEN 'PASS' ELSE t.status_if_failed END,
       t.description
FROM (

-- ---------- raw ----------
SELECT 'raw' AS layer, 'categories' AS table_name, 'category_id unikalne' AS test_name,
       count(*) - count(DISTINCT category_id) AS failed_rows, 'FAIL' AS status_if_failed,
       'Powtórzona kategoria zdublowałaby produkty po złączeniu.' AS description
FROM raw.categories
UNION ALL
SELECT 'raw', 'products', 'product_id unikalne',
       count(*) - count(DISTINCT product_id), 'FAIL',
       'Powtórzony produkt zdublowałby sprzedaż po złączeniu.'
FROM raw.products
UNION ALL
SELECT 'raw', 'customers', 'customer_id unikalne',
       count(*) - count(DISTINCT customer_id), 'FAIL',
       'Powtórzony klient zdublowałby sprzedaż po złączeniu.'
FROM raw.customers
UNION ALL
SELECT 'raw', 'addresses', 'address_id unikalne',
       count(*) - count(DISTINCT address_id), 'FAIL',
       'Powtórzony adres zdublowałby sprzedaż po złączeniu.'
FROM raw.addresses
UNION ALL
SELECT 'raw', 'orders', 'order_id unikalne',
       count(*) - count(DISTINCT order_id), 'FAIL',
       'Powtórzone zamówienie.'
FROM raw.orders
UNION ALL
SELECT 'raw', 'order_items', 'order_item_id unikalne',
       count(*) - count(DISTINCT order_item_id), 'WARN',
       'Znany problem jakości danych: sklep wysyła zdublowane pozycje. Staging odrzuca kopie do rejected_rows.'
FROM raw.order_items
UNION ALL
-- klucz biznesowy: ten sam e-mail = prawdopodobnie ten sam człowiek z dwoma kontami
SELECT 'raw', 'customers', 'email unikalny (bez wielkości liter i spacji)',
       count(email) - count(DISTINCT lower(trim(email))), 'WARN',
       'Dwa konta z tym samym e-mailem mogą być jednym klientem.'
FROM raw.customers

-- ---------- staging ----------
UNION ALL
SELECT 'staging', 'order_items', 'order_item_id unikalne',
       count(*) - count(DISTINCT order_item_id), 'FAIL',
       'Po czyszczeniu nie może być już żadnego duplikatu pozycji.'
FROM staging.order_items
UNION ALL
SELECT 'staging', 'customers', 'email unikalny',
       count(email) - count(DISTINCT email), 'WARN',
       'Dwa konta z tym samym e-mailem mogą być jednym klientem.'
FROM staging.customers
UNION ALL
SELECT 'staging', 'products', 'product_name unikalna',
       count(*) - count(DISTINCT product_name), 'WARN',
       'Dwa produkty o tej samej nazwie mylą się w raportach.'
FROM staging.products

-- ---------- dw: jeden wiersz wymiaru = jeden obiekt ze sklepu ----------
UNION ALL
SELECT 'dw', 'dim_customer', 'customer_id unikalne',
       count(*) - count(DISTINCT customer_id), 'FAIL',
       'Klucz naturalny w wymiarze musi być unikalny, inaczej sprzedaż się zdubluje.'
FROM dw.dim_customer
UNION ALL
SELECT 'dw', 'dim_product', 'product_id unikalne',
       count(*) - count(DISTINCT product_id), 'FAIL',
       'Klucz naturalny w wymiarze musi być unikalny.'
FROM dw.dim_product
UNION ALL
SELECT 'dw', 'dim_location', 'address_id unikalne',
       count(*) - count(DISTINCT address_id), 'FAIL',
       'Klucz naturalny w wymiarze musi być unikalny.'
FROM dw.dim_location
UNION ALL
SELECT 'dw', 'dim_date', 'full_date unikalna',
       count(*) - count(DISTINCT full_date), 'FAIL',
       'Każdy dzień kalendarza tylko raz.'
FROM dw.dim_date
UNION ALL
SELECT 'dw', 'fact_sales', 'order_item_id unikalne (ziarno)',
       count(*) - count(DISTINCT order_item_id), 'FAIL',
       'Ziarno faktu = jedna pozycja zamówienia. Powtórzenie zawyża przychód.'
FROM dw.fact_sales

) t;

-- Wyniki tego pliku z bieżącego przebiegu
SELECT layer, table_name, test_name, failed_rows, status
FROM quality.v_dq_latest
WHERE test_category = 'unikalność'
ORDER BY result_id;
