-- =============================================
-- Projekt: E-commerce Data Warehouse
-- Krok 8.3b: quality - testy ZAKRESÓW (czy wartości mają sens)
-- Uruchamiać w bazie: ecommerce_dw (Query Tool, całość: F5)
-- Wymaga: 02_start_run.sql (wyniki trafiają do najnowszego run_id)
--
-- Wartość może być wypełniona i mieć poprawny typ, a mimo to być
-- bez sensu: ilość -1, rabat 150%, zamówienie z przyszłości.
-- Te testy sprawdzają reguły biznesowe ("co jest możliwe w sklepie").
--
-- current_date / now() = dzisiejsza data / chwila uruchomienia testu.
-- =============================================

INSERT INTO quality.dq_results
       (run_id, layer, table_name, test_category, test_name, failed_rows, status, description)
SELECT (SELECT max(run_id) FROM quality.dq_runs),
       t.layer, t.table_name, 'zakres', t.test_name, t.failed_rows,
       CASE WHEN t.failed_rows = 0 THEN 'PASS' ELSE t.status_if_failed END,
       t.description
FROM (

-- ---------- raw ----------
SELECT 'raw' AS layer, 'order_items' AS table_name, 'quantity > 0' AS test_name,
       count(*) FILTER (WHERE quantity <= 0) AS failed_rows, 'WARN' AS status_if_failed,
       'Znany problem jakości danych: ilość 0 lub ujemna. Staging odrzuca te pozycje.' AS description
FROM raw.order_items
UNION ALL
SELECT 'raw', 'order_items', 'unit_price > 0',
       count(*) FILTER (WHERE unit_price <= 0), 'WARN',
       'Cena 0 lub ujemna w pozycji zamówienia.'
FROM raw.order_items
UNION ALL
SELECT 'raw', 'order_items', 'discount_pct od 0 do 100',
       count(*) FILTER (WHERE discount_pct NOT BETWEEN 0 AND 100), 'WARN',
       'Znany problem jakości danych: rabat ponad 100% (błąd systemu). Staging zeruje rabat (is_discount_fixed).'
FROM raw.order_items
UNION ALL
SELECT 'raw', 'products', 'unit_price > 0 i unit_cost >= 0',
       count(*) FILTER (WHERE unit_price <= 0 OR unit_cost < 0), 'FAIL',
       'Cena katalogowa musi być dodatnia, a koszt nieujemny.'
FROM raw.products
UNION ALL
SELECT 'raw', 'products', 'unit_cost nie większy niż unit_price',
       count(*) FILTER (WHERE unit_cost > unit_price), 'WARN',
       'Produkt droższy w zakupie niż w sprzedaży: każda sprzedaż to strata.'
FROM raw.products
UNION ALL
SELECT 'raw', 'orders', 'shipping_cost >= 0',
       count(*) FILTER (WHERE shipping_cost < 0), 'FAIL',
       'Ujemny koszt dostawy.'
FROM raw.orders
UNION ALL
SELECT 'raw', 'orders', 'order_date nie z przyszłości',
       count(*) FILTER (WHERE order_date > now()), 'FAIL',
       'Zamówienie z datą z przyszłości: błąd zegara lub strefy czasowej.'
FROM raw.orders
UNION ALL
SELECT 'raw', 'customers', 'registered_at nie z przyszłości',
       count(*) FILTER (WHERE registered_at > now()), 'FAIL',
       'Rejestracja z datą z przyszłości.'
FROM raw.customers

-- ---------- staging ----------
UNION ALL
SELECT 'staging', 'order_items', 'quantity > 0, unit_price > 0, rabat 0-100',
       count(*) FILTER (WHERE quantity <= 0 OR unit_price <= 0
                           OR discount_pct NOT BETWEEN 0 AND 100), 'FAIL',
       'Po czyszczeniu każda pozycja musi mieć sensowną ilość, cenę i rabat.'
FROM staging.order_items
UNION ALL
SELECT 'staging', 'orders', 'status z listy',
       count(*) FILTER (WHERE status NOT IN ('delivered', 'shipped', 'cancelled', 'returned')), 'FAIL',
       'Nieznany status: zamówienie nie zostanie poprawnie policzone jako sprzedaż.'
FROM staging.orders
UNION ALL
SELECT 'staging', 'orders', 'order_date nie z przyszłości',
       count(*) FILTER (WHERE order_date > now()), 'FAIL',
       'Zamówienie z datą z przyszłości.'
FROM staging.orders
UNION ALL
SELECT 'staging', 'orders', 'shipping_cost >= 0',
       count(*) FILTER (WHERE shipping_cost < 0), 'FAIL',
       'Ujemny koszt dostawy.'
FROM staging.orders
UNION ALL
SELECT 'staging', 'orders', 'zamówienie po rejestracji klienta', count(*), 'WARN',
       'Klient zamówił, zanim założył konto: podejrzana data rejestracji lub zamówienia.'
FROM staging.orders o
JOIN staging.customers c ON c.customer_id = o.customer_id
WHERE o.order_date < c.registered_at
UNION ALL
SELECT 'staging', 'customers', 'wiek klienta od 16 do 100 lat',
       count(*) FILTER (WHERE birth_date > current_date - INTERVAL '16 years'
                           OR birth_date < current_date - INTERVAL '100 years'), 'WARN',
       'Nieprawdopodobny wiek: data urodzenia źle odczytana albo wpisana.'
FROM staging.customers

-- ---------- dw: miary w fakcie ----------
UNION ALL
SELECT 'dw', 'fact_sales', 'revenue >= 0 i rabat nie większy niż brutto',
       count(*) FILTER (WHERE revenue < 0 OR discount_amount > gross_amount), 'FAIL',
       'Ujemny przychód zaniża sprzedaż w raportach.'
FROM dw.fact_sales
UNION ALL
SELECT 'dw', 'fact_sales', 'brutto - rabat = przychód i przychód - koszt = zysk',
       count(*) FILTER (WHERE gross_amount - discount_amount <> revenue
                           OR revenue - cost <> profit), 'FAIL',
       'Miary muszą się sumować, inaczej KPI w Power BI nie będą spójne.'
FROM dw.fact_sales
UNION ALL
SELECT 'dw', 'fact_sales', 'profit >= 0',
       count(*) FILTER (WHERE profit < 0), 'WARN',
       'Sprzedaż poniżej kosztu, zwykle przez duży rabat. Możliwe biznesowo, warto obserwować.'
FROM dw.fact_sales
UNION ALL
SELECT 'dw', 'fact_sales', 'cena sprzedaży 50-150% ceny katalogowej', count(*), 'WARN',
       'Cena w pozycji bardzo różna od katalogowej: możliwa literówka w cenie.'
FROM dw.fact_sales f
JOIN dw.dim_product p ON p.product_key = f.product_key
WHERE f.unit_price NOT BETWEEN p.list_price * 0.5 AND p.list_price * 1.5

) t;

-- Wyniki tego pliku z bieżącego przebiegu
SELECT layer, table_name, test_name, failed_rows, status
FROM quality.v_dq_latest
WHERE test_category = 'zakres'
ORDER BY result_id;
