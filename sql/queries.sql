-- 1. Простая выборка с WHERE, ORDER BY, LIMIT
-- Задача: Вывести топ-5 самых дорогих активных тарифных планов
SELECT
    plan_id,
    title,
    base_price
FROM plans
WHERE is_active = TRUE
ORDER BY base_price DESC
LIMIT 5;

-- 2. INNER JOIN по 3 и более таблицам (Вариант 1: 4 таблицы)
-- Задача: Получить реестр активных подписок с ФИО клиента, названием тарифа и периодом списания
SELECT
    s.subscription_id,
    u.full_name AS client_name,
    u.email,
    p.title AS plan_title,
    bp.name AS billing_period,
    p.base_price,
    s.next_billing_date
FROM subscriptions s
         INNER JOIN users u ON s.user_id = u.user_id
         INNER JOIN plans p ON s.plan_id = p.plan_id
         INNER JOIN billing_periods bp ON p.period_id = bp.period_id
         INNER JOIN subscription_statuses ss ON s.status_id = ss.status_id
WHERE ss.code = 'active'
ORDER BY s.next_billing_date ASC
LIMIT 15;

-- 3. INNER JOIN по 3 и более таблицам (Вариант 2: 3 таблицы)
-- Задача: Показать состав каждого тарифного плана (какие товары/услуги и в каком количестве входят)
SELECT
    p.title AS plan_title,
    i.name AS item_name,
    i.item_type,
    pi.quantity,
    i.unit_price,
    (pi.quantity * i.unit_price) AS items_retail_sum
FROM plans p
         INNER JOIN plan_items pi ON p.plan_id = pi.plan_id
         INNER JOIN items i ON pi.item_id = i.item_id
ORDER BY p.plan_id, i.name;

-- 4. LEFT JOIN (поиск записей без связанных данных - Вариант 1)
-- Задача: Найти зарегистрированных клиентов, которые еще не оформили ни одной подписки (для отдела маркетинга)
SELECT
    u.user_id,
    u.full_name,
    u.email,
    u.phone,
    u.created_at
FROM users u
         LEFT JOIN subscriptions s ON u.user_id = s.user_id
WHERE u.role = 'client' AND s.subscription_id IS NULL
ORDER BY u.created_at DESC;

-- 5. LEFT JOIN (поиск записей без связанных данных - Вариант 2)
-- Задача: Найти тарифные планы, на которые не оформлено ни одной подписки
SELECT
    p.plan_id,
    p.title,
    p.base_price,
    p.is_active
FROM plans p
         LEFT JOIN subscriptions s ON p.plan_id = s.plan_id
WHERE s.subscription_id IS NULL;

-- 6. GROUP BY, агрегаты, HAVING (Вариант 1)
-- Задача: Вывести тарифные планы с выручкой по успешным платежам более 25 000 руб.
SELECT
    p.title AS plan_title,
    COUNT(pay.payment_id) AS successful_payments_count,
    SUM(pay.amount) AS total_revenue,
    ROUND(AVG(pay.amount), 2) AS avg_payment
FROM plans p
         INNER JOIN subscriptions s ON p.plan_id = s.plan_id
         INNER JOIN payments pay ON s.subscription_id = pay.subscription_id
WHERE pay.status = 'success'
GROUP BY p.plan_id, p.title
HAVING SUM(pay.amount) > 25000
ORDER BY total_revenue DESC;

-- 7. GROUP BY, агрегаты, HAVING (Вариант 2)
-- Задача: Найти клиентов, у которых оформлено 3 и более подписок (лояльные клиенты)
SELECT
    u.user_id,
    u.full_name,
    u.email,
    COUNT(s.subscription_id) AS total_subscriptions,
    MIN(s.start_date) AS first_subscription_date
FROM users u
         INNER JOIN subscriptions s ON u.user_id = s.user_id
GROUP BY u.user_id, u.full_name, u.email
HAVING COUNT(s.subscription_id) >= 3
ORDER BY total_subscriptions DESC, u.full_name ASC;

-- 8. Подзапрос (скалярный в WHERE)
-- Задача: Найти товары и услуги, цена которых выше средней стоимости по всему каталогу
SELECT
    item_id,
    name,
    item_type,
    unit_price,
    ROUND(unit_price - (SELECT AVG(unit_price) FROM items), 2) AS diff_from_avg
FROM items
WHERE unit_price > (SELECT AVG(unit_price) FROM items)
ORDER BY unit_price DESC;

-- 9. Подзапрос (EXISTS / NOT EXISTS)
-- Задача: Найти подписки, по которым был хотя бы один возврат средств (refunded)
SELECT
    s.subscription_id,
    u.full_name,
    p.title AS plan_title,
    s.start_date
FROM subscriptions s
         INNER JOIN users u ON s.user_id = u.user_id
         INNER JOIN plans p ON s.plan_id = p.plan_id
WHERE EXISTS (
    SELECT 1
    FROM payments pay
    WHERE pay.subscription_id = s.subscription_id
      AND pay.status = 'refunded'
);

-- 10. Подзапрос (IN)
-- Задача: Вывести список клиентов, у которых есть доставки в статусе 'in_transit' (в пути)
SELECT
    user_id,
    full_name,
    phone
FROM users
WHERE user_id IN (
    SELECT DISTINCT s.user_id
    FROM subscriptions s
             INNER JOIN deliveries d ON s.subscription_id = d.subscription_id
    WHERE d.status = 'in_transit'
)
ORDER BY full_name;

-- 11. CTE (WITH)
-- Задача: Рассчитать LTV (суммарную выручку) по каждому клиенту и сравнить со средним LTV по базе
WITH client_ltv AS (
    SELECT
        u.user_id,
        u.full_name,
        COUNT(DISTINCT s.subscription_id) AS subs_count,
        COALESCE(SUM(pay.amount), 0) AS total_spent
    FROM users u
             LEFT JOIN subscriptions s ON u.user_id = s.user_id
             LEFT JOIN payments pay ON s.subscription_id = pay.subscription_id AND pay.status = 'success'
    WHERE u.role = 'client'
    GROUP BY u.user_id, u.full_name
)
SELECT
    user_id,
    full_name,
    subs_count,
    total_spent,
    ROUND((SELECT AVG(total_spent) FROM client_ltv WHERE total_spent > 0), 2) AS avg_active_client_ltv
FROM client_ltv
WHERE total_spent > (SELECT AVG(total_spent) FROM client_ltv WHERE total_spent > 0)
ORDER BY total_spent DESC
LIMIT 15;

-- 12. Оконная функция (RANK / DENSE_RANK и SUM() OVER)
-- Задача: Проранжировать тарифы по выручке и посчитать накопительный итог и долю каждого тарифа в общей выручке
SELECT
    p.title AS plan_title,
    SUM(pay.amount) AS plan_revenue,
    RANK() OVER (ORDER BY SUM(pay.amount) DESC) AS revenue_rank,
    SUM(SUM(pay.amount)) OVER (ORDER BY SUM(pay.amount) DESC) AS cumulative_revenue,
    ROUND(100.0 * SUM(pay.amount) / SUM(SUM(pay.amount)) OVER (), 2) AS revenue_share_pct
FROM plans p
         INNER JOIN subscriptions s ON p.plan_id = s.plan_id
         INNER JOIN payments pay ON s.subscription_id = pay.subscription_id
WHERE pay.status = 'success'
GROUP BY p.plan_id, p.title
ORDER BY revenue_rank;

-- 13. Оконная функция (ROW_NUMBER() OVER PARTITION BY)
-- Задача: Получить последний (самый свежий) платеж по каждой подписке
WITH ranked_payments AS (
    SELECT
        payment_id,
        subscription_id,
        amount,
        paid_at,
        status,
        ROW_NUMBER() OVER (PARTITION BY subscription_id ORDER BY paid_at DESC) AS rn
    FROM payments
)
SELECT
    payment_id,
    subscription_id,
    amount,
    paid_at,
    status
FROM ranked_payments
WHERE rn = 1
ORDER BY subscription_id
LIMIT 15;

-- 14. Операции над множествами (EXCEPT / UNION)
-- Задача: Найти товары и услуги, которые есть в каталоге, но пока не включены ни в один тарифный план (EXCEPT)
SELECT item_id, name, item_type, unit_price
FROM items
EXCEPT
SELECT i.item_id, i.name, i.item_type, i.unit_price
FROM items i
         INNER JOIN plan_items pi ON i.item_id = pi.item_id
ORDER BY item_id;

-- 15. Выражения CASE, работа с датами и строками
-- Задача: Сформировать отчет по доставкам с проверкой своевременности, форматированием адреса и обработкой NULL
SELECT
    d.delivery_id,
    UPPER(SPLIT_PART(d.delivery_address, ',', 1)) AS city,
    d.scheduled_date,
    COALESCE(TO_CHAR(d.delivered_at, 'DD.MM.YYYY HH24:MI'), 'Ожидается вручение') AS actual_delivery_time,
    CASE
        WHEN d.status = 'canceled' THEN 'Доставка отменена'
        WHEN d.delivered_at IS NULL AND d.scheduled_date < CURRENT_DATE THEN 'Просрочена'
        WHEN d.delivered_at IS NULL THEN 'В процессе доставки'
        WHEN d.delivered_at::date <= d.scheduled_date THEN 'Доставлено вовремя'
        ELSE 'Доставлено с задержкой на ' || (d.delivered_at::date - d.scheduled_date) || ' дн.'
END AS delivery_sla_status
FROM deliveries d
ORDER BY d.delivery_id
LIMIT 20;

-- 16. Представление (CREATE VIEW)
-- Задача: Создать представление для менеджеров со сводной информацией по всем подпискам клиентов
CREATE OR REPLACE VIEW v_subscriptions_overview AS
SELECT
    s.subscription_id,
    u.full_name AS client_name,
    u.email AS client_email,
    u.phone AS client_phone,
    p.title AS plan_title,
    bp.name AS billing_period,
    p.base_price AS plan_price,
    ss.name AS status_name,
    s.start_date,
    s.next_billing_date,
    CASE WHEN s.auto_renew THEN 'Включено' ELSE 'Отключено' END AS auto_renew_label,
    (SELECT COUNT(*) FROM payments pay WHERE pay.subscription_id = s.subscription_id AND pay.status = 'success') AS paid_periods_count
FROM subscriptions s
         INNER JOIN users u ON s.user_id = u.user_id
         INNER JOIN plans p ON s.plan_id = p.plan_id
         INNER JOIN billing_periods bp ON p.period_id = bp.period_id
         INNER JOIN subscription_statuses ss ON s.status_id = ss.status_id;

-- Пример использования представления:
SELECT * FROM v_subscriptions_overview
WHERE status_name = 'Активна'
ORDER BY next_billing_date ASC
LIMIT 10;