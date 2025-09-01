-- Ограничиваем транзакции нужным периодом
CREATE TEMPORARY TABLE tcs AS
SELECT 
    t.date_new,
    t.id_check,
    t.ID_client,
    t.Count_products,
    t.Sum_payment,
    MONTH(t.date_new) AS month_num,
    YEAR(t.date_new) AS year_num
FROM Transactions t
WHERE t.date_new >= '2015-06-01'
  AND t.date_new < '2016-06-01';
  
  
-- 1. Находим клиентов с непрерывной активностью (12 месяцев)
CREATE TEMPORARY TABLE active_months AS
SELECT ID_client
FROM tcs
GROUP BY ID_client
HAVING COUNT(DISTINCT DATE_FORMAT(date_new, '%Y-%m')) = 12;



-- Метрики по клиенту (средний чек, среднее за месяц, количество операций)
CREATE TEMPORARY TABLE client_stats AS
SELECT 
    c.ID_client,
    COUNT(DISTINCT DATE_FORMAT(t.date_new, '%Y-%m')) AS months_active,
    COUNT(t.id_check) AS total_operations,
    SUM(t.Sum_payment) AS total_sum,
    AVG(t.Sum_payment) AS avg_check,
    SUM(t.Sum_payment)/COUNT(DISTINCT DATE_FORMAT(t.date_new, '%Y-%m')) AS avg_month_sum
FROM Customers c
JOIN tcs t ON c.ID_client = t.ID_client
GROUP BY c.ID_client;

-- Теперь можно вывести только непрерывных клиентов:
SELECT 
    cs.ID_client,
    cs.avg_check,
    cs.avg_month_sum,
    cs.total_operations
FROM client_stats cs
JOIN active_months am ON cs.ID_client = am.ID_client;


-- 2. Метрики в разрезе месяцев
CREATE TEMPORARY TABLE monthly_stats AS
SELECT 
    YEAR(date_new) AS y,
    MONTH(date_new) AS m,
    AVG(Sum_payment) AS avg_check,
    COUNT(id_check) / COUNT(DISTINCT ID_client) AS avg_ops_per_client,
    COUNT(DISTINCT ID_client) AS active_clients,
    COUNT(id_check) AS total_operations,
    SUM(Sum_payment) AS total_sum
FROM tcs
GROUP BY YEAR(date_new), MONTH(date_new);


SELECT 
    m.y, m.m,
    m.avg_check,
    m.avg_ops_per_client,
    m.active_clients,
    m.total_operations,
    m.total_sum,
    m.total_operations / t.total_ops_year * 100 AS percent_operations_year,
    m.total_sum / t.total_sum_year * 100 AS percent_sum_year
FROM monthly_stats m
JOIN (
    SELECT 
        COUNT(*) AS total_ops_year,
        SUM(Sum_payment) AS total_sum_year
    FROM tcs
) t;


-- Половое распределение (M/F/NA) с долей затрат
CREATE TEMPORARY TABLE gender_monthly AS
SELECT 
    YEAR(t.date_new) AS y,
    MONTH(t.date_new) AS m,
    c.Gender,
    COUNT(t.id_check) AS operations,
    SUM(t.Sum_payment) AS sum_spent
FROM tx t
JOIN Customers c ON t.ID_client = c.ID_client
GROUP BY YEAR(t.date_new), MONTH(t.date_new), c.Gender;


SELECT 
    y, m, Gender,
    operations,
    sum_spent,
    operations / SUM(operations) OVER (PARTITION BY y,m) * 100 AS percent_operations,
    sum_spent / SUM(sum_spent) OVER (PARTITION BY y,m) * 100 AS percent_sum
FROM gender_monthly
ORDER BY y, m, Gender;


-- 3. Возрастные группы (шаг 10 лет + NA)

CREATE TEMPORARY TABLE age_groups AS
SELECT 
    CASE 
        WHEN c.age IS NULL THEN 'NA'
        ELSE CONCAT(FLOOR(c.age/10)*10, '-', FLOOR(c.age/10)*10 + 9)
    END AS age_group,
    t.date_new,
    t.id_check,
    t.Sum_payment
FROM tCS t
LEFT JOIN Customers c ON t.ID_client = c.ID_client;



-- За весь период:
SELECT 
    age_group,
    COUNT(id_check) AS operations,
    SUM(Sum_payment) AS total_sum
FROM age_groups
GROUP BY age_group;



-- Поквартально:
SELECT 
    YEAR(date_new) AS y,
    QUARTER(date_new) AS q,
    age_group,
    COUNT(id_check) AS operations,
    SUM(Sum_payment) AS total_sum,
    AVG(Sum_payment) AS avg_check,
    COUNT(id_check) / SUM(COUNT(id_check)) OVER (PARTITION BY YEAR(date_new), QUARTER(date_new)) * 100 AS percent_operations,
    SUM(Sum_payment) / SUM(SUM(Sum_payment)) OVER (PARTITION BY YEAR(date_new), QUARTER(date_new)) * 100 AS percent_sum
FROM age_groups
GROUP BY YEAR(date_new), QUARTER(date_new), age_group
ORDER BY y, q, age_group;
