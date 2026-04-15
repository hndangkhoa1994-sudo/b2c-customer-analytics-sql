-- ============================================================
-- B2C Growth & Customer Analytics | BigQuery SQL Project
-- Dataset: E-Commerce Transactions (Kaggle)
-- Author : Huynh Nguyen Dang Khoa
-- Updated: April 2025 – Present
-- ============================================================
-- Schema assumed:
--   orders        (order_id, user_id, order_date, total_amount, status)
--   order_items   (order_id, product_id, quantity, unit_price)
--   users         (user_id, registered_date, city, channel)
-- ============================================================


-- ============================================================
-- SECTION 1: DATA CLEANING
-- Objective: Ensure reliable data before any analysis
-- Skills   : TRIM, REGEXP_REPLACE, CASE WHEN, NULL handling
-- ============================================================

-- 1.1 Standardize city names (remove extra spaces, fix casing)
SELECT
  user_id,
  TRIM(REGEXP_REPLACE(LOWER(city), r'\s+', ' ')) AS city_clean,
  channel,
  registered_date
FROM `project.dataset.users`;


-- 1.2 Flag and exclude cancelled/returned orders from revenue analysis
SELECT
  order_id,
  user_id,
  order_date,
  total_amount,
  status,
  CASE
    WHEN status IN ('cancelled', 'returned') THEN 'excluded'
    ELSE 'valid'
  END AS revenue_flag
FROM `project.dataset.orders`;


-- 1.3 Identify users with missing or invalid registration dates
SELECT
  user_id,
  registered_date,
  CASE
    WHEN registered_date IS NULL               THEN 'missing_date'
    WHEN registered_date > CURRENT_DATE()      THEN 'future_date_error'
    ELSE 'valid'
  END AS date_quality_flag
FROM `project.dataset.users`;


-- ============================================================
-- SECTION 2: REVENUE TREND ANALYSIS
-- Objective: Track monthly revenue to identify growth patterns
-- Skills   : DATE_TRUNC, GROUP BY, ORDER BY, aggregation
-- ============================================================

-- 2.1 Monthly revenue (valid orders only)
SELECT
  DATE_TRUNC(order_date, MONTH)   AS month,
  COUNT(DISTINCT order_id)        AS total_orders,
  COUNT(DISTINCT user_id)         AS active_users,
  ROUND(SUM(total_amount), 2)     AS total_revenue,
  ROUND(AVG(total_amount), 2)     AS avg_order_value
FROM `project.dataset.orders`
WHERE status NOT IN ('cancelled', 'returned')
GROUP BY 1
ORDER BY 1;


-- 2.2 Month-over-month revenue growth rate (window function)
WITH monthly_revenue AS (
  SELECT
    DATE_TRUNC(order_date, MONTH)  AS month,
    ROUND(SUM(total_amount), 2)    AS revenue
  FROM `project.dataset.orders`
  WHERE status NOT IN ('cancelled', 'returned')
  GROUP BY 1
)
SELECT
  month,
  revenue,
  LAG(revenue) OVER (ORDER BY month)                              AS prev_month_revenue,
  ROUND(
    SAFE_DIVIDE(revenue - LAG(revenue) OVER (ORDER BY month),
                LAG(revenue) OVER (ORDER BY month)) * 100, 1
  )                                                               AS mom_growth_pct
FROM monthly_revenue
ORDER BY month;


-- ============================================================
-- SECTION 3: USER SEGMENTATION — NEW vs. RETURNING
-- Objective: Understand acquisition vs. retention dynamics
-- Skills   : DATE_DIFF, CASE WHEN, CTEs, JOIN
-- ============================================================

-- 3.1 Classify each order as from a new or returning user
--     (new = first order ever placed by that user)
WITH first_orders AS (
  SELECT
    user_id,
    MIN(order_date) AS first_order_date
  FROM `project.dataset.orders`
  WHERE status NOT IN ('cancelled', 'returned')
  GROUP BY user_id
)
SELECT
  o.order_id,
  o.user_id,
  o.order_date,
  o.total_amount,
  CASE
    WHEN o.order_date = f.first_order_date THEN 'new_user'
    ELSE 'returning_user'
  END AS user_type
FROM `project.dataset.orders` o
JOIN first_orders f USING (user_id)
WHERE o.status NOT IN ('cancelled', 'returned');


-- 3.2 Monthly split: new vs. returning users & their revenue contribution
WITH first_orders AS (
  SELECT user_id, MIN(order_date) AS first_order_date
  FROM `project.dataset.orders`
  WHERE status NOT IN ('cancelled', 'returned')
  GROUP BY user_id
),
tagged_orders AS (
  SELECT
    DATE_TRUNC(o.order_date, MONTH)  AS month,
    CASE
      WHEN o.order_date = f.first_order_date THEN 'new_user'
      ELSE 'returning_user'
    END                              AS user_type,
    o.user_id,
    o.total_amount
  FROM `project.dataset.orders` o
  JOIN first_orders f USING (user_id)
  WHERE o.status NOT IN ('cancelled', 'returned')
)
SELECT
  month,
  user_type,
  COUNT(DISTINCT user_id)       AS unique_users,
  ROUND(SUM(total_amount), 2)   AS revenue
FROM tagged_orders
GROUP BY 1, 2
ORDER BY 1, 2;


-- ============================================================
-- SECTION 4: HIGH-VALUE USER IDENTIFICATION (LTV & RFM)
-- Objective: Identify top users by purchase frequency & LTV
-- Skills   : Window functions, RANK, CTEs, NTILE
-- ============================================================

-- 4.1 Per-user purchase metrics
WITH user_metrics AS (
  SELECT
    user_id,
    COUNT(DISTINCT order_id)                               AS order_count,
    ROUND(SUM(total_amount), 2)                            AS total_spent,
    ROUND(AVG(total_amount), 2)                            AS avg_order_value,
    DATE_DIFF(MAX(order_date), MIN(order_date), DAY)       AS customer_lifespan_days,
    MAX(order_date)                                        AS last_order_date,
    DATE_DIFF(CURRENT_DATE(), MAX(order_date), DAY)        AS days_since_last_order
  FROM `project.dataset.orders`
  WHERE status NOT IN ('cancelled', 'returned')
  GROUP BY user_id
)
SELECT
  user_id,
  order_count,
  total_spent,
  avg_order_value,
  customer_lifespan_days,
  days_since_last_order,
  -- LTV approximation: total spent over observed lifespan
  ROUND(
    SAFE_DIVIDE(total_spent, NULLIF(customer_lifespan_days, 0)) * 365, 2
  )                                                        AS estimated_annual_ltv,
  -- Rank all users by total spend
  RANK() OVER (ORDER BY total_spent DESC)                  AS spend_rank
FROM user_metrics
ORDER BY total_spent DESC;


-- 4.2 RFM segmentation using NTILE (quartile scoring)
WITH user_metrics AS (
  SELECT
    user_id,
    DATE_DIFF(CURRENT_DATE(), MAX(order_date), DAY)  AS recency_days,
    COUNT(DISTINCT order_id)                          AS frequency,
    ROUND(SUM(total_amount), 2)                       AS monetary
  FROM `project.dataset.orders`
  WHERE status NOT IN ('cancelled', 'returned')
  GROUP BY user_id
),
rfm_scores AS (
  SELECT
    user_id,
    recency_days,
    frequency,
    monetary,
    -- Lower recency = better → reverse quartile
    5 - NTILE(4) OVER (ORDER BY recency_days ASC)    AS r_score,
    NTILE(4) OVER (ORDER BY frequency ASC)            AS f_score,
    NTILE(4) OVER (ORDER BY monetary ASC)             AS m_score
  FROM user_metrics
)
SELECT
  user_id,
  recency_days,
  frequency,
  monetary,
  r_score,
  f_score,
  m_score,
  (r_score + f_score + m_score)                        AS rfm_total,
  CASE
    WHEN (r_score + f_score + m_score) >= 11 THEN 'Champions'
    WHEN (r_score + f_score + m_score) >= 8  THEN 'Loyal Users'
    WHEN (r_score + f_score + m_score) >= 5  THEN 'At Risk'
    ELSE 'Churned / Dormant'
  END                                                  AS rfm_segment
FROM rfm_scores
ORDER BY rfm_total DESC;


-- ============================================================
-- SECTION 5: RETENTION ANALYSIS
-- Objective: Measure how well the platform retains users
-- Skills   : Self-JOIN, DATE_TRUNC, COUNTIF, window functions
-- ============================================================

-- 5.1 Monthly retention: users who ordered in month M and returned in M+1
WITH monthly_users AS (
  SELECT DISTINCT
    user_id,
    DATE_TRUNC(order_date, MONTH) AS active_month
  FROM `project.dataset.orders`
  WHERE status NOT IN ('cancelled', 'returned')
)
SELECT
  m1.active_month                                   AS cohort_month,
  COUNT(DISTINCT m1.user_id)                        AS users_this_month,
  COUNT(DISTINCT m2.user_id)                        AS retained_next_month,
  ROUND(
    SAFE_DIVIDE(COUNT(DISTINCT m2.user_id),
                COUNT(DISTINCT m1.user_id)) * 100, 1
  )                                                 AS retention_rate_pct
FROM monthly_users m1
LEFT JOIN monthly_users m2
  ON  m1.user_id = m2.user_id
  AND m2.active_month = DATE_ADD(m1.active_month, INTERVAL 1 MONTH)
GROUP BY 1
ORDER BY 1;


-- ============================================================
-- SECTION 6: ACQUISITION CHANNEL ANALYSIS
-- Objective: Evaluate which channels bring highest-value users
-- Skills   : JOIN, GROUP BY, aggregation, SAFE_DIVIDE
-- ============================================================

SELECT
  u.channel,
  COUNT(DISTINCT u.user_id)                               AS total_users,
  COUNT(DISTINCT o.order_id)                              AS total_orders,
  ROUND(SUM(o.total_amount), 2)                           AS total_revenue,
  ROUND(SAFE_DIVIDE(SUM(o.total_amount),
                    COUNT(DISTINCT u.user_id)), 2)        AS revenue_per_user,
  ROUND(SAFE_DIVIDE(COUNT(DISTINCT o.order_id),
                    COUNT(DISTINCT u.user_id)), 2)        AS orders_per_user
FROM `project.dataset.users` u
LEFT JOIN `project.dataset.orders` o
  ON u.user_id = o.user_id
  AND o.status NOT IN ('cancelled', 'returned')
GROUP BY 1
ORDER BY revenue_per_user DESC;
