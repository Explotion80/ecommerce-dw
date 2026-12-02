-- =============================================
-- Projekt: E-commerce Data Warehouse
-- Krok 6f: kontrola staging
-- Uruchamiać po plikach 01-05. Każde zapytanie zaznacz i uruchom
-- osobno (F5), bo pgAdmin pokazuje wynik tylko ostatniego.
-- =============================================


-- =============================================
-- A. Bilans wierszy: raw = staging + odrzucone
-- Kolumna "zgadza_sie" musi mieć wszędzie TRUE.
-- =============================================
WITH counts AS (
  SELECT 'categories' AS tabela,
         (SELECT count(*) FROM raw.categories)     AS raw,
         (SELECT count(*) FROM staging.categories) AS staging
  UNION ALL SELECT 'products',
         (SELECT count(*) FROM raw.products),    (SELECT count(*) FROM staging.products)
  UNION ALL SELECT 'customers',
         (SELECT count(*) FROM raw.customers),   (SELECT count(*) FROM staging.customers)
  UNION ALL SELECT 'addresses',
         (SELECT count(*) FROM raw.addresses),   (SELECT count(*) FROM staging.addresses)
  UNION ALL SELECT 'orders',
         (SELECT count(*) FROM raw.orders),      (SELECT count(*) FROM staging.orders)
  UNION ALL SELECT 'order_items',
         (SELECT count(*) FROM raw.order_items), (SELECT count(*) FROM staging.order_items)
)
SELECT
  c.tabela,
  c.raw,
  c.staging,
  (SELECT count(*) FROM staging.rejected_rows r WHERE r.table_name = c.tabela) AS odrzucone,
  c.raw = c.staging
        + (SELECT count(*) FROM staging.rejected_rows r WHERE r.table_name = c.tabela) AS zgadza_sie
FROM counts c;


-- =============================================
-- B. Ile wierszy poprawiła każda reguła
-- Porównujemy wiersz z raw z tym samym wierszem w staging (JOIN po id).
-- a IS DISTINCT FROM b = "a jest różne od b", ale działa też z NULL
-- (zwykłe a <> b przy NULL daje NULL, a nie TRUE).
-- Uwaga: w raw kolumna birth_date jest tekstem, więc porównujemy
-- tylko to, czy dało się odczytać datę.
-- =============================================
SELECT 'categories' AS tabela, 'kategoria nadrzędna: wielkość liter / spacje' AS regula, count(*) AS poprawionych
FROM raw.categories r JOIN staging.categories s USING (category_id)
WHERE r.parent_category IS DISTINCT FROM s.parent_category
UNION ALL
SELECT 'products', 'marka: ujednolicona pisownia', count(*)
FROM raw.products r JOIN staging.products s USING (product_id)
WHERE r.brand IS NOT NULL AND r.brand <> s.brand
UNION ALL
SELECT 'products', 'marka: brak -> Nieznana', count(*)
FROM raw.products WHERE brand IS NULL
UNION ALL
SELECT 'products', 'koszt zakupu: oszacowany', count(*)
FROM staging.products WHERE is_cost_estimated
UNION ALL
SELECT 'customers', 'e-mail: małe litery / bez spacji', count(*)
FROM raw.customers r JOIN staging.customers s USING (customer_id)
WHERE r.email IS DISTINCT FROM s.email
UNION ALL
SELECT 'customers', 'telefon: ujednolicony do 9 cyfr', count(*)
FROM raw.customers r JOIN staging.customers s USING (customer_id)
WHERE r.phone IS DISTINCT FROM s.phone
UNION ALL
SELECT 'customers', 'płeć: k/m -> K/M', count(*)
FROM raw.customers r JOIN staging.customers s USING (customer_id)
WHERE r.gender IS DISTINCT FROM s.gender AND NOT s.is_gender_estimated
UNION ALL
SELECT 'customers', 'płeć: brak -> odgadnięta z imienia', count(*)
FROM staging.customers WHERE is_gender_estimated
UNION ALL
SELECT 'customers', 'data urodzenia: tekst -> DATE (inny format niż RRRR-MM-DD)', count(*)
FROM raw.customers r JOIN staging.customers s USING (customer_id)
WHERE s.birth_date IS NOT NULL AND r.birth_date NOT LIKE '____-__-__'
UNION ALL
SELECT 'customers', 'data urodzenia: pusta / brak -> NULL', count(*)
FROM staging.customers WHERE birth_date IS NULL
UNION ALL
SELECT 'addresses', 'miasto: wielkość liter / spacje', count(*)
FROM raw.addresses r JOIN staging.addresses s USING (address_id)
WHERE r.city IS DISTINCT FROM s.city
UNION ALL
SELECT 'addresses', 'kod pocztowy: dodany myślnik', count(*)
FROM raw.addresses r JOIN staging.addresses s USING (address_id)
WHERE r.postal_code IS DISTINCT FROM s.postal_code
UNION ALL
SELECT 'addresses', 'województwo: ujednolicony zapis', count(*)
FROM raw.addresses r JOIN staging.addresses s USING (address_id)
WHERE r.voivodeship IS NOT NULL AND r.voivodeship <> s.voivodeship
UNION ALL
SELECT 'addresses', 'województwo: brak -> uzupełnione z miasta', count(*)
FROM raw.addresses WHERE voivodeship IS NULL
UNION ALL
SELECT 'addresses', 'kraj: PL / Poland -> Polska', count(*)
FROM raw.addresses r JOIN staging.addresses s USING (address_id)
WHERE r.country IS DISTINCT FROM s.country
UNION ALL
SELECT 'orders', 'status: wielkość liter / spacje', count(*)
FROM raw.orders r JOIN staging.orders s USING (order_id)
WHERE r.status IS DISTINCT FROM s.status
UNION ALL
SELECT 'orders', 'płatność: BLIK -> blik, brak -> nieznana', count(*)
FROM raw.orders r JOIN staging.orders s USING (order_id)
WHERE r.payment_method IS DISTINCT FROM s.payment_method
UNION ALL
SELECT 'orders', 'adres dostawy: brak -> adres główny', count(*)
FROM staging.orders WHERE is_address_estimated
UNION ALL
SELECT 'orders', 'koszt dostawy: brak -> wyliczony', count(*)
FROM staging.orders WHERE is_shipping_estimated
UNION ALL
SELECT 'order_items', 'cena: brak -> cena z katalogu', count(*)
FROM staging.order_items WHERE is_price_estimated
UNION ALL
SELECT 'order_items', 'rabat > 100% -> 0', count(*)
FROM staging.order_items WHERE is_discount_fixed
UNION ALL
SELECT 'order_items', 'ODRZUCONE: ' || reason, count(*)
FROM staging.rejected_rows WHERE table_name = 'order_items'
GROUP BY reason
ORDER BY 1, 2;   -- ORDER BY na końcu UNION ALL sortuje cały wynik


-- =============================================
-- C. Testy "czy problemy jakości danych zniknęły" - w kolumnie "bledow" mają być same zera
-- =============================================
SELECT 'e-mail z wielkimi literami lub spacją' AS test, count(*) AS bledow
FROM staging.customers WHERE email <> lower(trim(email))
UNION ALL
SELECT 'telefon nie ma 9 cyfr', count(*)
FROM staging.customers WHERE phone !~ '^[0-9]{9}$'
UNION ALL
SELECT 'kod pocztowy nie ma formatu 00-000', count(*)
FROM staging.addresses WHERE postal_code !~ '^[0-9]{2}-[0-9]{3}$'
UNION ALL
SELECT 'więcej niż 16 województw', greatest(count(DISTINCT voivodeship) - 16, 0)
FROM staging.addresses
UNION ALL
SELECT 'kraj inny niż Polska', count(*)
FROM staging.addresses WHERE country <> 'Polska'
UNION ALL
SELECT 'status spoza listy', count(*)
FROM staging.orders WHERE status NOT IN ('delivered', 'shipped', 'cancelled', 'returned')
UNION ALL
SELECT 'zamówienie bez adresu w staging.addresses', count(*)
FROM staging.orders o LEFT JOIN staging.addresses a USING (address_id)
WHERE a.address_id IS NULL
UNION ALL
SELECT 'pozycja z produktem spoza katalogu', count(*)
FROM staging.order_items i LEFT JOIN staging.products p USING (product_id)
WHERE p.product_id IS NULL;
