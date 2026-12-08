-- =============================================
-- Projekt: E-commerce Data Warehouse
-- Krok 8.4: quality - testy UZGODNIENIA WARSTW (reconciliation)
-- Uruchamiać w bazie: ecommerce_dw (Query Tool, całość: F5)
-- Wymaga: 02_start_run.sql (wyniki trafiają do najnowszego run_id)
--
-- Pytanie: czy po drodze source -> raw -> staging -> dw nic nie zginęło
-- i nic się nie zdublowało? Każdy rekord musi być "rozliczony":
--   source = raw                          (raw to kopia 1:1)
--   raw    = staging + rejected_rows      (odrzucone też się liczą!)
--   staging = dw                          (liczba wierszy i sumy pieniędzy)
--
-- Tu wszystkie testy mają status FAIL przy błędzie: różnica oznacza,
-- że ETL zgubił albo zdublował dane, a tego nie wolno akceptować.
--
-- failed_rows:
--   testy liczby wierszy -> o ile wierszy się różni (abs = wartość bezwzględna)
--   testy sum            -> 1 gdy sumy się różnią, 0 gdy są równe
-- W opisie (description) zapisujemy obie liczby, np. 'raw: 34319, staging + odrzucone: 34319',
-- żeby z historii od razu było widać, ile czego było.
-- =============================================

INSERT INTO quality.dq_results
       (run_id, layer, table_name, test_category, test_name, failed_rows, status, description)
SELECT (SELECT max(run_id) FROM quality.dq_runs),
       t.layer, t.table_name, 'uzgodnienie', t.test_name, t.failed_rows,
       CASE WHEN t.failed_rows = 0 THEN 'PASS' ELSE 'FAIL' END,
       t.description
FROM (

-- ---------- source -> raw: kopia 1:1 ----------
SELECT 'raw' AS layer, 'order_items' AS table_name, 'source = raw (liczba wierszy)' AS test_name,
       abs(a - b) AS failed_rows,
       'source: ' || a || ', raw: ' || b AS description
FROM (SELECT (SELECT count(*) FROM source.order_items) AS a,
             (SELECT count(*) FROM raw.order_items)    AS b) x
UNION ALL
SELECT 'raw', 'orders', 'source = raw (liczba wierszy)', abs(a - b), 'source: ' || a || ', raw: ' || b
FROM (SELECT (SELECT count(*) FROM source.orders) AS a, (SELECT count(*) FROM raw.orders) AS b) x
UNION ALL
SELECT 'raw', 'customers', 'source = raw (liczba wierszy)', abs(a - b), 'source: ' || a || ', raw: ' || b
FROM (SELECT (SELECT count(*) FROM source.customers) AS a, (SELECT count(*) FROM raw.customers) AS b) x
UNION ALL
SELECT 'raw', 'addresses', 'source = raw (liczba wierszy)', abs(a - b), 'source: ' || a || ', raw: ' || b
FROM (SELECT (SELECT count(*) FROM source.addresses) AS a, (SELECT count(*) FROM raw.addresses) AS b) x
UNION ALL
SELECT 'raw', 'products', 'source = raw (liczba wierszy)', abs(a - b), 'source: ' || a || ', raw: ' || b
FROM (SELECT (SELECT count(*) FROM source.products) AS a, (SELECT count(*) FROM raw.products) AS b) x
UNION ALL
SELECT 'raw', 'categories', 'source = raw (liczba wierszy)', abs(a - b), 'source: ' || a || ', raw: ' || b
FROM (SELECT (SELECT count(*) FROM source.categories) AS a, (SELECT count(*) FROM raw.categories) AS b) x

-- ---------- raw -> staging: raw = staging + odrzucone ----------
UNION ALL
SELECT 'staging', 'order_items', 'raw = staging + odrzucone (liczba wierszy)', abs(a - (b + c)),
       'raw: ' || a || ', staging: ' || b || ', odrzucone: ' || c
FROM (SELECT (SELECT count(*) FROM raw.order_items)     AS a,
             (SELECT count(*) FROM staging.order_items) AS b,
             (SELECT count(*) FROM staging.rejected_rows WHERE table_name = 'order_items') AS c) x
UNION ALL
-- pozostałe tabele nie mają odrzuceń, więc raw = staging
SELECT 'staging', 'orders', 'raw = staging (liczba wierszy)', abs(a - b), 'raw: ' || a || ', staging: ' || b
FROM (SELECT (SELECT count(*) FROM raw.orders) AS a, (SELECT count(*) FROM staging.orders) AS b) x
UNION ALL
SELECT 'staging', 'customers', 'raw = staging (liczba wierszy)', abs(a - b), 'raw: ' || a || ', staging: ' || b
FROM (SELECT (SELECT count(*) FROM raw.customers) AS a, (SELECT count(*) FROM staging.customers) AS b) x
UNION ALL
SELECT 'staging', 'addresses', 'raw = staging (liczba wierszy)', abs(a - b), 'raw: ' || a || ', staging: ' || b
FROM (SELECT (SELECT count(*) FROM raw.addresses) AS a, (SELECT count(*) FROM staging.addresses) AS b) x
UNION ALL
SELECT 'staging', 'products', 'raw = staging (liczba wierszy)', abs(a - b), 'raw: ' || a || ', staging: ' || b
FROM (SELECT (SELECT count(*) FROM raw.products) AS a, (SELECT count(*) FROM staging.products) AS b) x
UNION ALL
SELECT 'staging', 'categories', 'raw = staging (liczba wierszy)', abs(a - b), 'raw: ' || a || ', staging: ' || b
FROM (SELECT (SELECT count(*) FROM raw.categories) AS a, (SELECT count(*) FROM staging.categories) AS b) x

-- ---------- staging -> dw: wymiary (+1 za członka "nieznany") ----------
UNION ALL
SELECT 'dw', 'dim_customer', 'staging + 1 nieznany = dw (liczba wierszy)', abs(a + 1 - b),
       'staging: ' || a || ', dw: ' || b
FROM (SELECT (SELECT count(*) FROM staging.customers) AS a, (SELECT count(*) FROM dw.dim_customer) AS b) x
UNION ALL
SELECT 'dw', 'dim_product', 'staging + 1 nieznany = dw (liczba wierszy)', abs(a + 1 - b),
       'staging: ' || a || ', dw: ' || b
FROM (SELECT (SELECT count(*) FROM staging.products) AS a, (SELECT count(*) FROM dw.dim_product) AS b) x
UNION ALL
SELECT 'dw', 'dim_location', 'staging + 1 nieznany = dw (liczba wierszy)', abs(a + 1 - b),
       'staging: ' || a || ', dw: ' || b
FROM (SELECT (SELECT count(*) FROM staging.addresses) AS a, (SELECT count(*) FROM dw.dim_location) AS b) x

-- ---------- staging -> dw: fakt ----------
UNION ALL
SELECT 'dw', 'fact_sales', 'staging = dw (liczba pozycji)', abs(a - b),
       'staging: ' || a || ', dw: ' || b
FROM (SELECT (SELECT count(*) FROM staging.order_items) AS a, (SELECT count(*) FROM dw.fact_sales) AS b) x
UNION ALL
SELECT 'dw', 'fact_sales', 'staging = dw (liczba zamówień z pozycjami)', abs(a - b),
       'staging: ' || a || ', dw: ' || b
FROM (SELECT (SELECT count(DISTINCT order_id) FROM staging.order_items) AS a,
             (SELECT count(DISTINCT order_id) FROM dw.fact_sales)       AS b) x
UNION ALL
SELECT 'dw', 'fact_sales', 'staging = dw (suma sztuk)', abs(a - b),
       'staging: ' || a || ', dw: ' || b
FROM (SELECT (SELECT sum(quantity) FROM staging.order_items) AS a,
             (SELECT sum(quantity) FROM dw.fact_sales)       AS b) x
UNION ALL
-- przychód liczymy w staging tym samym wzorem co ETL (z zaokrągleniem każdej pozycji)
SELECT 'dw', 'fact_sales', 'staging = dw (suma przychodu)',
       CASE WHEN a = b THEN 0 ELSE 1 END,
       'staging: ' || a || ', dw: ' || b
FROM (SELECT (SELECT sum(round(quantity * unit_price * (1 - discount_pct / 100), 2))
              FROM staging.order_items) AS a,
             (SELECT sum(revenue) FROM dw.fact_sales) AS b) x
UNION ALL
-- to samo pozycja po pozycji: pokazuje, ILE wierszy się różni, a nie tylko że suma się nie zgadza
SELECT 'dw', 'fact_sales', 'staging = dw (przychód pozycja po pozycji)', count(*),
       'Pozycje, które są tylko w jednej warstwie albo mają inny przychód.'
FROM staging.order_items s
FULL JOIN dw.fact_sales f ON f.order_item_id = s.order_item_id
WHERE s.order_item_id IS NULL
   OR f.order_item_id IS NULL
   OR f.revenue <> round(s.quantity * s.unit_price * (1 - s.discount_pct / 100), 2)

) t;

-- Wyniki tego pliku z bieżącego przebiegu
SELECT layer, table_name, test_name, failed_rows, status, description
FROM quality.v_dq_latest
WHERE test_category = 'uzgodnienie'
ORDER BY result_id;
