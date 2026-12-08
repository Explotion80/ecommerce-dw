-- =============================================
-- Projekt: E-commerce Data Warehouse
-- Krok 7.3: dw - wymiar produktu (razem z kategorią)
-- Uruchamiać w bazie: ecommerce_dw (całość: F5)
-- Wymaga: 00_reset.sql
--
-- W staging kategorie i produkty to dwie tabele. W hurtowni łączymy je
-- w jeden wymiar (denormalizacja). Dzięki temu w Power BI jest jedna
-- tabela z hierarchią: Kategoria nadrzędna > Kategoria > Marka > Produkt,
-- i jedna relacja mniej. Tak wygląda klasyczny schemat gwiazdy.
-- =============================================

CREATE TABLE dw.dim_product (
  product_key        SERIAL        PRIMARY KEY,     -- klucz zastępczy
  product_id         INT           NOT NULL UNIQUE, -- klucz naturalny ze sklepu
  product_name       VARCHAR(200)  NOT NULL,
  brand              VARCHAR(100)  NOT NULL,
  category_id        INT           NOT NULL,
  category_name      VARCHAR(100)  NOT NULL,
  parent_category    VARCHAR(100)  NOT NULL,
  list_price         NUMERIC(10,2) NOT NULL,        -- cena katalogowa (dziś)
  unit_cost          NUMERIC(10,2) NOT NULL,        -- koszt zakupu
  is_cost_estimated  BOOLEAN       NOT NULL,
  price_band         VARCHAR(20)   NOT NULL         -- przedział cenowy do analiz
);

-- członek "nieznany" (-1), jak w dim_customer
INSERT INTO dw.dim_product (product_key, product_id, product_name, brand, category_id,
                            category_name, parent_category, list_price, unit_cost,
                            is_cost_estimated, price_band)
VALUES (-1, -1, 'Nieznany produkt', 'Nieznana', -1,
        'Nieznana', 'Nieznana', 0, 0, TRUE, 'Nieznany');

INSERT INTO dw.dim_product (product_id, product_name, brand, category_id,
                            category_name, parent_category, list_price, unit_cost,
                            is_cost_estimated, price_band)
SELECT
  p.product_id,
  p.product_name,
  p.brand,
  p.category_id,
  c.category_name,
  c.parent_category,
  p.unit_price,
  p.unit_cost,
  p.is_cost_estimated,
  CASE WHEN p.unit_price <  100 THEN '0-99 zł'
       WHEN p.unit_price <  500 THEN '100-499 zł'
       WHEN p.unit_price < 2000 THEN '500-1999 zł'
       ELSE '2000+ zł' END
FROM staging.products p
JOIN staging.categories c ON c.category_id = p.category_id   -- zwykły JOIN: każdy produkt ma kategorię
ORDER BY p.product_id;


-- Szybki podgląd: produkty w kategoriach
SELECT parent_category, category_name, count(*) AS produktow
FROM dw.dim_product
GROUP BY parent_category, category_name
ORDER BY parent_category, category_name;
