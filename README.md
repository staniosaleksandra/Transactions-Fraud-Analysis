# Analiza Transakcji Finansowych, Ryzyka Kredytowego oraz Wykrywania Oszustw (Fraud Monitoring)

<img width="1202" height="675" alt="image" src="https://github.com/user-attachments/assets/a58756a2-133e-4da5-90b0-a6ddae1fe6fa" />

<img width="1200" height="671" alt="image" src="https://github.com/user-attachments/assets/27f08015-3c0f-454b-b175-25fcb33691c4" />



## Cel projektu
Głównym celem analizy było kompleksowe zbadanie wolumenu transakcji kartowych, profilu kredytowego klientów oraz podatności kanałów płatności na nadużycia finansowe (fraud) i odrzucenia autoryzacji. Dwustronicowy dashboard został zaprojektowany w nowoczesnym, bankowym stylu **"FinTech"** (jasne tło z wyrazistymi akcentami granatu `#1E3A8A`, bursztynu `#D97706` oraz alarmowej czerwieni `#DC2626`), rozdzielając perspektywę zarządczą (*Executive Overview*) oraz operacyjną - poświęconą monitoringowi ryzyka (Risk & Fraud)”.

---

## Wykorzystane technologie
* **PostgreSQL (pgAdmin):** Projektowanie schematu relacyjnej bazy danych, definiowanie tabel wymiarów i faktów (DDL), import surowych plików CSV oraz tworzenie zoptymalizowanych widoków analitycznych (`vw_fact_transactions`).
* **SQL:** Czyszczenie i normalizacja danych tekstowych (m.in. usuwanie symboli walut `$` i rzutowanie typów na `NUMERIC`), wyodrębnienie informacji o czasie oraz łączenie danych o transakcjach, kartach, użytkownikach i kodach MCC.
* **Power Query (M):** Transformacja i walidacja typów danych po stronie raportu, budowa dedykowanej tabeli kalendarza (`dim_calendar`) z angielskimi nazwami dni tygodnia oraz tworzenie przedziałów oceny kredytowej (*Credit Score Tiers*).
* **Modelowanie danych:** Wdrożenie architektury schematu gwiazdy (*Star Schema*) z relacjami `1:*` pomiędzy tabelami wymiarów (`dim_calendar`, `dim_cards`, `dim_users`, `dim_mcc`) a centralną tabelą faktów (`vw_fact_transactions`).
* **DAX:** Tworzenie dynamicznych miar analitycznych i wskaźników KPI (m.in. `Fraud Rate %`, `Decline Rate %`, `Refund Rate %`, `Avg. Fraud Loss`, `Avg. DTI %`).
* **Power BI:** Projektowanie dwustronicowego interfejsu z panelem nawigacji (*Page Navigator*), mapą cieplną (*Heatmap*), formatowaniem warunkowym (*Data Bars*, gradienty tła) oraz powiązanymi filtrami.

---

## Wyzwania techniczne i zastosowane rozwiązania
Podczas realizacji tego projektu od podstaw — od surowych plików źródłowych po finalną wizualizację — napotkałam i skutecznie rozwiązałam szereg wyzwań architektonicznych oraz analitycznych:

* **Przygotowanie bazy danych i import danych (PostgreSQL / pgAdmin):** Pracę rozpoczęłam od zaprojektowania struktury tabel w pgAdmin i zaimportowania zbiorów danych dotyczących transakcji, kart płatniczych, klientów oraz kategorii handlowych (MCC). Aby odciążyć silnik raportowy i uporządkować warstwę źródłową, zbudowałam widok bazodanowy `vw_fact_transactions`, który połączył kluczowe atrybuty transakcji oraz ujednolicił formaty kwot i znaczników czasu.
* **Normalizacja typów danych i konwersja walut (SQL / Power Query):** Surowe wartości kwotowe zawierały znaki waluty oraz tekstowe formatowanie, co uniemożliwiało bezpośrednie agregowanie danych i wykonywanie obliczeń. Dane zostały oczyszczone i przekonwertowane na precyzyjne typy dziesiętne (`Decimal Number`), co pozwoliło na bezbłędne wyliczenie wolumenu zakupów (*Purchase Volume*), zwrotów (*Refunds*) oraz strat z tytułu oszustw (*Fraud Loss Amount*).
* **Chronologiczne sortowanie czasu na mapie cieplnej (DAX / Modelowanie):** Podczas budowy macierzy ryzyka w czasie (*Day of Week × Hour*) nazwy dni tygodnia początkowo sortowały się alfabetycznie, a domyślne nazwy lokalne zaburzały spójność językową raportu. W tabeli `dim_calendar` utworzyłam kolumnę `Day of Week` przy użyciu funkcji `FORMAT(..., "ddd", "en-US")` i powiązałam ją z numerycznym indeksem dnia tygodnia (*Sort by column*), uzyskując czytelny, chronologiczny układ od poniedziałku (`Mon`) do niedzieli (`Sun`).
* **Eliminacja zakłóceń małych prób i błędów filtrowania:** W rankingu branż wysokiego ryzyka (MCC) pojedyncze oszustwa w niszowych kategoriach o znikomej liczbie transakcji sztucznie zawyżały wskaźnik `Fraud Rate %`. Zastosowałam filtrowanie na poziomie wizualizacji (`Total Transactions > 100`), dzięki czemu tabela wskazuje wyłącznie statystycznie istotne obszary ryzyka. Ponadto na wykresie przyczyn odrzuceń (*Failed Transactions by Error Reason*) odfiltrowałam status `No Error` i oparłam agregację bezpośrednio na wierszach, co pozwoliło precyzyjnie wyodrębnić poszczególne przyczyny błędów autoryzacji.
* **Spójna architektura dwustronicowa i nawigacja:** Aby uniknąć przeładowania pojedynczego ekranu, podzieliłam raport na dwie dedykowane strony połączone interaktywnym przyciskiem **Page Navigator** oraz spójnym zestawem filtrów (*Year*, *Card type*, *Card brand*).

---

## Struktura Dashboardu i KPI

### Strona 1: Financial Transactions & Portfolio Overview (Perspektywa Zarządcza)
* **Kluczowe wskaźniki efektywności (KPI):**
  * **Purchase Volume:** Całkowita wartość zrealizowanych zakupów (`$7,55M` w wybranym okresie).
  * **Total Transactions:** Łączna liczba obsłużonych transakcji (`156 820`).
  * **Avg. Transaction Value:** Średnia wartość pojedynczej transakcji (`$50,73`). Liczone dla transakcji typu Purchase, bez zwrotów.
  * **Active Customers:** Liczba aktywnych posiadaczy kart (`1 219`).
  * **Refund Rate %:** Odsetek transakcji zakończonych zwrotem środków (`10,73%`).
* **Analiza wizualna (Wykresy):**
  * **Monthly Purchase Volume & Transaction Count:** Wykres kolumnowo-liniowy pokazujący sezonowość obrotów oraz wolumenu transakcji w ujęciu miesięcznym.
  * **Transactions by Payment Method:** Struktura kanałów płatności zdominowana przez transakcje paskiem magnetycznym (**Swipe 64,12%**), przed płatnościami zbliżeniowymi/chipowymi (**Chip 24,35%**) oraz płatnościami internetowymi (**Online 11,53%**).
  * **Top 10 Merchant Categories (MCC):** Ranking branż generujących najwyższy obrót (m.in. stacje paliw, markety spożywcze oraz gastronomia).
  * **Purchase Volume & Avg. DTI % by Credit Tier:** Zestawienie wolumenu wydatków ze średnim wskaźnikiem zadłużenia do dochodu (*Debt-to-Income*) w podziale na segmenty wiarygodności kredytowej (*Excellent*, *Good*, *Fair*, *Subprime*).

### Strona 2: Risk, Security & Fraud Monitoring (Perspektywa Ryzyka i Bezpieczeństwa)
* **Kluczowe wskaźniki efektywności (KPI):**
  * **Confirmed Fraud:** Liczba potwierdzonych incydentów oszustw (`137`).
  * **Fraud Rate %:** Udział transakcji oszukańczych w ogólnej liczbie transakcji (`0,087%`).
  * **Fraud Loss Amount:** Straty wynikające z oszustw (`$17,21K`).
  * **Decline Rate %:** Odsetek transakcji odrzuconych podczas autoryzacji (`1,55%`).
  * **Avg. Fraud Loss:** Średnia wartość pojedynczego wyłudzenia (`$125,63`).
* **Analiza wizualna (Wykresy):**
  * **Fraud Rate % Heatmap by Day of Week & Hour:** Macierzowa mapa cieplna identyfikująca godziny i dni o podwyższonym natężeniu ataków.
  * **Fraud Rate % by Payment Method & Card Type:** Narażenie kanałów płatności oraz typów kart (*Credit*, *Debit*, *Debit Prepaid*) na oszustwa.
  * **Failed Transactions by Error Reason:** Ranking operacyjnych przyczyn odrzuceń transakcji (wyłączając transakcje poprawne).
  * **High-Risk Merchant Categories (MCC):** Tabela analityczna z paskami danych i gradientem tła, szeregująca branże według wskaźnika `Fraud Rate %` oraz kwoty strat. Zastosowano filtr (Total Transactions > 100), aby wykluczyć niszowe branże o małej liczbie transakcji. 

---

## Wnioski
Eksploracja danych oraz analiza interaktywnego dashboardu pozwoliły na sformułowanie następujących wniosków biznesowych:

1. **Krytyczna podatność kanału Online (Card-Not-Present):** Transakcje realizowane przez Internet cechują się ponad dziesięciokrotnie wyższym wskaźnikiem oszustw niż płatności fizyczne kartą (Chip lub Swipe). Szczególnie narażone są karty przedpłacone **Debit (Prepaid)** w kanale Online, gdzie wskaźnik wyłudzeń sięga **0,886%** (wobec **0,546%** dla kart kredytowych i poniżej **0,06%** dla transakcji zbliżeniowych/chipowych).
2. **Godziny i dni o najwyższym ryzyku oszustw:** Mapa cieplna ujawnia większą liczbę wyłudzeń w weekendy — najwyższe ryzyko występuje w **niedzielę o godzinie 10:00 (`0,526%`)** oraz w **sobotę o północy (`0,398%`)**, co stanowi bezpośrednią wskazówkę do zaostrzenia reguł antyfraudowych (3D Secure / limity transakcyjne) w tych przedziałach.
3. **Zależność między oceną kredytową a poziomem zadłużenia (DTI):** Klienci z segmentu *Subprime* (poniżej 650 pkt) charakteryzują się najwyższym średnim wskaźnikiem zadłużenia do dochodu (**164% DTI**) przy najniższym wolumenie zakupów (`$1,1M`), podczas gdy największą część przychodów banku stanowią klienci z grup *Good* i *Excellent*.
4. **Główne przyczyny problemów podczas autoryzacji transakcji:** Ponad połowa wszystkich odrzuceń wynika z braku wystarczających środków na rachunku (**Insufficient Balance** – `1 477` przypadków), natomiast na kolejnych miejscach plasują się błędy po stronie użytkownika (**Bad PIN** – `387`, **Bad Card Number** – `85`, **Bad CVV** – `80`) oraz problemy techniczne (**Technical Glitch** – `320`).
5. **Koncentracja ryzyka w konkretnych kategoriach handlowych (MCC):** Po odfiltrowaniu niszowych branż najwyższy odsetek oszustw odnotowano w kategoriach *Amusement Parks, Carnivals, Circuses* (**1,235%**), *Miscellaneous Machinery and Parts Manufacturing* (**1,227%**) oraz *Digital Goods - Media, Books, Apps* (**1,001%**, najwyższa liczba incydentów w zestawieniu).
