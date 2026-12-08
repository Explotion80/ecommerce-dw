# Krok 7: hurtownia `dw` (schemat gwiazdy)

Staging dał nam czyste dane, ale ułożone tak jak w sklepie: dużo małych
tabel połączonych identyfikatorami. Hurtownia układa je pod **analizę**:
jedna duża tabela z liczbami (fakt) i kilka tabel opisowych dookoła (wymiary).
Na rysunku wygląda to jak gwiazda, stąd nazwa.

```
                 dim_date
                    |
   dim_customer — fact_sales — dim_product
                    |
               dim_location
```

W języku „medalionowym”: raw = bronze, staging = silver, **dw = gold**.

## Kolejność uruchamiania (Query Tool, każdy plik F5)

| Plik | Co robi | Oczekiwany wynik na dole |
|---|---|---|
| `00_reset.sql` | usuwa stare tabele dw | 0 wierszy (schemat dw pusty) |
| `01_dim_date.sql` | kalendarz 2024–2025 | 2024: 366 dni, 2025: 365 dni |
| `02_dim_customer.sql` | klienci + grupa wiekowa | 2001 wierszy (2000 + „nieznany”), 96 w grupie „Nieznana” |
| `03_dim_product.sql` | produkty razem z kategorią | 12 kategorii po 16–17 produktów + „Nieznana” |
| `04_dim_location.sql` | adresy dostawy | 16 województw + „nieznane” (1 wiersz) |
| `05_fact_sales.sql` | tabela faktów + indeksy | 33 838 pozycji w 4 statusach |
| `06_control.sql` | kontrola | 14 wierszy, w kolumnie `ok` same `true` |

Zawsze uruchamiaj całość od `00`. Fakt wskazuje na wymiary, więc nie da się
przebudować jednego wymiaru, gdy fakt istnieje (patrz „klucz obcy” niżej).

## Wszystko jednym poleceniem: `sql/run_etl.sql`

Plik `run_etl.sql` przebudowuje po kolei **raw → staging → dw** i na końcu
pokazuje kontrolę. Używa poleceń `\ir` („wczytaj plik”), które rozumie tylko
konsola **psql**, a nie okno Query Tool. W pgAdmin:

1. Prawy przycisk na bazie `ecommerce_dw` → **PSQL Tool**.
2. Wpisz ścieżkę do pliku w Twoim repo (ukośniki `/`, także w Windows), np.:
   ```
   \i 'C:/Users/Rob/Documents/GitHub/ecommerce-dw/sql/run_etl.sql'
   ```
3. Na końcu ma się pojawić tabela kontroli z samymi `t`.

Skrypt zatrzyma się na pierwszym błędzie (`ON_ERROR_STOP`), więc nie zbuduje
hurtowni na niepełnych danych. Generator (`source`) nie jest częścią ETL: to
nasz „sklep”, uruchamiasz go osobno, gdy chcesz nowe dane.

## Nowe pojęcia

**Tabela faktów i wymiary.** Fakt to zdarzenie, które liczymy (sprzedaż
produktu), z liczbami do sumowania: ilość, przychód, zysk. Wymiar opisuje
fakt i odpowiada na pytania *kto, co, kiedy, gdzie*: klient, produkt, data,
miejsce dostawy. W Power BI z wymiarów bierzesz filtry i osie wykresów,
z faktu wartości.

**Ziarno (grain).** Odpowiedź na pytanie „co oznacza jeden wiersz faktu”.
U nas: **jedna pozycja zamówienia**. Ustalamy to na samym początku, bo od tego
zależy, co można w tabeli trzymać. Przykład: koszt dostawy dotyczy całego
zamówienia, a nie pozycji. Gdybyśmy wpisali go do każdej pozycji, zamówienie
z 3 produktami policzyłoby dostawę 3 razy. Dlatego koszt dostawy zostaje
w `staging.orders`, a gdy będzie potrzebny w raportach, zrobimy osobną tabelę
faktów o ziarnie „jedno zamówienie”.

**Klucz zastępczy (surrogate key).** `customer_key`, `product_key`,
`location_key` to numery nadawane przez hurtownię (`SERIAL` = 1, 2, 3…
automatycznie). Numer ze sklepu (`customer_id`) zostaje obok jako zwykła
kolumna, czyli **klucz naturalny**. Po co dwa numery? Hurtownia nie zależy od
numeracji sklepu (np. przy drugim sklepie z własnymi id) i może mieć wiersze,
których sklep nie zna, jak „nieznany”. Wyjątek: `date_key` to data zapisana
jako liczba `20240315`. Taki klucz jest czytelny i zawsze ten sam, więc dla
kalendarza to standard.

**Członek „nieznany” (unknown member, klucz −1).** W każdym wymiarze poza
datą jest wiersz z kluczem −1 i opisem „Nieznany”. Jeśli kiedyś pozycja
wskaże produkt, którego wymiar nie zna, trafi do −1 zamiast zniknąć z sum.
Robi to `LEFT JOIN` + `COALESCE(klucz, -1)` w `05_fact_sales.sql`. Kontrola
D1 liczy takie wiersze: na naszych danych jest ich 0. Kalendarz nie ma −1,
bo Power BI wymaga, żeby tabela dat była ciągła (dzień po dniu, bez
dziwnych dat typu 1900-01-01).

**Wymiar zdegenerowany (degenerate dimension).** `order_id` w fakcie to
numer zamówienia bez własnej tabeli wymiaru: wszystko, co opisuje zamówienie,
już jest w innych wymiarach. Numer i tak się przydaje: do liczenia zamówień
(`count(DISTINCT order_id)`), średniej wartości koszyka i szukania konkretnego
zamówienia. Podobnie `order_status` i `payment_method`: to tylko kilka wartości,
więc trzymamy je od razu w fakcie.

**Denormalizacja.** W staging kategoria była osobną tabelą. W `dim_product`
kategoria i kategoria nadrzędna to zwykłe kolumny produktu. Tekst się
powtarza, ale w Power BI masz jedną tabelę i gotową hierarchię
Kategoria nadrzędna → Kategoria → Marka → Produkt.

**Klucz obcy (FOREIGN KEY, `REFERENCES`).** W `fact_sales`:
`customer_key INT NOT NULL REFERENCES dw.dim_customer (customer_key)`.
Baza pilnuje, żeby każdy klucz w fakcie istniał w wymiarze. Wiersz
z nieistniejącym klientem zostanie odrzucony z błędem. Działa też w drugą
stronę: nie usuniesz wymiaru, na który fakt wskazuje, dlatego `00_reset.sql`
kasuje najpierw fakt. W `source` celowo nie było kluczy obcych (sklep był
„niechlujny”). W hurtowni chcemy, żeby baza sama pilnowała porządku.

**Indeks (`CREATE INDEX`).** Spis treści kolumny. Bez niego, żeby znaleźć
sprzedaż jednego klienta, baza czyta całą tabelę. Z indeksem od razu wie,
gdzie są jego wiersze. Klucz główny dostaje indeks automatycznie, klucze obce
nie, więc zakładamy je sami. Na 34 tys. wierszy różnicy nie poczujesz,
na milionach tak.

**Miary w fakcie.**
- `gross_amount` = ilość × cena (przed rabatem),
- `discount_amount` = brutto − przychód,
- `revenue` = ilość × cena × (1 − rabat%), zaokrąglone do groszy,
- `cost` = ilość × koszt zakupu produktu,
- `profit` = przychód − koszt.

Wszystkie liczymy w SQL, raz, w jednym miejscu. W Power BI tylko je sumujemy.

**`is_sale`.** W fakcie są wszystkie zamówienia, także anulowane i zwrócone,
żeby można było analizować anulacje i zwroty. `is_sale = TRUE` mają tylko
`delivered` i `shipped`. W raportach sprzedaży filtrujemy po tej kolumnie:

| status | pozycji | przychód |
|---|---|---|
| delivered | 28 656 | 62 010 720,91 |
| cancelled | 2 377 | 5 175 103,77 |
| returned | 2 474 | 5 144 601,37 |
| shipped | 331 | 732 409,92 |

Sprzedaż (`is_sale`): **62 743 130,83 zł** przychodu, **23 757 032,38 zł** zysku.

## Nowe konstrukcje SQL

- `generate_series(od, do, INTERVAL '1 day')` – tworzy wiersz dla każdego dnia.
- `extract(year | quarter | month | week | isodow FROM data)` – wyciąga część
  daty. `isodow`: poniedziałek = 1, niedziela = 7.
- `to_char(data, 'YYYYMMDD')::int` – data jako tekst wg wzorca, potem `::int`
  zamienia go na liczbę (`20240315`).
- `(ARRAY['Styczeń', 'Luty', ...])[3]` – trzeci element tablicy (`'Marzec'`).
  Tak dostajemy polskie nazwy niezależnie od ustawień serwera.
- `age(data_urodzenia)` – ile minęło do dziś („34 lata 2 miesiące”).
  Uwaga: grupa wiekowa liczy się na dzień ładowania, więc po roku część
  klientów przejdzie do starszej grupy.
- `SERIAL` – kolumna, która sama nadaje kolejne numery.
- `REFERENCES tabela (kolumna)` – klucz obcy.
- `WITH checks (kolumny) AS (... UNION ALL ...)` – w kontroli zbieramy
  wszystkie sprawdzenia w jedną tabelę. pgAdmin pokazuje wynik tylko
  ostatniego zapytania w pliku, więc jedno zapytanie = wszystko widać.

## W Power BI (następny krok)

- Importuj tylko schemat `dw` (5 tabel).
- Relacje: `fact_sales[date_key]` → `dim_date[date_key]` i analogicznie
  pozostałe klucze; wszystkie „jeden do wielu”, filtr w jedną stronę.
- `dim_date` oznacz jako **tabelę dat** (kolumna `full_date`).
- `month_name` sortuj według `month`, `day_name` według `day_of_week`.
