-- =============================================
-- Projekt: E-commerce Data Warehouse
-- Krok 10.1: dw - segmentacja klientów RFM (3 grupy)
-- Uruchamiać w bazie: ecommerce_dw (całość: F5)
-- Wymaga: 00-05 (dim_customer i fact_sales muszą istnieć)
--
-- RFM ocenia klienta po trzech liczbach z jego historii zakupów:
--   R (Recency)   - ile dni minęło od ostatniego zakupu (mniej = lepiej),
--   F (Frequency) - ile zamówień złożył (więcej = lepiej),
--   M (Monetary)  - ile w sumie wydał (więcej = lepiej).
--
-- Każda liczba dostaje ocenę 1-3 (3 = najlepsza trzecia część klientów).
-- Suma ocen (3-9) dzieli klientów na 3 grupy:
--   7-9 'Najlepsi', 5-6 'Średni', 3-4 'Uśpieni'.
-- Klienci bez żadnej sprzedaży (i członek "nieznany") dostają 'Bez zakupów'.
--
-- Liczymy tylko sprzedaż (is_sale = TRUE), tak jak miary w Power BI.
-- Wynik zapisujemy jako kolumny w dim_customer, dzięki czemu w Power BI
-- segment jest zwykłym polem klienta (filtr, oś wykresu, legenda).
-- Uwaga: to stan na dzień ładowania (jak age_group). Po kolejnym
-- przeładowaniu klient może przejść do innej grupy.
-- =============================================

-- 1. Nowe kolumny w wymiarze klienta.
--    00_reset.sql usuwa dim_customer, a 02 tworzy ją od nowa bez tych kolumn,
--    więc przy każdym pełnym przeładowaniu dodajemy je tutaj.
ALTER TABLE dw.dim_customer
  ADD COLUMN IF NOT EXISTS last_order_date    DATE,
  ADD COLUMN IF NOT EXISTS recency_days       INT,
  ADD COLUMN IF NOT EXISTS frequency          INT,
  ADD COLUMN IF NOT EXISTS monetary           NUMERIC(12,2),
  ADD COLUMN IF NOT EXISTS r_score            SMALLINT,
  ADD COLUMN IF NOT EXISTS f_score            SMALLINT,
  ADD COLUMN IF NOT EXISTS m_score            SMALLINT,
  ADD COLUMN IF NOT EXISTS rfm_score          SMALLINT,
  ADD COLUMN IF NOT EXISTS rfm_segment        VARCHAR(20) NOT NULL DEFAULT 'Bez zakupów',
  ADD COLUMN IF NOT EXISTS rfm_segment_order  SMALLINT    NOT NULL DEFAULT 4;  -- do sortowania w Power BI

-- 2. Obliczenie RFM i zapis do dim_customer
WITH ref AS (
  -- Dzień analizy: dzień po ostatniej sprzedaży w danych.
  -- Nie bierzemy dzisiejszej daty, bo dane kończą się na 2025 roku
  -- i wtedy wszyscy klienci wyglądaliby na "dawno nieaktywnych".
  SELECT max(d.full_date) + 1 AS ref_date
  FROM dw.fact_sales f
  JOIN dw.dim_date d USING (date_key)
  WHERE f.is_sale
),
base AS (
  -- R, F, M dla każdego klienta, który coś kupił
  SELECT
    f.customer_key,
    max(d.full_date)                      AS last_order_date,
    (SELECT ref_date FROM ref) - max(d.full_date) AS recency_days,   -- data - data = liczba dni
    count(DISTINCT f.order_id)            AS frequency,
    sum(f.revenue)                        AS monetary
  FROM dw.fact_sales f
  JOIN dw.dim_date d USING (date_key)
  WHERE f.is_sale
    AND f.customer_key <> -1
  GROUP BY f.customer_key
),
scored AS (
  -- NTILE(3) dzieli posortowanych klientów na 3 równe części: 1, 2, 3.
  -- Sortujemy tak, żeby najlepsza trzecia część dostała 3:
  --   R: najpierw ci z NAJWIĘKSZĄ liczbą dni (najdawniej kupili) -> 1
  --   F i M: najpierw ci z najmniejszą wartością -> 1
  -- customer_key na końcu rozstrzyga remisy zawsze tak samo.
  SELECT
    b.*,
    NTILE(3) OVER (ORDER BY recency_days DESC, customer_key) AS r_score,
    NTILE(3) OVER (ORDER BY frequency    ASC,  customer_key) AS f_score,
    NTILE(3) OVER (ORDER BY monetary     ASC,  customer_key) AS m_score
  FROM base b
)
UPDATE dw.dim_customer c
SET last_order_date   = s.last_order_date,
    recency_days      = s.recency_days,
    frequency         = s.frequency,
    monetary          = s.monetary,
    r_score           = s.r_score,
    f_score           = s.f_score,
    m_score           = s.m_score,
    rfm_score         = s.r_score + s.f_score + s.m_score,
    rfm_segment       = CASE WHEN s.r_score + s.f_score + s.m_score >= 7 THEN 'Najlepsi'
                             WHEN s.r_score + s.f_score + s.m_score >= 5 THEN 'Średni'
                             ELSE 'Uśpieni' END,
    rfm_segment_order = CASE WHEN s.r_score + s.f_score + s.m_score >= 7 THEN 1
                             WHEN s.r_score + s.f_score + s.m_score >= 5 THEN 2
                             ELSE 3 END
FROM scored s
WHERE c.customer_key = s.customer_key;


-- Podgląd: segmenty, liczba klientów i średnie R, F, M
SELECT rfm_segment,
       count(*)                     AS klientow,
       round(avg(recency_days))     AS sr_dni_od_zakupu,
       round(avg(frequency), 1)     AS sr_zamowien,
       round(avg(monetary), 2)      AS sr_wydatki,
       sum(monetary)                AS przychod
FROM dw.dim_customer
GROUP BY rfm_segment, rfm_segment_order
ORDER BY rfm_segment_order;
