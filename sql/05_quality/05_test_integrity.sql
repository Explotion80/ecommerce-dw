-- =============================================
-- Projekt: E-commerce Data Warehouse
-- Krok 8.3a: quality - testy INTEGRALNOŚCI (czy klucz wskazuje na coś, co istnieje)
-- Uruchamiać w bazie: ecommerce_dw (Query Tool, całość: F5)
-- Wymaga: 02_start_run.sql (wyniki trafiają do najnowszego run_id)
--
-- "Sierota" (ang. orphan) to wiersz, którego klucz obcy wskazuje na
-- nieistniejący rekord, np. pozycja zamówienia z produktem, którego nie
-- ma w katalogu. Po złączeniu (JOIN) taki wiersz po cichu ZNIKA z raportu
-- i sumy się nie zgadzają, dlatego szukamy sierot w każdej warstwie.
--
-- Wzorzec testu:
--   WHERE NOT EXISTS (SELECT 1 FROM tabela_nadrzędna WHERE klucz = klucz)
--   = "weź wiersze, dla których NIE istnieje pasujący rekord".
-- =============================================

INSERT INTO quality.dq_results
       (run_id, layer, table_name, test_category, test_name, failed_rows, status, description)
SELECT (SELECT max(run_id) FROM quality.dq_runs),
       t.layer, t.table_name, 'integralność', t.test_name, t.failed_rows,
       CASE WHEN t.failed_rows = 0 THEN 'PASS' ELSE t.status_if_failed END,
       t.description
FROM (

-- ---------- raw ----------
SELECT 'raw' AS layer, 'order_items' AS table_name, 'product_id istnieje w products' AS test_name,
       count(*) AS failed_rows, 'WARN' AS status_if_failed,
       'Znany problem jakości danych: pozycje z produktem spoza katalogu. Staging je odrzuca.' AS description
FROM raw.order_items i
WHERE NOT EXISTS (SELECT 1 FROM raw.products p WHERE p.product_id = i.product_id)
UNION ALL
SELECT 'raw', 'order_items', 'order_id istnieje w orders', count(*), 'FAIL',
       'Pozycja bez zamówienia: nie wiadomo kto, kiedy i dokąd.'
FROM raw.order_items i
WHERE NOT EXISTS (SELECT 1 FROM raw.orders o WHERE o.order_id = i.order_id)
UNION ALL
SELECT 'raw', 'orders', 'customer_id istnieje w customers', count(*), 'FAIL',
       'Zamówienie nieznanego klienta.'
FROM raw.orders o
WHERE NOT EXISTS (SELECT 1 FROM raw.customers c WHERE c.customer_id = o.customer_id)
UNION ALL
SELECT 'raw', 'orders', 'address_id istnieje w addresses', count(*), 'FAIL',
       'Zamówienie z adresem dostawy, którego nie ma w tabeli adresów (puste adresy liczy test kompletności).'
FROM raw.orders o
WHERE o.address_id IS NOT NULL
  AND NOT EXISTS (SELECT 1 FROM raw.addresses a WHERE a.address_id = o.address_id)
UNION ALL
SELECT 'raw', 'orders', 'adres dostawy należy do tego samego klienta', count(*), 'WARN',
       'Zamówienie wysłane na adres innego klienta: możliwy błąd sklepu.'
FROM raw.orders o
JOIN raw.addresses a ON a.address_id = o.address_id
WHERE a.customer_id <> o.customer_id
UNION ALL
SELECT 'raw', 'addresses', 'customer_id istnieje w customers', count(*), 'FAIL',
       'Adres bez właściciela.'
FROM raw.addresses a
WHERE NOT EXISTS (SELECT 1 FROM raw.customers c WHERE c.customer_id = a.customer_id)
UNION ALL
SELECT 'raw', 'products', 'category_id istnieje w categories', count(*), 'FAIL',
       'Produkt bez kategorii nie trafi do raportu kategorii.'
FROM raw.products p
WHERE NOT EXISTS (SELECT 1 FROM raw.categories c WHERE c.category_id = p.category_id)

-- ---------- staging: po czyszczeniu sierot ma nie być (-> FAIL) ----------
UNION ALL
SELECT 'staging', 'order_items', 'product_id istnieje w products', count(*), 'FAIL',
       'Staging miał odrzucić pozycje z produktem spoza katalogu.'
FROM staging.order_items i
WHERE NOT EXISTS (SELECT 1 FROM staging.products p WHERE p.product_id = i.product_id)
UNION ALL
SELECT 'staging', 'order_items', 'order_id istnieje w orders', count(*), 'FAIL',
       'Pozycja bez zamówienia.'
FROM staging.order_items i
WHERE NOT EXISTS (SELECT 1 FROM staging.orders o WHERE o.order_id = i.order_id)
UNION ALL
SELECT 'staging', 'orders', 'customer_id istnieje w customers', count(*), 'FAIL',
       'Zamówienie nieznanego klienta.'
FROM staging.orders o
WHERE NOT EXISTS (SELECT 1 FROM staging.customers c WHERE c.customer_id = o.customer_id)
UNION ALL
SELECT 'staging', 'orders', 'address_id istnieje w addresses', count(*), 'FAIL',
       'Zamówienie bez adresu dostawy (staging miał wstawić adres główny).'
FROM staging.orders o
WHERE NOT EXISTS (SELECT 1 FROM staging.addresses a WHERE a.address_id = o.address_id)
UNION ALL
SELECT 'staging', 'addresses', 'customer_id istnieje w customers', count(*), 'FAIL',
       'Adres bez właściciela.'
FROM staging.addresses a
WHERE NOT EXISTS (SELECT 1 FROM staging.customers c WHERE c.customer_id = a.customer_id)
UNION ALL
SELECT 'staging', 'products', 'category_id istnieje w categories', count(*), 'FAIL',
       'Produkt bez kategorii.'
FROM staging.products p
WHERE NOT EXISTS (SELECT 1 FROM staging.categories c WHERE c.category_id = p.category_id)
UNION ALL
-- odwrotny kierunek: rodzic bez dzieci
SELECT 'staging', 'orders', 'zamówienie ma co najmniej 1 pozycję', count(*), 'WARN',
       'Zamówienia, z których staging odrzucił wszystkie pozycje. Nie trafią do fact_sales.'
FROM staging.orders o
WHERE NOT EXISTS (SELECT 1 FROM staging.order_items i WHERE i.order_id = o.order_id)

-- ---------- dw: każdy klucz faktu ma swój wymiar (-> FAIL) ----------
-- Klucze obce w fact_sales i tak tego pilnują; test zostawia dowód w historii.
UNION ALL
SELECT 'dw', 'fact_sales', 'date_key istnieje w dim_date', count(*), 'FAIL',
       'Sprzedaż z datą spoza kalendarza: zniknie z wykresów w czasie.'
FROM dw.fact_sales f
WHERE NOT EXISTS (SELECT 1 FROM dw.dim_date d WHERE d.date_key = f.date_key)
UNION ALL
SELECT 'dw', 'fact_sales', 'customer_key istnieje w dim_customer', count(*), 'FAIL',
       'Sprzedaż bez wiersza w wymiarze klienta.'
FROM dw.fact_sales f
WHERE NOT EXISTS (SELECT 1 FROM dw.dim_customer d WHERE d.customer_key = f.customer_key)
UNION ALL
SELECT 'dw', 'fact_sales', 'product_key istnieje w dim_product', count(*), 'FAIL',
       'Sprzedaż bez wiersza w wymiarze produktu.'
FROM dw.fact_sales f
WHERE NOT EXISTS (SELECT 1 FROM dw.dim_product d WHERE d.product_key = f.product_key)
UNION ALL
SELECT 'dw', 'fact_sales', 'location_key istnieje w dim_location', count(*), 'FAIL',
       'Sprzedaż bez wiersza w wymiarze lokalizacji.'
FROM dw.fact_sales f
WHERE NOT EXISTS (SELECT 1 FROM dw.dim_location d WHERE d.location_key = f.location_key)

) t;

-- Wyniki tego pliku z bieżącego przebiegu
SELECT layer, table_name, test_name, failed_rows, status
FROM quality.v_dq_latest
WHERE test_category = 'integralność'
ORDER BY result_id;
