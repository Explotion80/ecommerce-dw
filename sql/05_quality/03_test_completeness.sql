-- =============================================
-- Projekt: E-commerce Data Warehouse
-- Krok 8.2b: quality - testy KOMPLETNOŚCI (czy ważne pola nie są puste)
-- Uruchamiać w bazie: ecommerce_dw (Query Tool, całość: F5)
-- Wymaga: 02_start_run.sql (wyniki trafiają do najnowszego run_id)
--
-- Jak czytać statusy:
--   PASS = 0 pustych wartości.
--   WARN = puste wartości są, ale o nich wiemy i mamy plan:
--          w raw to problemy jakości danych ze sklepu, które staging
--          naprawia (uzupełnia, oznacza flagą is_*_estimated albo odrzuca);
--          w staging/dw to luki, których celowo nie zgadujemy (np. e-mail).
--   FAIL = pusto tam, gdzie NIE MA prawa być pusto. Trzeba szukać przyczyny.
--
-- Każdy test to jeden SELECT w środku: warstwa, tabela, nazwa testu,
-- liczba błędnych wierszy, status na wypadek błędu (WARN/FAIL) i opis.
-- count(*) FILTER (WHERE ...) liczy tylko wiersze spełniające warunek.
-- =============================================

INSERT INTO quality.dq_results
       (run_id, layer, table_name, test_category, test_name, failed_rows, status, description)
SELECT (SELECT max(run_id) FROM quality.dq_runs),          -- najnowszy przebieg
       t.layer, t.table_name, 'kompletność', t.test_name, t.failed_rows,
       CASE WHEN t.failed_rows = 0 THEN 'PASS' ELSE t.status_if_failed END,
       t.description
FROM (

-- ---------- raw: problemy jakości danych ze sklepu (oczekiwane -> WARN) ----------
SELECT 'raw' AS layer, 'products' AS table_name, 'brand bez NULL' AS test_name,
       count(*) FILTER (WHERE brand IS NULL) AS failed_rows, 'WARN' AS status_if_failed,
       'Produkty bez marki. Staging wpisuje ''Nieznana''.' AS description
FROM raw.products
UNION ALL
SELECT 'raw', 'products', 'unit_cost bez NULL',
       count(*) FILTER (WHERE unit_cost IS NULL), 'WARN',
       'Produkty bez kosztu zakupu. Staging szacuje koszt i ustawia is_cost_estimated.'
FROM raw.products
UNION ALL
SELECT 'raw', 'customers', 'email bez NULL',
       count(*) FILTER (WHERE email IS NULL), 'WARN',
       'Klienci bez e-maila. Nie zgadujemy, zostaje NULL.'
FROM raw.customers
UNION ALL
SELECT 'raw', 'customers', 'phone bez NULL',
       count(*) FILTER (WHERE phone IS NULL), 'WARN',
       'Klienci bez telefonu. Nie zgadujemy, zostaje NULL.'
FROM raw.customers
UNION ALL
SELECT 'raw', 'customers', 'gender bez NULL',
       count(*) FILTER (WHERE gender IS NULL), 'WARN',
       'Klienci bez płci. Staging odgaduje ją z imienia i ustawia is_gender_estimated.'
FROM raw.customers
UNION ALL
SELECT 'raw', 'customers', 'birth_date bez NULL i pustego tekstu',
       count(*) FILTER (WHERE birth_date IS NULL OR trim(birth_date) = ''), 'WARN',
       'Klienci bez daty urodzenia. Zostaje NULL, w dw grupa wiekowa ''Nieznana''.'
FROM raw.customers
UNION ALL
SELECT 'raw', 'addresses', 'voivodeship bez NULL',
       count(*) FILTER (WHERE voivodeship IS NULL), 'WARN',
       'Adresy bez województwa. Staging uzupełnia je na podstawie miasta.'
FROM raw.addresses
UNION ALL
SELECT 'raw', 'orders', 'address_id bez NULL',
       count(*) FILTER (WHERE address_id IS NULL), 'WARN',
       'Zamówienia bez adresu dostawy. Staging bierze adres główny klienta (is_address_estimated).'
FROM raw.orders
UNION ALL
SELECT 'raw', 'orders', 'payment_method bez NULL',
       count(*) FILTER (WHERE payment_method IS NULL), 'WARN',
       'Zamówienia bez metody płatności. Staging wpisuje ''nieznana''.'
FROM raw.orders
UNION ALL
SELECT 'raw', 'orders', 'shipping_cost bez NULL',
       count(*) FILTER (WHERE shipping_cost IS NULL), 'WARN',
       'Zamówienia bez kosztu dostawy. Staging wylicza go z wartości koszyka (is_shipping_estimated).'
FROM raw.orders
UNION ALL
SELECT 'raw', 'order_items', 'unit_price bez NULL',
       count(*) FILTER (WHERE unit_price IS NULL), 'WARN',
       'Pozycje bez ceny. Staging bierze cenę z katalogu (is_price_estimated).'
FROM raw.order_items

-- ---------- raw: klucze, bez których nie da się nic zrobić (-> FAIL) ----------
UNION ALL
SELECT 'raw', 'orders', 'customer_id i order_date bez NULL',
       count(*) FILTER (WHERE customer_id IS NULL OR order_date IS NULL), 'FAIL',
       'Zamówienie bez klienta lub daty nie da się przypisać w hurtowni.'
FROM raw.orders
UNION ALL
SELECT 'raw', 'order_items', 'order_id, product_id, quantity bez NULL',
       count(*) FILTER (WHERE order_id IS NULL OR product_id IS NULL OR quantity IS NULL), 'FAIL',
       'Pozycja bez zamówienia, produktu lub ilości jest bezużyteczna.'
FROM raw.order_items

-- ---------- staging: luki, które celowo zostawiamy (-> WARN) ----------
UNION ALL
SELECT 'staging', 'customers', 'email bez NULL',
       count(*) FILTER (WHERE email IS NULL), 'WARN',
       'Akceptowana luka: e-maila nie da się odgadnąć. Powinno być tyle samo co w raw.'
FROM staging.customers
UNION ALL
SELECT 'staging', 'customers', 'phone bez NULL',
       count(*) FILTER (WHERE phone IS NULL), 'WARN',
       'Akceptowana luka: telefonu nie da się odgadnąć.'
FROM staging.customers
UNION ALL
SELECT 'staging', 'customers', 'birth_date bez NULL',
       count(*) FILTER (WHERE birth_date IS NULL), 'WARN',
       'Akceptowana luka: brak daty urodzenia lub nieczytelny format.'
FROM staging.customers

-- ---------- dw: fakt musi znaleźć swój wymiar (-> FAIL) ----------
-- -1 to członek "nieznany". Gdy fakt na niego wskazuje, ETL nie znalazł
-- pasującego klienta / produktu / adresu.
UNION ALL
SELECT 'dw', 'fact_sales', 'customer_key różny od -1 (nieznany)',
       count(*) FILTER (WHERE customer_key = -1), 'FAIL',
       'Sprzedaż bez rozpoznanego klienta: nie pokaże się poprawnie w raportach klientów.'
FROM dw.fact_sales
UNION ALL
SELECT 'dw', 'fact_sales', 'product_key różny od -1 (nieznany)',
       count(*) FILTER (WHERE product_key = -1), 'FAIL',
       'Sprzedaż bez rozpoznanego produktu.'
FROM dw.fact_sales
UNION ALL
SELECT 'dw', 'fact_sales', 'location_key różny od -1 (nieznany)',
       count(*) FILTER (WHERE location_key = -1), 'FAIL',
       'Sprzedaż bez rozpoznanego adresu dostawy.'
FROM dw.fact_sales
UNION ALL
SELECT 'dw', 'dim_customer', 'age_group różna od Nieznana',
       count(*) FILTER (WHERE age_group = 'Nieznana' AND customer_key <> -1), 'WARN',
       'Klienci bez grupy wiekowej (brak daty urodzenia), bez wiersza "nieznany".'
FROM dw.dim_customer

) t;

-- Wyniki tego pliku z bieżącego przebiegu
SELECT layer, table_name, test_name, failed_rows, status
FROM quality.v_dq_latest
WHERE test_category = 'kompletność'
ORDER BY result_id;
