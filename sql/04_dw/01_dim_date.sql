-- =============================================
-- Projekt: E-commerce Data Warehouse
-- Krok 7.1: dw - wymiar daty (kalendarz)
-- Uruchamiać w bazie: ecommerce_dw (całość: F5)
-- Wymaga: 00_reset.sql
--
-- Kalendarz NIE pochodzi ze źródła. Generujemy go sami: jeden wiersz
-- na każdy dzień, od 1 stycznia roku pierwszego zamówienia do
-- 31 grudnia roku ostatniego zamówienia. Bez dziur, nawet jeśli
-- w jakiś dzień nikt nic nie kupił (Power BI tego wymaga, żeby
-- tabelę można było oznaczyć jako "tabela dat").
-- =============================================

CREATE TABLE dw.dim_date (
  date_key       INT          PRIMARY KEY,   -- np. 20240315 (RRRRMMDD)
  full_date      DATE         NOT NULL UNIQUE,
  year           INT          NOT NULL,
  quarter        INT          NOT NULL,      -- 1-4
  quarter_name   CHAR(2)      NOT NULL,      -- 'Q1'
  month          INT          NOT NULL,      -- 1-12
  month_name     VARCHAR(20)  NOT NULL,      -- 'Styczeń'
  month_short    CHAR(3)      NOT NULL,      -- 'Sty'
  year_month     CHAR(7)      NOT NULL,      -- '2024-01' (łatwe sortowanie)
  iso_week       INT          NOT NULL,      -- numer tygodnia wg ISO (tydzień od poniedziałku)
  day_of_month   INT          NOT NULL,      -- 1-31
  day_of_week    INT          NOT NULL,      -- 1 = poniedziałek ... 7 = niedziela
  day_name       VARCHAR(20)  NOT NULL,      -- 'Poniedziałek'
  is_weekend     BOOLEAN      NOT NULL
);

INSERT INTO dw.dim_date
WITH range AS (
  -- zakres kalendarza: pełne lata, w których są zamówienia
  SELECT date_trunc('year', min(order_date))::date                              AS first_day,
         (date_trunc('year', max(order_date)) + INTERVAL '1 year - 1 day')::date AS last_day
  FROM staging.orders
),
days AS (
  -- generate_series(od, do, krok) tworzy wiersz dla każdego dnia
  SELECT d::date AS d
  FROM range, generate_series(range.first_day, range.last_day, INTERVAL '1 day') AS d
)
SELECT
  -- klucz daty: 2024-03-15 -> 20240315 (to_char zamienia datę na tekst wg wzorca)
  to_char(d, 'YYYYMMDD')::int,
  d,
  extract(year    FROM d)::int,
  extract(quarter FROM d)::int,
  'Q' || extract(quarter FROM d),
  extract(month   FROM d)::int,
  -- Polskie nazwy bierzemy z tablicy (ARRAY[...])[numer].
  -- Nie używamy to_char(d, 'TMMonth'), bo wynik zależy od ustawień
  -- językowych serwera i u kogoś innego mógłby wyjść 'January'.
  (ARRAY['Styczeń','Luty','Marzec','Kwiecień','Maj','Czerwiec','Lipiec',
         'Sierpień','Wrzesień','Październik','Listopad','Grudzień'])[extract(month FROM d)],
  (ARRAY['Sty','Lut','Mar','Kwi','Maj','Cze','Lip','Sie','Wrz','Paź','Lis','Gru'])[extract(month FROM d)],
  to_char(d, 'YYYY-MM'),
  extract(week    FROM d)::int,
  extract(day     FROM d)::int,
  extract(isodow  FROM d)::int,              -- isodow: poniedziałek = 1, niedziela = 7
  (ARRAY['Poniedziałek','Wtorek','Środa','Czwartek','Piątek','Sobota','Niedziela'])[extract(isodow FROM d)],
  extract(isodow  FROM d) IN (6, 7)          -- sobota lub niedziela -> TRUE
FROM days;


-- Szybki podgląd: 2 lata = 731 dni (2024 był przestępny), 2 x 12 miesięcy
SELECT year, count(*) AS dni, count(DISTINCT month) AS miesiecy,
       count(*) FILTER (WHERE is_weekend) AS dni_weekendowych,
       min(full_date) AS od, max(full_date) AS do_
FROM dw.dim_date
GROUP BY year
ORDER BY year;
