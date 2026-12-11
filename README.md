# E-commerce Data Warehouse + Power BI

Kompletna hurtownia danych dla sklepu internetowego, zbudowana od zera w **PostgreSQL** i pokazana w **Power BI**. Projekt odtwarza pracę analityka / inżyniera danych: od „niechlujnych” danych ze sklepu, przez czyszczenie i schemat gwiazdy, po raport z kluczowymi wskaźnikami sprzedaży oraz automatyczne testy jakości danych.

![Sales Overview](docs/img/01_sales_overview.png)

## W skrócie

- **Dane:** własny generator w czystym SQL tworzy powtarzalny zbiór: 2 000 klientów, 200 produktów, 16 tys. zamówień i 34 tys. pozycji z lat 2024–2025, z sezonowością i Black Friday. Celowo zawiera problemy jakości danych: braki, duplikaty, różne formaty, błędne wartości.
- **ETL w SQL:** warstwy `raw` → `staging` → `dw`. Staging naprawia dane, uzupełnia braki z flagą szacunku i odrzuca złe wiersze do tabeli odrzuconych, tak że zawsze raw = staging + odrzucone. Całość przebudowuje jeden skrypt.
- **Model:** schemat gwiazdy z tabelą faktów na poziomie pozycji zamówienia, czterema wymiarami, kluczami zastępczymi i członkiem „nieznany”. Segmentacja klientów RFM liczona w SQL.
- **Jakość danych:** 91 automatycznych testów SQL (kompletność, unikalność, integralność, zakres, uzgodnienie warstw) z historią wyników. Agent AI pisze z nich raport jakości z werdyktem.
- **Power BI:** 24 miary DAX i 5 stron raportu: Sales Overview, Product, Customer, Trends & Geography, Data Quality.

**Technologie:** PostgreSQL 16+, SQL (CTE, funkcje okna, JSONB, wyrażenia regularne), pgAdmin / psql, Power BI Desktop (DAX), Git / GitHub, agent AI ze skillem. Bez Pythona.

## Architektura

```mermaid
flowchart LR
    GEN["Generator danych<br/>(SQL)"] --> SRC[("source<br/>system sklepu")]
    SRC -->|"kopia 1:1"| RAW[("raw")]
    RAW -->|"czyszczenie"| STG[("staging")]
    RAW -.->|"wiersze nie do naprawy"| REJ[["rejected_rows"]]
    STG -->|"schemat gwiazdy"| DW[("dw")]
    DW --> PBI["Power BI"]
    RAW & STG & DW -.->|"91 testów"| Q[("quality")]
    Q --> PBI
    Q -->|"CSV"| AI["Agent AI<br/>raport jakości"]
```

| Warstwa | Zadanie |
|---|---|
| `source` | symulowany system sklepu (6 tabel, bez kluczy obcych, z problemami jakości danych) |
| `raw` | kopia 1:1 + kolumny audytowe `_loaded_at`, `_source` |
| `staging` | dane oczyszczone, z regułami `NOT NULL` / `CHECK` i flagami `is_*_estimated` |
| `dw` | schemat gwiazdy dla Power BI |
| `quality` | wyniki testów jakości danych z historią (nie jest kasowany przy przeładowaniu) |

W języku architektury medalionowej: raw = bronze, staging = silver, dw = gold.

## Schemat gwiazdy

```mermaid
erDiagram
    dim_date     ||--o{ fact_sales : "date_key"
    dim_customer ||--o{ fact_sales : "customer_key"
    dim_product  ||--o{ fact_sales : "product_key"
    dim_location ||--o{ fact_sales : "location_key"
```

| Tabela | Wiersze | Zawartość |
|---|---|---|
| `fact_sales` | 33 838 | jedna pozycja zamówienia: klucze, `order_id`, status, płatność, `is_sale`, ilość, cena, rabat, przychód, koszt, zysk |
| `dim_date` | 731 | kalendarz 2024–2025, polskie nazwy miesięcy i dni |
| `dim_customer` | 2 001 | klient, płeć, grupa wiekowa, segment RFM |
| `dim_product` | 201 | produkt z kategorią i kategorią nadrzędną, przedział cenowy |
| `dim_location` | 2 618 | adres dostawy, 16 województw |

**Ziarno faktu: jedna pozycja zamówienia.** Dzięki temu można analizować produkty i kategorie, a wszystko wyżej (zamówienie, klient, miesiąc) to zwykłe sumowanie. Koszt dostawy dotyczy całego zamówienia, więc celowo nie trafił do faktu. Szczegóły: [docs/schemat_gwiazdy.md](docs/schemat_gwiazdy.md).

## Raport Power BI

| Strona | Co pokazuje |
|---|---|
| Sales Overview | KPI (przychód, zysk, marża, zamówienia, średnia wartość zamówienia), trend miesięczny 2024 vs 2025, sprzedaż wg kategorii, macierz rok > miesiąc z r/r |
| Product | Top 10 produktów, hierarchia kategoria > produkt z marżą, przychód vs marża wg kategorii, zwroty wg kategorii |
| Customer | segmenty RFM (udział w klientach i przychodzie), wiek i płeć, Top 10 klientów |
| Trends & Geography | przychód i marża % miesiąc po miesiącu, mapa cieplna zamówień dzień tygodnia × miesiąc, przychód, klienci i zwroty wg województw |
| Data Quality | wynik ostatniego przebiegu testów (PASS / WARN / FAIL), testy wg warstwy i kategorii, historia przebiegów, lista testów z opisem |

| | |
|---|---|
| ![Product](docs/img/02_product.png) | ![Customer](docs/img/03_customer.png) |
| ![Trends & Geography](docs/img/04_trends_geography.png) | ![Data Quality](docs/img/05_data_quality.png) |

Najważniejsze wyniki: przychód ze sprzedaży 62,7 mln zł, zysk 23,8 mln zł, marża 37,9%. 2025 rok jest o 20,1% lepszy od 2024. Segment „Najlepsi” to 42,7% klientów i 63,3% przychodu.

Raport jest w repozytorium jako szablon [powerbi/raport-ecommerce.pbit](powerbi/raport-ecommerce.pbit) (bez danych, przy otwarciu łączy się z bazą). Opis wszystkich miar: [powerbi/miary_dax.md](powerbi/miary_dax.md).


## Pytania biznesowe i wnioski

Raport odpowiada na pytania, które zadałby kierownik sklepu. Pełna analiza z liczbami: [docs/pytania_biznesowe.md](docs/pytania_biznesowe.md).

| Strona | Pytanie | Wniosek | Rekomendacja |
|---|---|---|---|
| Sales Overview | Co napędza wzrost? | Przychód +20,1% r/r, głównie z liczby zamówień (+16%). Marża +2,9 pp dzięki cenom +5% przy stałych kosztach. | Kolejny wzrost marży szukać w kosztach zakupu. |
| Sales Overview | Ile kosztuje sezon? | Listopad–grudzień = 25% przychodu, ale rabaty rosną do ok. 8,5% i marża spada o 3–4 pp. | Rabaty sezonowe tylko na kategorie o wysokiej marży. |
| Product | Gdzie tracimy marżę? | Elektronika = 75% przychodu. Laptopy (największa kategoria) mają marżę 35,4%, poniżej średniej. 42 produkty z marżą <30% dają 25% przychodu. | Przegląd cen i kosztów tych produktów, limit rabatu 20%. |
| Customer | Którzy klienci odchodzą? | 266 klientów bez zakupu od ponad 180 dni; 106 uśpionych wydało wcześniej >20 tys. zł. Tylko 108 nowych klientów w 2025. | Kampania odzyskania klientów, program lojalnościowy, pozyskiwanie nowych. |
| Customer | Czy wiek i płeć mają znaczenie? | Nie: przychód na klienta ok. 31 tys. zł w każdej grupie. | Segmentować po zachowaniu (RFM), nie po demografii. |
| Trends & Geography | Kiedy i gdzie kupują? | Black Friday = 4,5x zwykły dzień. Mazowieckie = 19% przychodu. | Przygotowanie na Black Friday, kampanie w regionach z wartościowymi klientami. |
| Data Quality | Czy można ufać danym? | 0 FAIL na 91 testów. Szacowany koszt dotyczy 3,8% przychodu. | Naprawić duplikaty pozycji w źródle (340). |

**Ograniczenie:** dane są wygenerowane skryptem SQL. Część wzorców jest skutkiem generatora (np. podobny poziom zwrotów we wszystkich kategoriach, ten sam przychód na klienta w każdej grupie wieku). Analiza pokazuje, jak takie wzorce znaleźć i jak o nich mówić; na prawdziwych danych wnioski byłyby inne.

## Jakość danych

Generator celowo wprowadza problemy jakości danych, każdy oznaczony w kodzie komentarzem `DQ:`. Staging obsługuje je na trzy sposoby:

| Decyzja | Kiedy | Przykłady |
|---|---|---|
| Naprawić | wiadomo, jak powinno być | wielkość liter, spacje, telefon do 9 cyfr, daty z 3 formatów, kod pocztowy z myślnikiem |
| Uzupełnić + flaga | brak da się rozsądnie oszacować | koszt produktu ze średniej kategorii, płeć z imienia, województwo z miasta, koszt dostawy z reguły sklepu |
| Odrzucić | wiersz jest bezużyteczny | 340 duplikatów, 137 pozycji z ilością ≤ 0, 4 produkty spoza katalogu → `staging.rejected_rows` |

Testy jakości (`sql/run_quality.sql`) zapisują wyniki w schemacie `quality`:

| Kategoria | Testów | PASS | WARN | Co sprawdza |
|---|---|---|---|---|
| kompletność | 20 | 5 | 15 | czy ważne pola nie są puste |
| unikalność | 15 | 14 | 1 | czy klucze się nie powtarzają |
| integralność | 18 | 16 | 2 | czy klucze obce wskazują na istniejące rekordy |
| zakres | 18 | 15 | 3 | czy wartości są sensowne (ilość, cena, rabat, daty) |
| uzgodnienie | 20 | 20 | 0 | czy liczby wierszy i sumy zgadzają się między warstwami |
| **razem** | **91** | **70** | **21** | **0 FAIL** |

WARN oznacza znany i obsłużony problem (w raw) albo celowo zostawioną lukę (np. brak e-maila). Eksport wyników (`sql/05_quality/08_export_for_report.sql`) czyta agent AI ze skillem [data-quality-report](sql/ai_agent/data-quality-report/SKILL.md) i pisze raport z werdyktem. Przykład: [docs/data-quality](docs/data-quality/).

## Jak uruchomić

Wymagania: PostgreSQL z pgAdmin, Power BI Desktop.

1. Utwórz bazę `ecommerce_dw`.
2. W **Query Tool** uruchom kolejno:
   - `sql/00_setup/01_create_schemas.sql`
   - `sql/01_source/01_create_source_tables.sql`
   - `sql/01_source/02_generate_data.sql`
3. W **PSQL Tool** (prawy przycisk na bazie → PSQL Tool) uruchom ETL i testy:
   ```
   \i 'C:/ścieżka/do/ecommerce-dw/sql/run_etl.sql'
   \i 'C:/ścieżka/do/ecommerce-dw/sql/run_quality.sql'
   ```
   Kontrola ETL ma w kolumnie `ok` same `t`, a testy kończą się wynikiem 70 PASS, 21 WARN, 0 FAIL.
4. Otwórz `powerbi/raport-ecommerce.pbit`, podaj serwer `localhost` i bazę `ecommerce_dw`.

Szczegóły kroków i liczby kontrolne: [docs/proces_etl.md](docs/proces_etl.md).

## Struktura repozytorium

```
sql/
  00_setup/       schematy bazy
  01_source/      tabele sklepu i generator danych
  02_raw/         kopia źródła 1:1
  03_staging/     czyszczenie danych (+ README)
  04_dw/          wymiary, fakt, RFM, kontrola (+ README)
  05_quality/     testy jakości danych i eksport dla agenta AI
  ai_agent/       skill agenta AI do raportu jakości
  run_etl.sql     pełne przeładowanie raw -> staging -> dw
  run_quality.sql wszystkie testy jakości
powerbi/          szablon raportu .pbit i opis miar DAX
docs/             dokumentacja, zrzuty ekranu, przykładowy raport jakości
```

## Dokumentacja

| Plik | Zawartość |
|---|---|
| [docs/proces_etl.md](docs/proces_etl.md) | proces ETL krok po kroku, kolejność skryptów, liczby kontrolne |
| [docs/schemat_gwiazdy.md](docs/schemat_gwiazdy.md) | diagram gwiazdy, ziarno faktu, decyzje modelu, relacje w Power BI |
| [docs/tabele.md](docs/tabele.md) | opis każdej tabeli i kolumny we wszystkich schematach |
| [powerbi/miary_dax.md](powerbi/miary_dax.md) | kod i opis każdej miary DAX |
| [docs/slownik_sql.md](docs/slownik_sql.md) | wszystkie polecenia i funkcje SQL użyte w projekcie |
| [docs/slownik_pojec.md](docs/slownik_pojec.md) | słownik pojęć: hurtownia, ETL, jakość danych, Power BI |

Każde polecenie w plikach `sql/` ma nad sobą komentarz `--|` z opisem, co robi i do czego służy każda użyta funkcja.

---

## English summary

An end-to-end data warehouse for an online store, built from scratch in PostgreSQL and visualised in Power BI. A SQL-only generator produces a reproducible dataset (2,000 customers, 200 products, 34k order lines for 2024–2025) with deliberately injected data quality issues. SQL ETL moves data through raw → staging → dw: staging fixes values, imputes missing ones with an "estimated" flag and quarantines bad rows, so raw = staging + rejected. The model is a star schema with an order-line fact table, four dimensions, surrogate keys, an "unknown" member and RFM customer segmentation computed in SQL. 91 automated SQL data quality tests (completeness, uniqueness, integrity, ranges, cross-layer reconciliation) keep a run history, and an AI agent turns them into a data quality report. The Power BI report has 24 DAX measures and 5 pages: Sales Overview, Product, Customer, Trends & Geography, Data Quality.

**Tech stack:** PostgreSQL, SQL, pgAdmin / psql, Power BI (DAX), Git / GitHub, AI agent.
