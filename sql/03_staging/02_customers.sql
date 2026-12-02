-- =============================================
-- Projekt: E-commerce Data Warehouse
-- Krok 6b: staging - klienci
-- Uruchamiać w bazie: ecommerce_dw (całość: F5)
--
-- DQ: e-maile WIELKIMI literami / ze spacją / NULL,
--       telefony w różnych formatach, płeć 'k'/'m'/NULL,
--       data urodzenia jako tekst w 3 formatach + pusty tekst + NULL
-- =============================================

DROP TABLE IF EXISTS staging.customers;

CREATE TABLE staging.customers (
  customer_id    INT          PRIMARY KEY,
  first_name     VARCHAR(100) NOT NULL,
  last_name      VARCHAR(100) NOT NULL,
  email          VARCHAR(200),            -- NULL = klient nie podał (nie zgadujemy)
  phone          CHAR(9),                 -- zawsze 9 cyfr, np. 601234567
  gender         CHAR(1)      NOT NULL CHECK (gender IN ('K', 'M')),
  is_gender_estimated BOOLEAN NOT NULL,   -- TRUE = płeć odgadnięta z imienia
  birth_date     DATE,                    -- prawdziwa data, NULL = brak
  registered_at  TIMESTAMP    NOT NULL,
  _loaded_at     TIMESTAMP    NOT NULL DEFAULT now()
);

INSERT INTO staging.customers (customer_id, first_name, last_name, email, phone,
                               gender, is_gender_estimated, birth_date, registered_at)
WITH c AS (
  SELECT
    r.*,
    -- regexp_replace(tekst, wzorzec, zamiennik, 'g'):
    -- '[^0-9]' = "każdy znak, który NIE jest cyfrą", zamieniamy go na nic.
    -- '+48 601 234 567' -> '48601234567', '601-234-567' -> '601234567'
    regexp_replace(r.phone, '[^0-9]', '', 'g') AS phone_digits,
    trim(r.birth_date) AS bd
  FROM raw.customers r
)
SELECT
  customer_id,
  trim(first_name),
  trim(last_name),

  -- e-mail: bez spacji, małymi literami; pusty tekst zamieniamy na NULL
  NULLIF(lower(trim(email)), ''),

  -- telefon: 9 cyfr zostawiamy, 11 cyfr zaczynających się od 48 -> obcinamy kierunkowy
  CASE WHEN length(phone_digits) = 9                             THEN phone_digits
       WHEN length(phone_digits) = 11 AND phone_digits LIKE '48%' THEN substr(phone_digits, 3)
       ELSE NULL END,

  -- płeć: 'k' -> 'K', 'm' -> 'M'.
  -- Brak płci: zgadujemy z imienia. Polskie imiona żeńskie kończą się na "a"
  -- (Anna, Zofia), męskie zwykle nie (Piotr, Antoni). right(tekst, 1) = ostatnia litera.
  CASE WHEN upper(trim(gender)) IN ('K', 'M')       THEN upper(trim(gender))
       WHEN lower(right(trim(first_name), 1)) = 'a' THEN 'K'
       ELSE 'M' END,
  upper(trim(gender)) IS DISTINCT FROM 'K'
    AND upper(trim(gender)) IS DISTINCT FROM 'M',   -- TRUE, gdy płeć była pusta lub dziwna

  -- data urodzenia: rozpoznajemy format po "kształcie" tekstu
  -- (w LIKE znak _ oznacza dokładnie jeden dowolny znak)
  -- i dla każdego formatu mówimy to_date(), jak ma go czytać
  CASE WHEN bd LIKE '____-__-__' THEN to_date(bd, 'YYYY-MM-DD')
       WHEN bd LIKE '__.__.____' THEN to_date(bd, 'DD.MM.YYYY')
       WHEN bd LIKE '__/__/____' THEN to_date(bd, 'DD/MM/YYYY')
       ELSE NULL END,                       -- '' i NULL -> NULL

  registered_at
FROM c;


-- Szybki podgląd: rozkład płci (ile odgadniętych) i ile dat urodzenia udało się odczytać
SELECT gender,
       count(*) FILTER (WHERE is_gender_estimated) AS plec_odgadnieta,
       count(*)                                    AS klientow,
       count(birth_date)                           AS z_data_urodzenia,
       min(birth_date)                             AS najstarszy,
       max(birth_date)                             AS najmlodszy
FROM staging.customers
GROUP BY gender
ORDER BY gender;
