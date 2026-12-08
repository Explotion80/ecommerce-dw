-- =============================================
-- Projekt: E-commerce Data Warehouse
-- Krok 7.6: dw - kontrola hurtowni
-- Uruchamiać w bazie: ecommerce_dw (całość: F5)
-- Wymaga: 00-05
--
-- Jedno zapytanie, jedna tabela wyników (pgAdmin pokazuje tylko wynik
-- ostatniego zapytania, dlatego wszystko jest połączone UNION ALL).
-- Kolumna ok: wszędzie ma być TRUE.
-- =============================================

WITH checks (kontrola, oczekiwane, w_dw) AS (

-- A. Liczba wierszy: staging (+1 za członka "nieznany") = dw
SELECT 'A1 wiersze: pozycje -> fact_sales'   AS kontrola,
       (SELECT count(*) FROM staging.order_items)::numeric AS oczekiwane,
       (SELECT count(*) FROM dw.fact_sales)::numeric      AS w_dw
UNION ALL
SELECT 'A2 wiersze: klienci (+1 nieznany)',
       (SELECT count(*) + 1 FROM staging.customers),
       (SELECT count(*) FROM dw.dim_customer)
UNION ALL
SELECT 'A3 wiersze: produkty (+1 nieznany)',
       (SELECT count(*) + 1 FROM staging.products),
       (SELECT count(*) FROM dw.dim_product)
UNION ALL
SELECT 'A4 wiersze: adresy (+1 nieznany)',
       (SELECT count(*) + 1 FROM staging.addresses),
       (SELECT count(*) FROM dw.dim_location)
UNION ALL
SELECT 'A5 zamówienia z pozycjami',
       (SELECT count(DISTINCT order_id) FROM staging.order_items),
       (SELECT count(DISTINCT order_id) FROM dw.fact_sales)

-- B. Sumy: to samo w staging i w dw
UNION ALL
SELECT 'B1 suma sztuk',
       (SELECT sum(quantity) FROM staging.order_items),
       (SELECT sum(quantity) FROM dw.fact_sales)
UNION ALL
SELECT 'B2 suma przychodu',
       (SELECT sum(round(quantity * unit_price * (1 - discount_pct / 100), 2)) FROM staging.order_items),
       (SELECT sum(revenue) FROM dw.fact_sales)
UNION ALL
SELECT 'B3 brutto - rabat = przychód (wiersze z błędem)',
       0,
       (SELECT count(*) FROM dw.fact_sales WHERE gross_amount - discount_amount <> revenue)
UNION ALL
SELECT 'B4 przychód - koszt = zysk (wiersze z błędem)',
       0,
       (SELECT count(*) FROM dw.fact_sales WHERE revenue - cost <> profit)

-- C. Sieroty: klucz w fakcie, którego nie ma w wymiarze (FOREIGN KEY na to
--    nie pozwoli, ale sprawdzamy, czy klucze nie zostały wyłączone)
UNION ALL
SELECT 'C1 sieroty: data',      0, (SELECT count(*) FROM dw.fact_sales f LEFT JOIN dw.dim_date     d USING (date_key)     WHERE d.date_key     IS NULL)
UNION ALL
SELECT 'C2 sieroty: klient',    0, (SELECT count(*) FROM dw.fact_sales f LEFT JOIN dw.dim_customer d USING (customer_key) WHERE d.customer_key IS NULL)
UNION ALL
SELECT 'C3 sieroty: produkt',   0, (SELECT count(*) FROM dw.fact_sales f LEFT JOIN dw.dim_product  d USING (product_key)  WHERE d.product_key  IS NULL)
UNION ALL
SELECT 'C4 sieroty: lokalizacja', 0, (SELECT count(*) FROM dw.fact_sales f LEFT JOIN dw.dim_location d USING (location_key) WHERE d.location_key IS NULL)

-- D. Ile pozycji trafiło do członka "nieznany" (-1). Na naszych danych 0;
--    więcej niż 0 = w staging pojawił się nowy problem jakości danych.
UNION ALL
SELECT 'D1 pozycje z nieznanym klientem/produktem/adresem',
       0,
       (SELECT count(*) FROM dw.fact_sales
        WHERE customer_key = -1 OR product_key = -1 OR location_key = -1)

)
SELECT kontrola,
       oczekiwane,
       w_dw,
       oczekiwane = w_dw AS ok     -- TRUE = kontrola przeszła
FROM checks
ORDER BY kontrola;
