# B2C Growth & Customer Analytics — SQL Project

**Author:** Huynh Nguyen Dang Khoa  
**Tool:** Google BigQuery (SQL)  
**Dataset:** [E-Commerce Transactions — Kaggle](https://www.kaggle.com/datasets/bytadit/transactional-ecommerce)  
**Status:** Ongoing (Mar 2025 – Present)

---

## Project Overview

This project simulates the kind of growth and customer analytics work done inside a B2C digital platform — analyzing how users acquire, transact, and retain over time. The analysis is structured to answer real business questions a growth or product marketing team would ask, using a publicly available e-commerce transaction dataset uploaded to BigQuery.

**Business questions answered:**
1. What are the monthly revenue trends — and is growth accelerating or slowing?
2. How much revenue comes from new users vs. returning users each month?
3. Who are the highest-value users, and how do we identify them at scale?
4. What does user retention look like month over month?
5. Which acquisition channels produce the highest-value users?

---

## Dataset Schema

| Table | Key Columns | Description |
|---|---|---|
| `orders` | order_id, user_id, order_date, total_amount, status | All transactions |
| `order_items` | order_id, product_id, quantity, unit_price | Line items per order |
| `users` | user_id, registered_date, city, channel | User profile & acquisition source |

---

## Analysis Structure

### Section 1 — Data Cleaning
Before any analysis, the raw data is cleaned and validated.

**Techniques:** `TRIM`, `REGEXP_REPLACE`, `CASE WHEN`, `NULL` handling

- Standardized city name formatting (lowercase, extra whitespace removal)
- Flagged cancelled and returned orders for exclusion from revenue metrics
- Identified users with missing or invalid registration dates

> *Why this matters: Downstream aggregations (revenue, retention) are only reliable if the input data is consistent. This step mirrors what a growth analyst would do before presenting numbers to a management team.*

---

### Section 2 — Monthly Revenue Trend Analysis
**Techniques:** `DATE_TRUNC`, `GROUP BY`, `LAG()` window function

- Calculated monthly revenue, order volume, and active user count
- Computed month-over-month (MoM) growth rate using `LAG()` to compare each month against the previous

**Sample output structure:**

| Month | Revenue | MoM Growth % |
|---|---|---|
| 2024-01 | 48,320 | — |
| 2024-02 | 53,105 | +9.9% |
| 2024-03 | 61,480 | +15.8% |

---

### Section 3 — New vs. Returning User Segmentation
**Techniques:** CTE, `MIN()`, `JOIN`, `CASE WHEN`

- Identified each user's first-ever order date using a CTE
- Tagged every subsequent order as either `new_user` or `returning_user`
- Aggregated monthly revenue split by user type to track retention quality

> *Relevant to growth marketing: A platform with healthy retention should see returning user revenue grow proportionally over time. This analysis makes that visible.*

---

### Section 4 — High-Value User Identification (LTV & RFM)
**Techniques:** Window functions (`RANK`, `NTILE`), CTEs, `DATE_DIFF`, `SAFE_DIVIDE`

**4a — LTV Estimation:**
- Calculated per-user: order count, total spend, avg order value, customer lifespan
- Estimated annualized LTV as `(total_spent / lifespan_days) × 365`
- Ranked all users by total spend using `RANK() OVER`

**4b — RFM Segmentation:**
- Scored each user on Recency (R), Frequency (F), and Monetary value (M) using `NTILE(4)` quartile scoring
- Combined scores into 4 segments: **Champions**, **Loyal Users**, **At Risk**, **Churned / Dormant**

| RFM Segment | Description | Action |
|---|---|---|
| Champions | High R + F + M | Reward, upsell |
| Loyal Users | Consistent buyers, moderate spend | Nurture, increase AOV |
| At Risk | Previously active, now lapsing | Re-engagement campaigns |
| Churned / Dormant | Low on all dimensions | Win-back or suppress |

---

### Section 5 — Monthly User Retention
**Techniques:** Self-`JOIN`, `DATE_TRUNC`, `DATE_ADD`, `SAFE_DIVIDE`

- For each month, identified users active in month M who also transacted in month M+1
- Calculated retention rate as `retained_next_month / users_this_month × 100`

> *Retention rate is one of the most critical metrics for a B2C app. Declining retention signals a product or engagement problem before it shows up in revenue.*

---

### Section 6 — Acquisition Channel Performance
**Techniques:** `LEFT JOIN`, `GROUP BY`, `SAFE_DIVIDE`

- Joined user acquisition channel data with order history
- Compared channels by: total users, revenue, revenue per user, orders per user

> *Not all acquisition channels produce equal-value users. This analysis helps growth teams allocate budget toward channels with better downstream LTV, not just volume.*

---

## Skills Demonstrated

| Level | Skills Used |
|---|---|
| Basic | SELECT, WHERE, GROUP BY, ORDER BY, aggregation functions |
| Intermediate | JOINs, CTEs, subqueries, CASE WHEN, NULL handling, REGEXP |
| Advanced | Window functions (LAG, RANK, NTILE), self-JOINs, SAFE_DIVIDE, DATE functions |

---

## Files

```
/sql
  analysis.sql     ← All 6 analysis sections with comments
/report
  analysis_report.pdf  ← Summary report with findings & business recommendations
README.md
```

---

## Key Takeaways

This project was built to develop and demonstrate the SQL and analytical thinking required for data-driven growth marketing roles — specifically around the questions that matter in B2C platforms: who are your best users, where do they come from, and are you keeping them.
