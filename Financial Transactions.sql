-- =======================================================================================================================================
-- PROJEKT FINANCIAL TRANSACTIONS
-- =======================================================================================================================================

--Tworzenie pustej tabeli do zaimportowania pliku CSV
--TABELA UŻYTKOWNIKÓW
CREATE TABLE stg_users (
	id INT PRIMARY KEY,
	current_age INT,
	retirement_age INT,
	birth_year INT,
	birth_month INT,
	gender VARCHAR(10),
	address VARCHAR(150),
	latitude NUMERIC(9,6),
	longitude NUMERIC(9,6),
	per_capita_income VARCHAR(20),
	yearly_income VARCHAR(20),
	total_debt VARCHAR(20),
	credit_score INT,
	num_credit_cards INT
	);

--TABELA KART PŁATNICZYCH
CREATE TABLE stg_cards (
	id INT PRIMARY KEY,
	client_id INT,
	card_brand VARCHAR(30),
	card_type VARCHAR(30),
	card_number VARCHAR(25),
	expires VARCHAR(10),
	cvv VARCHAR(5),
	has_chip VARCHAR(5),
	num_cards_issued INT,
	credit_limit VARCHAR(20),
	acct_open_date VARCHAR(10),
	year_pin_last_changed INT,
	card_on_dark_web VARCHAR(5)
	);

--TABELA TRANSAKCJI
CREATE TABLE stg_transactions (
	id BIGINT PRIMARY KEY,
	date TIMESTAMP,
	client_id INT,
	card_id INT,
	amount VARCHAR(20),
	use_chip VARCHAR(30),
	merchant_id INT,
	merchant_city VARCHAR(100),
	merchant_state VARCHAR(50),
	zip VARCHAR(20),
	mcc INT,
	errors VARCHAR(100)
);

--TABELE DOCELOWE DLA SŁOWNIKÓW JSON
CREATE TABLE dim_mcc (
	mcc_code INT PRIMARY KEY,
	mcc_description VARCHAR(255)
);
CREATE TABLE dim_fraud_labels (
	transaction_id BIGINT PRIMARY KEY,
	is_fraud VARCHAR(10)
);

--Wczytywanie dużego pliku JSON bezpośrednio w pgAdmin
INSERT INTO dim_fraud_labels (transaction_id, is_fraud)
SELECT
	key::BIGINT AS transaction_id,
	value AS is_fraud
FROM jsonb_each_text(
	(pg_read_file('C:\sciezka\do\pliku\train_fraud_labels.json')::jsonb)->'target'
);

--Po wczytaniu danych z plików CSV i JSON tworzenie tabel docelowych. 
CREATE TABLE dim_users AS
SELECT 
    id AS user_id,
    current_age,
    retirement_age,
    birth_year,
    birth_month,
    gender,
    address,
    latitude,
    longitude,
    REPLACE(per_capita_income, '$', '')::NUMERIC(12,2) AS per_capita_income,
    REPLACE(yearly_income, '$', '')::NUMERIC(12,2) AS yearly_income,
    REPLACE(total_debt, '$', '')::NUMERIC(12,2) AS total_debt,
    credit_score,
    num_credit_cards,
    CASE 
        WHEN REPLACE(yearly_income, '$', '')::NUMERIC > 0 
        THEN ROUND((REPLACE(total_debt, '$', '')::NUMERIC / REPLACE(yearly_income, '$', '')::NUMERIC) * 100, 2)
        ELSE 0 
    END AS debt_to_income_ratio
FROM stg_users;

ALTER TABLE dim_users ADD PRIMARY KEY (user_id);

--Czysta tabela kart
CREATE TABLE dim_cards AS
SELECT 
    id AS card_id,
    client_id AS user_id,
    card_brand,
    card_type,
    card_number,
    TO_DATE(expires, 'MM/YYYY') AS expiration_date,
    TO_DATE(acct_open_date, 'MM/YYYY') AS acct_open_date,
    CASE WHEN has_chip = 'YES' THEN TRUE ELSE FALSE END AS has_chip,
    num_cards_issued,
    REPLACE(credit_limit, '$', '')::NUMERIC(12,2) AS credit_limit,
    year_pin_last_changed,
    CASE WHEN card_on_dark_web = 'Yes' THEN TRUE ELSE FALSE END AS is_on_dark_web
FROM stg_cards;

ALTER TABLE dim_cards ADD PRIMARY KEY (card_id);

--Czysta tabela transakcji
CREATE TABLE fact_transactions AS
SELECT 
    t.id AS transaction_id,
    t.date AS transaction_timestamp,
    t.date::DATE AS transaction_date,
    EXTRACT(HOUR FROM t.date) AS transaction_hour,
    t.client_id AS user_id,
    t.card_id,
    REPLACE(t.amount, '$', '')::NUMERIC(12,2) AS amount,
    CASE 
        WHEN REPLACE(t.amount, '$', '')::NUMERIC < 0 THEN 'Refund / Chargeback'
        ELSE 'Purchase'
    END AS transaction_direction,
    t.use_chip AS payment_method,
    t.merchant_id,
    COALESCE(TRIM(t.merchant_city), 'Unknown') AS merchant_city,
    COALESCE(TRIM(t.merchant_state), 'Online / Unknown') AS merchant_state,
    t.mcc AS mcc_code,
    COALESCE(t.errors, 'No Error') AS error_status
FROM stg_transactions t;

ALTER TABLE fact_transactions ADD PRIMARY KEY (transaction_id);

--Indeksy przyspieszające zapytania i ładowanie do Power BI
CREATE INDEX idx_fact_trans_date ON fact_transactions(transaction_date);
CREATE INDEX idx_fact_trans_user ON fact_transactions(user_id);
CREATE INDEX idx_fact_trans_card ON fact_transactions(card_id);
CREATE INDEX idx_fact_trans_mcc ON fact_transactions(mcc_code);

--Analiza trendu miesięcznego wolumenu i dynamiki MoM (Month over Month)
--Zastosowano CTE+funkcja okna LAG()  do obliczania zmiany procentowej miesiąc do miesiąca 
--Cel: Analiza trendu sprzedaży, wskaźnika zwrotów (Refund Rate) oraz dynamiki MoM
WITH monthly_metrics AS (
    SELECT 
        DATE_TRUNC('month', transaction_date)::DATE AS billing_month,
        COUNT(*) AS total_transactions,
        SUM(amount) FILTER (WHERE transaction_direction = 'Purchase') AS purchase_volume,
        ABS(SUM(amount) FILTER (WHERE transaction_direction = 'Refund / Chargeback')) AS refund_volume
    FROM fact_transactions
    GROUP BY 1
)
SELECT 
    billing_month,
    total_transactions,
    purchase_volume,
    refund_volume,
    ROUND((refund_volume / NULLIF(purchase_volume, 0)) * 100, 2) AS refund_rate_pct,
    ROUND(
        ((purchase_volume - LAG(purchase_volume) OVER (ORDER BY billing_month)) 
        / NULLIF(LAG(purchase_volume) OVER (ORDER BY billing_month), 0)) * 100, 
    2) AS mom_volume_growth_pct
FROM monthly_metrics
ORDER BY billing_month;

--TOP 10 KATEGORII AKCEPTANTÓW (MCC) – WOLUMEN, UDZIAŁ W RYNKU I RYZYKO FRAUDU
--Zastosowano JOIN z tabelą słownikową oraz funkcję okna sum() OVER() do policzenia udziałów w całym rynku
--cel: Identyfikacja kluczowych branż oraz ocena ich podatności na nadużycia
WITH category_summary AS (
    SELECT 
        m.mcc_code,
        m.mcc_description,
        COUNT(t.transaction_id) AS tx_count,
        SUM(t.amount) FILTER (WHERE t.transaction_direction = 'Purchase') AS total_volume,
        ROUND(AVG(t.amount) FILTER (WHERE t.transaction_direction = 'Purchase'), 2) AS avg_ticket_size,
        COUNT(f.transaction_id) FILTER (WHERE f.is_fraud = 'Yes') AS fraud_count,
        COUNT(f.transaction_id) AS labeled_tx_count
    FROM fact_transactions t
    JOIN dim_mcc m ON t.mcc_code = m.mcc_code
    LEFT JOIN dim_fraud_labels f ON t.transaction_id = f.transaction_id
    GROUP BY m.mcc_code, m.mcc_description
)
SELECT 
    mcc_code,
    mcc_description,
    tx_count,
    total_volume,
    avg_ticket_size,
    ROUND((total_volume / SUM(total_volume) OVER ()) * 100, 2) AS market_share_pct,
    ROUND((fraud_count::NUMERIC / NULLIF(labeled_tx_count, 0)) * 100, 3) AS fraud_rate_pct
FROM category_summary
ORDER BY total_volume DESC
LIMIT 10;

--MACIERZ RYZYKA: METODA PŁATNOŚCI (CHIP/SWIPE/ONLINE) VS DARK WEB
--Zastosowanie wielopoziomowej analizy bezpieczeństwa kart. Wspiera wykres Risk&Fraud Monitoring
SELECT 
    t.payment_method,
    c.card_type,
    c.is_on_dark_web,
    COUNT(t.transaction_id) AS total_tx,
    COUNT(f.transaction_id) FILTER (WHERE f.is_fraud = 'Yes') AS confirmed_frauds,
    ROUND(
        (COUNT(f.transaction_id) FILTER (WHERE f.is_fraud = 'Yes')::NUMERIC 
        / NULLIF(COUNT(f.transaction_id), 0)) * 100, 
    3) AS fraud_rate_pct,
    ROUND(AVG(t.amount) FILTER (WHERE f.is_fraud = 'Yes'), 2) AS avg_fraud_amount
FROM fact_transactions t
JOIN dim_cards c ON t.card_id = c.card_id
JOIN dim_fraud_labels f ON t.transaction_id = f.transaction_id
GROUP BY t.payment_method, c.card_type, c.is_on_dark_web
ORDER BY fraud_rate_pct DESC;

--SEGMENTACJA PORTFELA KLIENTÓW WEDŁUG OCENY KREDYTOWEJ (CREDIT SCORE)
--Zastosowanie CASE do budowy segmentów dochodowych/kredytowych oraz sprawdzenie jak zadłużenie wpływa na wydatki
--Cel: Analiza dochodów, zadłużenia (DTI) i średnich wydatków w segmentach ryzyka
WITH user_spending AS (
    SELECT 
        user_id,
        COUNT(transaction_id) AS total_tx,
        SUM(amount) FILTER (WHERE transaction_direction = 'Purchase') AS total_spent
    FROM fact_transactions
    GROUP BY user_id
)
SELECT 
    CASE 
        WHEN u.credit_score >= 750 THEN '1. Excellent (750+)'
        WHEN u.credit_score >= 700 THEN '2. Good (700-749)'
        WHEN u.credit_score >= 650 THEN '3. Fair (650-699)'
        ELSE '4. Subprime (<650)'
    END AS credit_tier,
    COUNT(u.user_id) AS customers_count,
    ROUND(AVG(u.yearly_income), 2) AS avg_yearly_income,
    ROUND(AVG(u.debt_to_income_ratio), 2) AS avg_dti_pct,
    ROUND(AVG(COALESCE(s.total_spent, 0)), 2) AS avg_customer_spend
FROM dim_users u
LEFT JOIN user_spending s ON u.user_id = s.user_id
GROUP BY 1
ORDER BY 1;

--DETEKCJA ANOMALII (VELOCITY CHECK): TRANSAKCJE PONIŻEJ 5 MINUT W RÓŻNYCH MIASTACH
--Zastosowano zaawansowane użycie LAG() z partycjonowaniem po karcie - tak działają reguły antyfraudowe w bankach (wykrywanie wielu transakcji w ciągu kilku minut)
--Cel: Wykrywanie anomalii typu Impossible Travel za pomocą reguły antyfraudowej opartej na funkcji LAG()
WITH tx_intervals AS (
    SELECT 
        transaction_id,
        card_id,
        transaction_timestamp,
        amount,
        merchant_city,
        LAG(transaction_timestamp) OVER (PARTITION BY card_id ORDER BY transaction_timestamp) AS prev_tx_time,
        LAG(merchant_city) OVER (PARTITION BY card_id ORDER BY transaction_timestamp) AS prev_city
    FROM fact_transactions
    WHERE transaction_date BETWEEN '2019-01-01' AND '2019-12-31'
)
SELECT 
    t.transaction_id,
    t.card_id,
    t.prev_tx_time,
    t.transaction_timestamp,
    EXTRACT(EPOCH FROM (t.transaction_timestamp - t.prev_tx_time)) / 60 AS minutes_diff,
    t.prev_city,
    t.merchant_city,
    t.amount,
    COALESCE(f.is_fraud, 'Unlabeled') AS actual_fraud_status
FROM tx_intervals t
LEFT JOIN dim_fraud_labels f ON t.transaction_id = f.transaction_id
WHERE t.prev_tx_time IS NOT NULL
  AND (t.transaction_timestamp - t.prev_tx_time) < INTERVAL '5 minutes'
  AND t.merchant_city <> t.prev_city
ORDER BY minutes_diff ASC
LIMIT 50;

--Przygotowanie danych do eksportu do power BI
--Utworzenie dedykowanych widoków (VIEW) pod Power BI
--W profesjonalnych projektach analitycznych rzadko podpina się surowe tabele bezpośrednio pod narzędzie BI. Zamiast tego tworzy się warstwę widoków (vw_*), w których od razu łączymy małe słowniki (np. dim_fraud_labels), aby uprościć model gwiazdy w Power BI.
-- Widok tabeli faktów wzbogacony o status oszustwa (zastępuje brakujące etykiety wartością 'No')
	CREATE OR REPLACE VIEW vw_fact_transactions AS
	SELECT 
	    t.transaction_id,
	    t.transaction_timestamp,
	    t.transaction_date,
	    t.transaction_hour,
	    t.user_id,
	    t.card_id,
	    t.amount,
	    t.transaction_direction,
	    t.payment_method,
	    t.merchant_id,
	    t.merchant_city,
	    t.merchant_state,
	    t.mcc_code,
	    t.error_status,
	    COALESCE(f.is_fraud, 'No') AS is_fraud
	FROM fact_transactions t
	LEFT JOIN dim_fraud_labels f ON t.transaction_id = f.transaction_id;

--Szybka kontrola jakości danych (Data Quality Check)
SELECT 
    MIN(transaction_date) AS min_date,
    MAX(transaction_date) AS max_date,
    COUNT(*) AS total_rows,
    COUNT(*) FILTER (WHERE user_id NOT IN (SELECT user_id FROM dim_users)) AS missing_users,
    COUNT(*) FILTER (WHERE card_id NOT IN (SELECT card_id FROM dim_cards)) AS missing_cards,
    COUNT(*) FILTER (WHERE mcc_code NOT IN (SELECT mcc_code FROM dim_mcc)) AS missing_mcc
FROM fact_transactions;

--Optymalizacja statystyk bazy (ANALYZE)
	ANALYZE fact_transactions;
	ANALYZE dim_users;
	ANALYZE dim_cards;
	ANALYZE dim_mcc;
	ANALYZE dim_fraud_labels;