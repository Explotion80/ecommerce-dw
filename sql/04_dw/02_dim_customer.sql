-- =============================================
-- Projekt: E-commerce Data Warehouse
-- Krok 7.2: dw - wymiar klienta
-- Uruchamiać w bazie: ecommerce_dw (całość: F5)
-- Wymaga: 00_reset.sql
--
-- Klucz zastępczy (surrogate key): customer_key to NASZ numer klienta
-- w hurtowni, nadawany automatycznie (SERIAL). Numer ze sklepu
-- (customer_id) zostaje obok jako zwykła kolumna.
-- =============================================

CREATE TABLE dw.dim_customer (
  customer_key         SERIAL       PRIMARY KEY,   -- klucz zastępczy: 1, 2, 3 ...
  customer_id          INT          NOT NULL UNIQUE, -- klucz naturalny ze sklepu
  first_name           VARCHAR(100) NOT NULL,
  last_name            VARCHAR(100) NOT NULL,
  full_name            VARCHAR(201) NOT NULL,
  email                VARCHAR(200),
  gender               CHAR(1)      NOT NULL,       -- K / M
  gender_name          VARCHAR(20)  NOT NULL,       -- 'Kobieta' / 'Mężczyzna' (do wykresów)
  is_gender_estimated  BOOLEAN      NOT NULL,
  birth_date           DATE,
  age_group            VARCHAR(20)  NOT NULL,       -- '25-34', 'Nieznana' ...
  registered_date      DATE         NOT NULL
);

-- Członek "nieznany" (unknown member) z kluczem -1.
-- Jeśli w przyszłości pozycja sprzedaży wskaże klienta, którego nie ma
-- w wymiarze, przypiszemy ją do -1, zamiast ją zgubić.
-- SERIAL zaczyna od 1, więc -1 nigdy nie zderzy się z prawdziwym klientem.
INSERT INTO dw.dim_customer (customer_key, customer_id, first_name, last_name, full_name,
                             email, gender, gender_name, is_gender_estimated,
                             birth_date, age_group, registered_date)
VALUES (-1, -1, 'Nieznany', 'Nieznany', 'Nieznany klient',
        NULL, 'M', 'Nieznana', TRUE, NULL, 'Nieznana', DATE '1900-01-01');
-- gender to 'M' tylko dlatego, że kolumna nie może być pusta;
-- w raportach używamy gender_name, które mówi 'Nieznana'.

INSERT INTO dw.dim_customer (customer_id, first_name, last_name, full_name,
                             email, gender, gender_name, is_gender_estimated,
                             birth_date, age_group, registered_date)
SELECT
  customer_id,
  first_name,
  last_name,
  first_name || ' ' || last_name,
  email,
  gender,
  CASE gender WHEN 'K' THEN 'Kobieta' ELSE 'Mężczyzna' END,
  is_gender_estimated,
  birth_date,
  -- grupa wiekowa: wiek liczony na dziś.
  -- age(data) zwraca okres "x lat y miesięcy", extract(year ...) bierze same lata.
  CASE WHEN birth_date IS NULL                                  THEN 'Nieznana'
       WHEN extract(year FROM age(birth_date)) < 25             THEN '18-24'
       WHEN extract(year FROM age(birth_date)) < 35             THEN '25-34'
       WHEN extract(year FROM age(birth_date)) < 45             THEN '35-44'
       WHEN extract(year FROM age(birth_date)) < 55             THEN '45-54'
       ELSE '55+' END,
  registered_at::date
FROM staging.customers
ORDER BY customer_id;          -- klucze zastępcze nadadzą się w kolejności id


-- Szybki podgląd: klienci w grupach wiekowych
SELECT age_group, count(*) AS klientow
FROM dw.dim_customer
GROUP BY age_group
ORDER BY age_group;
