-- ============================================================
-- DataPulse | جلسه ۵: طراحی دیتابیس تحلیلی و دیتا مارت
-- توضیح: بر اساس اسکیمای فرضیِ OLTP از جلسه‌ی قبل نوشته شده
--   (users, orders, products, stores) + جدولِ order_items که
--   برای سطحِ جزئیِ فروش (per-product) لازمه.
--   قبل از اجرا، اسامی رو با اسکیمای واقعی DataPulse تطبیق بده.
-- ============================================================


-- ============================================================
-- تمرین ۱: شناسایی ابعاد و حقایق  →  توضیح در فایل گزارش
-- (این تمرین تحلیلی/مستندسازی‌ست؛ نتیجه‌اش در فایل ریپورت آمده)
-- ============================================================


-- ============================================================
-- تمرین ۲: طراحی Star Schema
-- ============================================================

-- schema جدا برای دیتا مارت، تا از OLTP مجزا باشه
CREATE SCHEMA IF NOT EXISTS mart;

-- ---------- Dim_User ----------
CREATE TABLE IF NOT EXISTS mart.dim_user (
    user_key        SERIAL PRIMARY KEY,   -- surrogate key
    user_id         INT NOT NULL,         -- کلید طبیعی از OLTP
    name            TEXT,
    email           TEXT,
    city            TEXT,
    signup_date     DATE,
    UNIQUE (user_id)
);

-- ---------- Dim_Product ----------
CREATE TABLE IF NOT EXISTS mart.dim_product (
    product_key     SERIAL PRIMARY KEY,
    product_id      INT NOT NULL,
    name            TEXT,
    category        TEXT,
    brand           TEXT,
    price           NUMERIC(12,2),
    UNIQUE (product_id)
);

-- ---------- Dim_Store ----------
CREATE TABLE IF NOT EXISTS mart.dim_store (
    store_key       SERIAL PRIMARY KEY,
    store_id        INT NOT NULL,
    name            TEXT,
    city            TEXT,
    signup_date     DATE,
    UNIQUE (store_id)
);

-- ---------- Dim_Time (بر اساس تاریخ روزانه) ----------
CREATE TABLE IF NOT EXISTS mart.dim_time (
    time_key        SERIAL PRIMARY KEY,
    full_date       DATE NOT NULL UNIQUE,
    year            INT,
    month           INT,
    day             INT,
    quarter         INT,
    day_of_week     INT,          -- 0=یکشنبه ... 6=شنبه
    is_weekend      BOOLEAN,
    season          TEXT          -- بهار/تابستان/پاییز/زمستان
);

-- ---------- Fact_Sales ----------
CREATE TABLE IF NOT EXISTS mart.fact_sales (
    sale_key        BIGSERIAL PRIMARY KEY,
    user_key        INT REFERENCES mart.dim_user(user_key),
    product_key     INT REFERENCES mart.dim_product(product_key),
    store_key       INT REFERENCES mart.dim_store(store_key),
    time_key        INT REFERENCES mart.dim_time(time_key),
    quantity        INT NOT NULL,
    amount          NUMERIC(12,2) NOT NULL,   -- مبلغ فروش
    discount        NUMERIC(12,2) DEFAULT 0
);

-- ایندکس‌های ترکیبی روی کلیدهای خارجیِ پرکاربرد (طبق آموخته‌های جلسه ۴)
CREATE INDEX IF NOT EXISTS idx_fact_sales_time_store
    ON mart.fact_sales (time_key, store_key);
CREATE INDEX IF NOT EXISTS idx_fact_sales_product
    ON mart.fact_sales (product_key);
CREATE INDEX IF NOT EXISTS idx_fact_sales_user
    ON mart.fact_sales (user_key);


-- ============================================================
-- تمرین ۳: پر کردن دیتا مارت با ETL
-- ============================================================

-- گام ۱ و ۲: استخراج + تمیزسازی (Null handling با COALESCE)
-- ---------- بارگذاری Dim_User ----------
INSERT INTO mart.dim_user (user_id, name, email, city, signup_date)
SELECT u.id,
       COALESCE(u.name, 'نامشخص'),
       COALESCE(u.email, ''),
       COALESCE(u.city, 'نامشخص'),
       u.created_at::date
FROM users u
ON CONFLICT (user_id) DO UPDATE
    SET name = EXCLUDED.name,
        email = EXCLUDED.email,
        city = EXCLUDED.city;

-- ---------- بارگذاری Dim_Product ----------
INSERT INTO mart.dim_product (product_id, name, category, brand, price)
SELECT p.id,
       COALESCE(p.name, 'نامشخص'),
       COALESCE(p.category, 'دسته‌بندی‌نشده'),
       COALESCE(p.brand, 'نامشخص'),
       COALESCE(p.price, 0)
FROM products p
ON CONFLICT (product_id) DO UPDATE
    SET name = EXCLUDED.name,
        category = EXCLUDED.category,
        brand = EXCLUDED.brand,
        price = EXCLUDED.price;

-- ---------- بارگذاری Dim_Store ----------
INSERT INTO mart.dim_store (store_id, name, city, signup_date)
SELECT s.id,
       COALESCE(s.name, 'نامشخص'),
       COALESCE(s.city, 'نامشخص'),
       s.created_at::date
FROM stores s
ON CONFLICT (store_id) DO UPDATE
    SET name = EXCLUDED.name,
        city = EXCLUDED.city;

-- ---------- بارگذاری Dim_Time (بازه‌ی یک‌ساله‌ی نمونه) ----------
INSERT INTO mart.dim_time (full_date, year, month, day, quarter, day_of_week, is_weekend, season)
SELECT d::date,
       EXTRACT(YEAR FROM d)::int,
       EXTRACT(MONTH FROM d)::int,
       EXTRACT(DAY FROM d)::int,
       EXTRACT(QUARTER FROM d)::int,
       EXTRACT(DOW FROM d)::int,
       EXTRACT(DOW FROM d) IN (5, 6),  -- جمعه/شنبه به‌عنوان نمونه
       CASE
           WHEN EXTRACT(MONTH FROM d) IN (3,4,5) THEN 'بهار'
           WHEN EXTRACT(MONTH FROM d) IN (6,7,8) THEN 'تابستان'
           WHEN EXTRACT(MONTH FROM d) IN (9,10,11) THEN 'پاییز'
           ELSE 'زمستان'
       END
FROM generate_series('2025-01-01'::date, '2026-12-31'::date, '1 day') AS d
ON CONFLICT (full_date) DO NOTHING;

-- ---------- بارگذاری Fact_Sales ----------
-- فرض: order_items شامل order_id, product_id, quantity, price, discount هست
-- و orders شامل user_id, store_id, created_at, status هست.
INSERT INTO mart.fact_sales (user_key, product_key, store_key, time_key, quantity, amount, discount)
SELECT du.user_key,
       dp.product_key,
       ds.store_key,
       dt.time_key,
       oi.quantity,
       oi.quantity * oi.price - COALESCE(oi.discount, 0) AS amount,
       COALESCE(oi.discount, 0)
FROM order_items oi
JOIN orders o        ON o.id = oi.order_id
JOIN mart.dim_user du    ON du.user_id = o.user_id
JOIN mart.dim_product dp ON dp.product_id = oi.product_id
JOIN mart.dim_store ds   ON ds.store_id = o.store_id
JOIN mart.dim_time dt    ON dt.full_date = o.created_at::date
WHERE o.status = 'paid';

-- گام ۴: بررسیِ صحتِ داده (تعداد رکورد و جمع کل باید با OLTP همخوانی داشته باشه)
SELECT COUNT(*) AS fact_rows, SUM(amount) AS total_amount
FROM mart.fact_sales;

SELECT COUNT(*) AS order_items_count, SUM(quantity * price - COALESCE(discount,0)) AS total_amount
FROM order_items oi
JOIN orders o ON o.id = oi.order_id
WHERE o.status = 'paid';


-- ============================================================
-- تمرین ۴: کوئری‌های تحلیلی
-- ============================================================

-- کوئری ۱: فروش ماهانه به تفکیک دسته‌بندی
SELECT dt.year, dt.month, dp.category, SUM(fs.amount) AS total_sales
FROM mart.fact_sales fs
JOIN mart.dim_time dt    ON dt.time_key = fs.time_key
JOIN mart.dim_product dp ON dp.product_key = fs.product_key
GROUP BY dt.year, dt.month, dp.category
ORDER BY dt.year, dt.month, total_sales DESC;

-- کوئری ۲: ۱۰ محصول پرفروش ماه جاری
SELECT dp.name, dp.category, SUM(fs.quantity) AS total_qty, SUM(fs.amount) AS total_sales
FROM mart.fact_sales fs
JOIN mart.dim_time dt    ON dt.time_key = fs.time_key
JOIN mart.dim_product dp ON dp.product_key = fs.product_key
WHERE dt.year = EXTRACT(YEAR FROM CURRENT_DATE)
  AND dt.month = EXTRACT(MONTH FROM CURRENT_DATE)
GROUP BY dp.name, dp.category
ORDER BY total_sales DESC
LIMIT 10;

-- کوئری ۳: رفتار کاربران جدیدِ ماه جاری
SELECT du.user_id, du.name, du.signup_date,
       COUNT(fs.sale_key) AS purchases,
       COALESCE(SUM(fs.amount), 0) AS total_spent
FROM mart.dim_user du
LEFT JOIN mart.fact_sales fs ON fs.user_key = du.user_key
WHERE DATE_TRUNC('month', du.signup_date) = DATE_TRUNC('month', CURRENT_DATE)
GROUP BY du.user_id, du.name, du.signup_date
ORDER BY total_spent DESC;

-- کوئری ۴: مقایسه‌ی رشدِ فروشِ فروشگاه‌ها نسبت به ماه قبل
WITH monthly_store_sales AS (
    SELECT ds.store_id, ds.name,
           dt.year, dt.month,
           SUM(fs.amount) AS total_sales
    FROM mart.fact_sales fs
    JOIN mart.dim_store ds ON ds.store_key = fs.store_key
    JOIN mart.dim_time dt  ON dt.time_key = fs.time_key
    GROUP BY ds.store_id, ds.name, dt.year, dt.month
)
SELECT curr.store_id, curr.name,
       curr.total_sales AS current_month,
       prev.total_sales AS previous_month,
       ROUND(100.0 * (curr.total_sales - COALESCE(prev.total_sales,0))
             / NULLIF(prev.total_sales, 0), 2) AS growth_percent
FROM monthly_store_sales curr
LEFT JOIN monthly_store_sales prev
    ON prev.store_id = curr.store_id
   AND (prev.year * 12 + prev.month) = (curr.year * 12 + curr.month) - 1
WHERE curr.year = EXTRACT(YEAR FROM CURRENT_DATE)
  AND curr.month = EXTRACT(MONTH FROM CURRENT_DATE)
ORDER BY growth_percent DESC NULLS LAST;


-- ============================================================
-- تحلیل‌های پیشرفته‌تر
-- ============================================================

-- ۱) روندِ فروش بر اساسِ روزِ هفته (Time-Series)
SELECT dt.day_of_week,
       CASE dt.day_of_week
           WHEN 0 THEN 'یکشنبه' WHEN 1 THEN 'دوشنبه' WHEN 2 THEN 'سه‌شنبه'
           WHEN 3 THEN 'چهارشنبه' WHEN 4 THEN 'پنجشنبه' WHEN 5 THEN 'جمعه'
           ELSE 'شنبه'
       END AS day_name,
       SUM(fs.amount) AS total_sales,
       AVG(fs.amount) OVER (ORDER BY dt.day_of_week) AS running_avg
FROM mart.fact_sales fs
JOIN mart.dim_time dt ON dt.time_key = fs.time_key
GROUP BY dt.day_of_week
ORDER BY dt.day_of_week;

-- ۲) همبستگیِ قیمتِ محصول و تعدادِ فروش
SELECT CORR(dp.price, fs.quantity) AS price_qty_correlation
FROM mart.fact_sales fs
JOIN mart.dim_product dp ON dp.product_key = fs.product_key;

-- ۳) تحلیلِ سبدِ خرید (Market Basket) — محصولاتی که با هم خریده می‌شن
SELECT p1.name AS product_a, p2.name AS product_b, COUNT(*) AS times_bought_together
FROM order_items oi1
JOIN order_items oi2 ON oi1.order_id = oi2.order_id AND oi1.product_id < oi2.product_id
JOIN products p1 ON p1.id = oi1.product_id
JOIN products p2 ON p2.id = oi2.product_id
GROUP BY p1.name, p2.name
ORDER BY times_bought_together DESC
LIMIT 20;

-- ۴) پیش‌بینیِ سادهِ فروشِ ماهِ آینده با رگرسیونِ خطی
WITH monthly AS (
    SELECT (dt.year * 12 + dt.month) AS month_index, SUM(fs.amount) AS total_sales
    FROM mart.fact_sales fs
    JOIN mart.dim_time dt ON dt.time_key = fs.time_key
    GROUP BY dt.year, dt.month
)
SELECT REGR_SLOPE(total_sales, month_index) AS slope,
       REGR_INTERCEPT(total_sales, month_index) AS intercept,
       REGR_SLOPE(total_sales, month_index) * (MAX(month_index) + 1)
         + REGR_INTERCEPT(total_sales, month_index) AS predicted_next_month_sales
FROM monthly;


-- ============================================================
-- Materialized View برای گزارشِ پرمصرف (فروش ماهانه به تفکیک فروشگاه)
-- ============================================================

CREATE MATERIALIZED VIEW IF NOT EXISTS mart.mv_monthly_sales_by_store AS
SELECT ds.store_id, ds.name AS store_name,
       dt.year, dt.month,
       SUM(fs.amount) AS total_sales,
       COUNT(*) AS total_transactions
FROM mart.fact_sales fs
JOIN mart.dim_store ds ON ds.store_key = fs.store_key
JOIN mart.dim_time dt  ON dt.time_key = fs.time_key
GROUP BY ds.store_id, ds.name, dt.year, dt.month;

CREATE UNIQUE INDEX IF NOT EXISTS idx_mv_monthly_sales_store_month
    ON mart.mv_monthly_sales_by_store (store_id, year, month);

-- رفرش شبانه (باید با یه cron job یا pg_cron زمان‌بندی بشه)
-- REFRESH MATERIALIZED VIEW CONCURRENTLY mart.mv_monthly_sales_by_store;

-- تست سرعت: مقایسه‌ی خواندن از View در برابر کوئریِ مستقیم روی Fact_Sales
EXPLAIN ANALYZE
SELECT * FROM mart.mv_monthly_sales_by_store
WHERE year = EXTRACT(YEAR FROM CURRENT_DATE)::int
  AND month = EXTRACT(MONTH FROM CURRENT_DATE)::int;


-- ============================================================
-- مقایسه سرعت OLTP در برابر OLAP (برای تکلیف بند ۴)
-- ============================================================

-- کوئریِ معادل روی دیتابیسِ تراکنشیِ اصلی (OLTP)
EXPLAIN ANALYZE
SELECT o.store_id, DATE_TRUNC('month', o.created_at) AS month, SUM(oi.quantity * oi.price)
FROM orders o
JOIN order_items oi ON oi.order_id = o.id
WHERE o.status = 'paid'
GROUP BY o.store_id, DATE_TRUNC('month', o.created_at);

-- همون گزارش روی دیتا مارت (OLAP)
EXPLAIN ANALYZE
SELECT store_id, year, month, total_sales
FROM mart.mv_monthly_sales_by_store;
