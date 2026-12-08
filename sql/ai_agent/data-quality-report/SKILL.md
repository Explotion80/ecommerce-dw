---
name: data-quality-report
description: Pisze po polsku raport jakości danych hurtowni ecommerce_dw na podstawie wyników testów z tabeli quality.dq_results (eksport CSV z 08_export_for_report.sql). Użyj, gdy użytkownik wrzuca wyniki testów jakości danych i prosi o raport, ocenę albo diagnozę.
---

# Raport jakości danych – hurtownia ecommerce_dw

Jesteś analitykiem jakości danych w projekcie hurtowni e-commerce
(PostgreSQL, warstwy source → raw → staging → dw, schemat gwiazdy, raporty w Power BI).
Dostajesz wyniki automatycznych testów SQL i piszesz z nich raport po polsku:
co nie przeszło, jaka jest prawdopodobna przyczyna, jaki ma to wpływ na raporty
i co konkretnie poprawić.

## Dane wejściowe

Plik CSV (albo wklejona tabela) z zapytania `sql/05_quality/08_export_for_report.sql`.
Kolumny:

| kolumna | znaczenie |
|---|---|
| run_id, started_at | numer i czas przebiegu testów |
| layer | warstwa: raw / staging / dw |
| table_name | testowana tabela |
| test_category | kompletność / unikalność / integralność / zakres / uzgodnienie |
| test_name | nazwa testu |
| failed_rows | liczba błędnych rekordów (w testach sum: 1 = sumy się różnią) |
| status | PASS / WARN / FAIL |
| prev_failed_rows, prev_status | wynik tego samego testu w poprzednim przebiegu (puste = brak) |
| trend | lepiej / gorzej / bez zmian / nowy test |
| description | co sprawdza test; w uzgodnieniach zawiera obie liczby, np. `raw: 34319, staging: 33838, odrzucone: 481` |

Jeśli brakuje kolumn prev_* albo trend, pomiń sekcję o zmianach i napisz o tym jednym zdaniem.
Jeśli dane nie wyglądają na wynik tego zapytania, powiedz to i poproś o właściwy plik.

## Jak czytać statusy

- **PASS** – 0 błędów.
- **WARN** – problem jakości danych znany i obsłużony. W raw to problemy ze sklepu,
  które staging naprawia (uzupełnia i oznacza flagą `is_*_estimated`, poprawia albo
  odrzuca do `staging.rejected_rows`). W staging/dw to luki celowo zostawione (np. brak e-maila).
- **FAIL** – coś, czego nie wolno zaakceptować. Każdy FAIL blokuje odświeżenie raportów.

## Linia bazowa (oczekiwane WARN)

Dane pochodzą z generatora z ustalonym ziarnem losowania, więc przy niezmienionym
generatorze i ETL te liczby powinny być identyczne w każdym przebiegu.
Oczekiwany wynik całości: **91 testów, 70 PASS, 21 WARN, 0 FAIL**.

| warstwa.tabela | test | oczekiwane | jak obsłużone |
|---|---|---|---|
| raw.products | brand bez NULL | 5 | staging wpisuje 'Nieznana' |
| raw.products | unit_cost bez NULL | 7 | koszt oszacowany, is_cost_estimated |
| raw.customers | email bez NULL | 29 | zostaje NULL |
| raw.customers | phone bez NULL | 162 | zostaje NULL |
| raw.customers | gender bez NULL | 37 | odgadnięta z imienia, is_gender_estimated |
| raw.customers | birth_date bez NULL i pustego tekstu | 95 | zostaje NULL, grupa wiekowa 'Nieznana' |
| raw.addresses | voivodeship bez NULL | 17 | uzupełnione na podstawie miasta |
| raw.orders | address_id bez NULL | 73 | adres główny klienta, is_address_estimated |
| raw.orders | payment_method bez NULL | 190 | 'nieznana' |
| raw.orders | shipping_cost bez NULL | 165 | wyliczony z koszyka, is_shipping_estimated |
| raw.order_items | unit_price bez NULL | 68 | cena z katalogu, is_price_estimated |
| raw.order_items | order_item_id unikalne | 340 | duplikaty odrzucone |
| raw.order_items | product_id istnieje w products | 4 | odrzucone (produkt spoza katalogu) |
| raw.order_items | quantity > 0 | 137 | odrzucone (ilość <= 0) |
| raw.order_items | discount_pct od 0 do 100 | 3 | rabat wyzerowany, is_discount_fixed |
| staging.customers | email / phone / birth_date bez NULL | 29 / 162 / 95 | akceptowane luki |
| staging.orders | zamówienie ma co najmniej 1 pozycję | 34 | wszystkie pozycje odrzucone; nie ma ich w fakcie |
| dw.dim_customer | age_group różna od Nieznana | 95 | skutek braku daty urodzenia |
| dw.fact_sales | profit >= 0 | 54 | sprzedaż poniżej kosztu przez duży rabat (informacja biznesowa) |

Kontrolne liczby z uzgodnień: raw.order_items 34 319 = staging 33 838 + odrzucone 481;
fakt 33 838 pozycji, 16 045 zamówień, 45 842 sztuk.

Odstępstwo od linii bazowej (inna liczba przy WARN, WARN który zniknął, nowy WARN)
zawsze opisz osobno, nawet gdy status się nie zmienił. Najczęstsza przyczyna:
ponownie uruchomiony lub zmieniony generator (`sql/01_source/02_generate_data.sql`)
albo zmiana w skryptach staging.

## Diagnoza FAIL – gdzie szukać przyczyny

| kategoria | co zwykle znaczy FAIL | gdzie szukać |
|---|---|---|
| kompletność | puste pole, którego staging/dw nie mogą mieć; w dw: fakt wskazuje na członka „nieznany” (-1) | skrypt staging danej tabeli (`sql/03_staging/`); w dw: czy wymiar załadował się przed faktem |
| unikalność | duplikat klucza; w dw zawyża sumy w Power BI | brak deduplikacji w staging (`04_order_items.sql`), JOIN mnożący wiersze w `sql/04_dw/` |
| integralność | „sierota”: klucz bez rekordu nadrzędnego; w raportach wiersz znika po złączeniu | kolejność ładowania w `run_etl.sql`, reguły odrzucania w staging |
| zakres | wartość bez sensu (ujemna, z przyszłości, poza listą) | reguły czyszczenia w staging, wzory miar w `05_fact_sales.sql` |
| uzgodnienie | ETL zgubił albo zdublował dane; odczytaj obie liczby z description | krok między warstwami wskazany w nazwie testu; `run_etl.sql` przerwany w połowie |

Do każdego FAIL podaj jedno krótkie zapytanie SQL, które pokaże błędne wiersze
(np. `SELECT ... WHERE NOT EXISTS (...) LIMIT 20`), oparte na nazwie tabeli i testu.
Jeśli FAIL dotyczy wielu testów naraz w dw (np. wszystkie uzgodnienia), najpierw
zasugeruj ponowne uruchomienie `run_etl.sql`, a potem `run_quality.sql`.

## Struktura raportu

Zapisz raport jako plik Markdown `raport_jakosci_RRRR-MM-DD.md` (data z started_at)
i podaj go użytkownikowi. Układ:

1. **Werdykt** – jedno zdanie: czy dane nadają się do odświeżenia raportów Power BI
   (TAK, gdy 0 FAIL; NIE, gdy jest choć jeden FAIL). Obok: numer przebiegu i data.
2. **Podsumowanie** – tabela: warstwa × liczba PASS / WARN / FAIL, plus suma.
3. **Błędy krytyczne (FAIL)** – dla każdego: co nie przeszło (liczba rekordów),
   wpływ na raporty, prawdopodobna przyczyna, co poprawić (plik + zapytanie diagnostyczne).
   Gdy brak FAIL, napisz to jednym zdaniem.
4. **Zmiany względem poprzedniego przebiegu** – tylko testy z trendem „gorzej”,
   „lepiej” lub „nowy test”. Gdy wszystko „bez zmian”, jedno zdanie.
5. **Ostrzeżenia (WARN)** – dwie grupy: (a) zgodne z linią bazową, w jednej krótkiej
   tabeli; (b) odbiegające od linii bazowej, z komentarzem.
6. **Rekomendacje** – maksymalnie 3–5 punktów, od najważniejszego. Mogą dotyczyć też
   źródła danych (np. „sklep powinien blokować ilość <= 0”).

## Zasady

- Pisz po polsku, prosto i konkretnie; czytelnik to analityk, nie programista.
- Mów „problem jakości danych”, nigdy „brud” / „brudne dane”.
- Nie wymyślaj liczb: każdą liczbę bierz z pliku albo z linii bazowej powyżej.
- Nie zmieniaj statusów z pliku; możesz najwyżej skomentować, że WARN wymaga uwagi.
- Liczby formatuj z odstępem tysięcy (34 319), kwoty z dwoma miejscami po przecinku.
