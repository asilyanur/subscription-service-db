-- 1. СКАЛЯРНАЯ ФУНКЦИЯ РАСЧЕТА: fn_calculate_plan_saving
-- Назначение: Рассчитывает реальную выгоду (экономию в рублях) для клиента
--             при покупке тарифного плана по сравнению с покупкой входящих
--             в него товаров/услуг по розничным ценам.
-- Параметры: p_plan_id (INTEGER) — идентификатор тарифного плана.
-- Возвращает: NUMERIC(10, 2) — сумма экономии (или 0, если тариф не найден).
CREATE OR REPLACE FUNCTION fn_calculate_plan_saving(p_plan_id INTEGER)
RETURNS NUMERIC(10, 2)
LANGUAGE plpgsql
AS $$
DECLARE
v_plan_price NUMERIC(10, 2);
    v_retail_sum NUMERIC(10, 2);
BEGIN
SELECT base_price INTO v_plan_price
FROM plans
WHERE plan_id = p_plan_id;

IF NOT FOUND THEN
        RETURN 0.00;
END IF;

SELECT COALESCE(SUM(pi.quantity * i.unit_price), 0) INTO v_retail_sum
FROM plan_items pi
         JOIN items i ON pi.item_id = i.item_id
WHERE pi.plan_id = p_plan_id;

RETURN GREATEST(v_retail_sum - v_plan_price, 0.00);
END;
$$;

-- Пример вызова скалярной функции:
SELECT
    plan_id,
    title,
    base_price AS subscription_price,
    fn_calculate_plan_saving(plan_id) AS saving_rub
FROM plans
WHERE is_active = TRUE
ORDER BY saving_rub DESC;


-- 2. ТАБЛИЧНАЯ ФУНКЦИЯ (RETURNS TABLE): fn_revenue_report_by_period
-- Назначение: Формирует финансовый отчет по выручке и количеству успешных
--             платежей в разрезе тарифов за указанный диапазон дат.
-- Параметры:
--   p_date_from (DATE) — начало отчетного периода;
--   p_date_to   (DATE) — конец отчетного периода.
CREATE OR REPLACE FUNCTION fn_revenue_report_by_period(
    p_date_from DATE,
    p_date_to DATE
)
RETURNS TABLE (
    plan_id INTEGER,
    plan_title VARCHAR(120),
    payments_count BIGINT,
    total_revenue NUMERIC(12, 2),
    avg_check NUMERIC(10, 2)
)
LANGUAGE plpgsql
AS $$
BEGIN
    IF p_date_from > p_date_to THEN
        RAISE EXCEPTION 'Дата начала (%) не может быть позже даты окончания (%)', p_date_from, p_date_to;
END IF;

RETURN QUERY
SELECT
    p.plan_id,
    p.title AS plan_title,
    COUNT(pay.payment_id) AS payments_count,
    COALESCE(SUM(pay.amount), 0.00)::NUMERIC(12, 2) AS total_revenue,
    COALESCE(ROUND(AVG(pay.amount), 2), 0.00)::NUMERIC(10, 2) AS avg_check
FROM plans p
         LEFT JOIN subscriptions s ON p.plan_id = s.plan_id
         LEFT JOIN payments pay ON s.subscription_id = pay.subscription_id
    AND pay.status = 'success'
    AND pay.paid_at::date BETWEEN p_date_from AND p_date_to
GROUP BY p.plan_id, p.title
ORDER BY total_revenue DESC;
END;
$$;

-- Пример вызова табличной функции за период:
SELECT * FROM fn_revenue_report_by_period('2026-04-01', '2026-10-31');


-- 3. ФУНКЦИЯ БИЗНЕС-ОПЕРАЦИИ С ПРОВЕРКАМИ: fn_subscribe_client
-- Назначение: Оформляет новую подписку клиенту с полным циклом проверок
--             бизнес-правил (существование клиента, активность тарифа,
--             отсутствие дублирующей активной подписки), создает первый
--             платеж и при необходимости планирует первую доставку.
-- Параметры:
--   p_user_id          (INTEGER) — ID клиента;
--   p_plan_id          (INTEGER) — ID тарифа;
--   p_payment_method   (VARCHAR) — способ оплаты ('card', 'sbp', 'wallet');
--   p_delivery_address (VARCHAR) — адрес доставки (опционально, DEFAULT NULL).
-- Возвращает: INTEGER — ID созданной подписки.
CREATE OR REPLACE FUNCTION fn_subscribe_client(
    p_user_id INTEGER,
    p_plan_id INTEGER,
    p_payment_method VARCHAR(30),
    p_delivery_address VARCHAR(255) DEFAULT NULL
)
RETURNS INTEGER
LANGUAGE plpgsql
AS $$
DECLARE
v_user_role VARCHAR(20);
    v_plan_active BOOLEAN;
    v_plan_price NUMERIC(10, 2);
    v_days_count INTEGER;
    v_active_status_id INTEGER;
    v_existing_sub_id INTEGER;
    v_new_sub_id INTEGER;
    v_new_payment_id INTEGER;
BEGIN
-- Проверка 1: существует ли пользователь и является ли он клиентом
SELECT role INTO v_user_role
FROM users
WHERE user_id = p_user_id;

IF NOT FOUND THEN
        RAISE EXCEPTION 'Пользователь с ID % не найден', p_user_id;
END IF;

    IF v_user_role <> 'client' THEN
        RAISE EXCEPTION 'Оформлять подписки могут только пользователи с ролью client (текущая роль: %)', v_user_role;
END IF;

-- Проверка 2: существует ли тариф и активен ли он
SELECT p.is_active, p.base_price, bp.days_count
INTO v_plan_active, v_plan_price, v_days_count
FROM plans p
         JOIN billing_periods bp ON p.period_id = bp.period_id
WHERE p.plan_id = p_plan_id;

IF NOT FOUND THEN
        RAISE EXCEPTION 'Тарифный план с ID % не существует', p_plan_id;
END IF;

    IF NOT v_plan_active THEN
        RAISE EXCEPTION 'Нельзя оформить подписку на архивный тариф (ID %)', p_plan_id;
END IF;

-- Получаем ID статуса 'active'
SELECT status_id INTO v_active_status_id
FROM subscription_statuses
WHERE code = 'active';

-- Проверка 3: нет ли у клиента уже активной подписки на этот же тариф (Бизнес-правило №4)
SELECT subscription_id INTO v_existing_sub_id
FROM subscriptions
WHERE user_id = p_user_id
  AND plan_id = p_plan_id
  AND status_id = v_active_status_id
LIMIT 1;

IF v_existing_sub_id IS NOT NULL THEN
        RAISE EXCEPTION 'У клиента (ID %) уже есть активная подписка (ID %) на данный тариф', p_user_id, v_existing_sub_id;
END IF;

-- Шаг 1: Создаем подписку
INSERT INTO subscriptions (user_id, plan_id, status_id, start_date, next_billing_date, auto_renew)
VALUES (
           p_user_id,
           p_plan_id,
           v_active_status_id,
           CURRENT_DATE,
           (CURRENT_DATE + (v_days_count || ' days')::interval)::date,
           TRUE
       )
RETURNING subscription_id INTO v_new_sub_id;

-- Шаг 2: Проводим первый платеж
INSERT INTO payments (subscription_id, amount, paid_at, payment_method, status)
VALUES (v_new_sub_id, v_plan_price, CURRENT_TIMESTAMP, p_payment_method, 'success')
RETURNING payment_id INTO v_new_payment_id;

-- Шаг 3: Если указан адрес, планируем доставку через 2 дня
IF p_delivery_address IS NOT NULL AND TRIM(p_delivery_address) <> '' THEN
        INSERT INTO deliveries (subscription_id, payment_id, delivery_address, scheduled_date, status)
        VALUES (
            v_new_sub_id,
            v_new_payment_id,
            p_delivery_address,
            (CURRENT_DATE + INTERVAL '2 days')::date,
            'scheduled'
        );
END IF;

RETURN v_new_sub_id;
END;
$$;

-- Пример корректного вызова бизнес-функции (для клиента без подписок user_id = 48):
SELECT fn_subscribe_client(48, 1, 'sbp', 'г. Казань, ул. Баумана, д. 15, кв. 4') AS created_subscription_id;