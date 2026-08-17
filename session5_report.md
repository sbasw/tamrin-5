# گزارش دیتا مارت — DataPulse — جلسه ۵

## تمرین ۱: شناسایی ابعاد و حقایق

### جدول‌های حقیقت (Fact Tables) انتخاب‌شده

| جدول حقیقت | چرا مناسبه |
|---|---|
| **Fact_Sales** | هر ردیف = یک فروش (سطح order_item)؛ شامل مبلغ، تعداد، تخفیف — قابل جمع‌بندی هست و بیشترین ارزش تحلیلی رو داره |
| Fact_Sessions | برای تحلیل رفتار ورود کاربران؛ در این مرحله پیاده‌سازی نشد (نیاز به لاگ session داره) |
| Fact_Clicks | برای تحلیل رفتار کلیک؛ در این مرحله پیاده‌سازی نشد (نیاز به event tracking داره) |

> در این فایل فقط **Fact_Sales** پیاده‌سازی شد چون داده‌ی خامش (orders + order_items) از قبل در OLTP موجوده.

### جدول‌های بُعد (Dimension Tables) انتخاب‌شده

| بُعد | فیلدهای کلیدی |
|---|---|
| Dim_User | user_id, name, email, city, signup_date |
| Dim_Product | product_id, name, category, brand, price |
| Dim_Store | store_id, name, city, signup_date |
| Dim_Time | full_date, year, month, day, quarter, day_of_week, is_weekend, season |

> Dim_Date به‌عنوان جدول جدا پیاده‌سازی نشد؛ ویژگی‌هاش (تاریخ کامل، روز هفته) داخل **Dim_Time** ادغام شدن تا از پیچیدگیِ اضافه و JOIN بیشتر جلوگیری بشه.

---

## تمرین ۲ و ۳: Star Schema و ETL

جدول‌ها و اسکریپت‌های ETL در فایل `session5_datamart_star_schema.sql` پیاده‌سازی شدن. خلاصه‌ی معماری:

```
                Dim_Time
                    |
Dim_User -- Fact_Sales -- Dim_Product
                    |
                Dim_Store
```

- کلیدها: `surrogate key` (SERIAL) در هر بُعد + `natural key` اصلی از OLTP برای ردیابی
- `Fact_Sales` شامل: user_key, product_key, store_key, time_key, quantity, amount, discount

---

## تمرین ۴: کوئری‌های تحلیلی

۴ کوئریِ خواسته‌شده + ۴ تحلیل پیشرفته (time-series، همبستگی، سبد خرید، رگرسیون) در فایل SQL نوشته شدن.

---

## مقایسه سرعت OLTP در برابر OLAP

| کوئری | زمان روی OLTP (ms) | زمان روی دیتا مارت (ms) | نسبت بهبود |
|---|---|---|---|
| گزارش فروش ماهانه به تفکیک فروشگاه |  |  |  |

> عددها رو از خروجی `EXPLAIN ANALYZE` دو کوئریِ انتهای فایل SQL پر کن.

---

## سناریوی تحلیلی جدید (برای جلسه بعد)

سناریویی که دیتا مارتِ فعلی نمی‌تونه پاسخ بده:

- ...

(این بخش رو بر اساسِ نیازِ واقعیِ پروژه تکمیل کن — مثلاً تحلیلی که نیاز به Fact_Sessions یا Fact_Clicks داره چون این‌ها هنوز پیاده‌سازی نشدن.)
