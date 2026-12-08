-- =============================================
-- Projekt: E-commerce Data Warehouse
-- Krok 7.4: dw - wymiar lokalizacji (adres dostawy)
-- Uruchamiać w bazie: ecommerce_dw (całość: F5)
-- Wymaga: 00_reset.sql
--
-- Lokalizacja to osobny wymiar, a nie część klienta: jeden klient może
-- zamawiać na różne adresy, a nas interesuje, DOKĄD poszła paczka.
-- Jeden wiersz = jeden adres dostawy.
-- =============================================

CREATE TABLE dw.dim_location (
  location_key  SERIAL       PRIMARY KEY,     -- klucz zastępczy
  address_id    INT          NOT NULL UNIQUE, -- klucz naturalny ze sklepu
  street        VARCHAR(200) NOT NULL,
  city          VARCHAR(100) NOT NULL,
  postal_code   CHAR(6)      NOT NULL,
  voivodeship   VARCHAR(50)  NOT NULL,       -- województwo
  country       VARCHAR(50)  NOT NULL
);

-- członek "nieznany" (-1)
INSERT INTO dw.dim_location (location_key, address_id, street, city, postal_code,
                             voivodeship, country)
VALUES (-1, -1, 'Nieznana', 'Nieznane', '00-000', 'nieznane', 'Nieznany');

INSERT INTO dw.dim_location (address_id, street, city, postal_code, voivodeship, country)
SELECT address_id, street, city, postal_code, voivodeship, country
FROM staging.addresses
ORDER BY address_id;


-- Szybki podgląd: adresy w województwach (16 + 'nieznane' z wiersza -1)
SELECT voivodeship, count(*) AS adresow, count(DISTINCT city) AS miast
FROM dw.dim_location
GROUP BY voivodeship
ORDER BY adresow DESC;
