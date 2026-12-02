-- =============================================
-- Projekt: E-commerce Data Warehouse
-- Krok 6a: staging - kategorie i produkty
-- Uruchamiać w bazie: ecommerce_dw (całość: F5)
--
-- Zasada warstwy staging:
--   * czytamy TYLKO z raw (nigdy ze source),
--   * każda tabela ma porządne typy, klucz główny i NOT NULL tam,
--     gdzie brak wartości jest błędem,
--   * pełne przeładowanie: DROP + CREATE + INSERT, więc skrypt można
--     uruchamiać wiele razy.
-- =============================================


-- =============================================
-- 1. KATEGORIE
-- DQ: 'elektronika' (mała litera), 'Moda ' (spacja na końcu)
-- =============================================
DROP TABLE IF EXISTS staging.categories;

CREATE TABLE staging.categories (
  category_id      INT          PRIMARY KEY,
  category_name    VARCHAR(100) NOT NULL,
  parent_category  VARCHAR(100) NOT NULL,
  _loaded_at       TIMESTAMP    NOT NULL DEFAULT now()   -- wypełni się samo
);

INSERT INTO staging.categories (category_id, category_name, parent_category)
SELECT
  category_id,
  trim(category_name),
  -- trim() usuwa spacje z początku i końca,
  -- potem: pierwsza litera wielka + reszta małymi ('elektronika' -> 'Elektronika').
  -- Nie używamy initcap(), bo zrobiłby 'Dom I Ogród'.
  upper(left(trim(parent_category), 1)) || lower(substr(trim(parent_category), 2))
FROM raw.categories;


-- =============================================
-- 2. PRODUKTY
-- DQ: marka WIELKIMI literami (ADIDAS), brak marki (NULL),
--       brak kosztu zakupu (NULL) w kilku produktach
-- =============================================
DROP TABLE IF EXISTS staging.products;

CREATE TABLE staging.products (
  product_id         INT           PRIMARY KEY,
  product_name       VARCHAR(200)  NOT NULL,
  category_id        INT           NOT NULL,
  brand              VARCHAR(100)  NOT NULL,
  unit_price         NUMERIC(10,2) NOT NULL,
  unit_cost          NUMERIC(10,2) NOT NULL,
  is_cost_estimated  BOOLEAN       NOT NULL,   -- TRUE = koszt wyliczony przez nas, nie ze źródła
  created_at         TIMESTAMP,
  _loaded_at         TIMESTAMP     NOT NULL DEFAULT now()
);

INSERT INTO staging.products (product_id, product_name, category_id, brand,
                              unit_price, unit_cost, is_cost_estimated, created_at)
WITH brand_counts AS (
  -- Ile razy występuje każdy zapis marki: 'Adidas' 8, 'ADIDAS' 1 ...
  SELECT brand, count(*) AS cnt
  FROM raw.products
  WHERE brand IS NOT NULL
  GROUP BY brand
),
brand_spelling AS (
  -- Słownik poprawnej pisowni: dla każdej marki (bez względu na wielkość liter)
  -- zostawiamy JEDEN zapis - ten najczęstszy.
  -- DISTINCT ON (lower(brand)) = "jeden wiersz na każdą wartość lower(brand)",
  -- a który to wiersz, decyduje ORDER BY: najpierw najwięcej wystąpień,
  -- przy remisie zapis, który NIE jest samymi wielkimi literami (Spokey, nie SPOKEY).
  -- Dzięki temu 'HP', 'LEGO', 'JBL' zostają wielkimi literami - tak je zapisuje sklep.
  SELECT DISTINCT ON (lower(brand))
         lower(brand) AS brand_key,
         brand        AS brand_ok
  FROM brand_counts
  ORDER BY lower(brand), cnt DESC, (brand = upper(brand))
),
category_cost_ratio AS (
  -- Średni stosunek koszt/cena w każdej kategorii (np. 0.60 = koszt to 60% ceny).
  -- Użyjemy go, żeby oszacować brakujący koszt.
  SELECT category_id, avg(unit_cost / unit_price) AS cost_ratio
  FROM raw.products
  WHERE unit_cost IS NOT NULL
  GROUP BY category_id
)
SELECT
  p.product_id,
  trim(p.product_name),
  p.category_id,
  -- COALESCE(a, b) zwraca pierwszą wartość, która nie jest NULL
  COALESCE(b.brand_ok, 'Nieznana'),
  p.unit_price,
  COALESCE(p.unit_cost, round(p.unit_price * r.cost_ratio, 2)),
  p.unit_cost IS NULL,                 -- wynik porównania to TRUE/FALSE
  p.created_at
FROM raw.products p
LEFT JOIN brand_spelling      b ON b.brand_key  = lower(p.brand)
LEFT JOIN category_cost_ratio r ON r.category_id = p.category_id;


-- Szybki podgląd: marki po czyszczeniu (nie powinno być par ADIDAS / Adidas)
SELECT brand, count(*) AS produktow
FROM staging.products
GROUP BY brand
ORDER BY brand;
