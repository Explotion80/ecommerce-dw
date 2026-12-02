-- =============================================
-- Projekt: E-commerce Data Warehouse
-- Krok 6c: staging - adresy dostawy
-- Uruchamiać w bazie: ecommerce_dw (całość: F5)
--
-- DQ: miasto WIELKIMI / małymi literami / ze spacjami,
--       kod pocztowy bez myślnika (00950),
--       województwo MAZOWIECKIE / Mazowieckie / 'woj. mazowieckie' /
--       ze spacją / NULL,
--       kraj 'PL' / 'Poland' zamiast 'Polska'
-- =============================================

DROP TABLE IF EXISTS staging.addresses;

CREATE TABLE staging.addresses (
  address_id   INT          PRIMARY KEY,
  customer_id  INT          NOT NULL,
  street       VARCHAR(200) NOT NULL,
  city         VARCHAR(100) NOT NULL,
  postal_code  CHAR(6)      NOT NULL,   -- format 00-950
  voivodeship  VARCHAR(50)  NOT NULL,
  country      VARCHAR(50)  NOT NULL,
  _loaded_at   TIMESTAMP    NOT NULL DEFAULT now()
);

INSERT INTO staging.addresses (address_id, customer_id, street, city, postal_code,
                               voivodeship, country)
WITH a AS (
  -- Etap 1: czyścimy każdą kolumnę osobno
  SELECT
    address_id,
    customer_id,
    trim(street) AS street,

    -- initcap(): każde słowo od wielkiej litery ('bielsko-biała' -> 'Bielsko-Biała')
    initcap(trim(city)) AS city,

    -- kod pocztowy: 5 znaków bez myślnika -> wstawiamy myślnik po 2. znaku
    CASE WHEN trim(postal_code) LIKE '__-___' THEN trim(postal_code)
         WHEN length(trim(postal_code)) = 5   THEN left(trim(postal_code), 2) || '-' || right(trim(postal_code), 3)
         END AS postal_code,

    -- województwo: małe litery, bez 'woj.', bez spacji
    -- (czytaj od środka: lower -> replace -> trim)
    trim(replace(lower(voivodeship), 'woj.', '')) AS voivodeship,

    CASE WHEN upper(trim(country)) IN ('PL', 'POLAND', 'POLSKA') THEN 'Polska'
         ELSE trim(country) END AS country
  FROM raw.addresses
),
city_voivodeship AS (
  -- Etap 2: słownik miasto -> województwo zbudowany z adresów, gdzie
  -- województwo jest podane. mode() zwraca wartość najczęstszą w grupie.
  -- Posłuży do uzupełnienia brakującego województwa.
  SELECT city,
         mode() WITHIN GROUP (ORDER BY voivodeship) AS voivodeship
  FROM a
  WHERE voivodeship IS NOT NULL
  GROUP BY city
)
SELECT
  a.address_id,
  a.customer_id,
  a.street,
  a.city,
  a.postal_code,
  COALESCE(a.voivodeship, cv.voivodeship, 'nieznane'),
  a.country
FROM a
LEFT JOIN city_voivodeship cv ON cv.city = a.city;


-- Szybki podgląd: powinno być dokładnie 16 województw, każde w jednym zapisie
SELECT voivodeship, count(*) AS adresow
FROM staging.addresses
GROUP BY voivodeship
ORDER BY voivodeship;
