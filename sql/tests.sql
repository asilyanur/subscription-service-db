-- ТЕСТ 1. Проверка триггера trg_check_subscription_rules (BEFORE INSERT)

-- 1A. ПОЗИТИВНЫЙ ТЕСТ: Оформление подписки на активный тариф (plan_id = 3)
--     для клиента без дублей (user_id = 49)
INSERT INTO subscriptions (user_id, plan_id, status_id, start_date, next_billing_date, auto_renew)
VALUES (49, 3, 1, CURRENT_DATE, CURRENT_DATE + INTERVAL '30 days', TRUE);

-- 1B. НЕГАТИВНЫЙ ТЕСТ (Ожидается ошибка RAISE EXCEPTION от триггера):
--     Попытка оформить вторую активную подписку на тот же тариф (plan_id = 3) для user_id = 49
DO $$
BEGIN
INSERT INTO subscriptions (user_id, plan_id, status_id, start_date, next_billing_date, auto_renew)
VALUES (49, 3, 1, CURRENT_DATE, CURRENT_DATE + INTERVAL '30 days', TRUE);
RAISE NOTICE 'ОШИБКА ТЕСТА: Дублирующая подписка не была заблокирована!';
EXCEPTION
    WHEN OTHERS THEN
        RAISE NOTICE 'ТЕСТ 1B ПРОЙДЕН УСПЕШНО. Триггер отклонил операцию: %', SQLERRM;
END;
$$;

-- 1C. НЕГАТИВНЫЙ ТЕСТ (Ожидается ошибка RAISE EXCEPTION от триггера):
--     Попытка оформить подписку на архивный тариф (plan_id = 12, is_active = FALSE)
DO $$
BEGIN
INSERT INTO subscriptions (user_id, plan_id, status_id, start_date, next_billing_date, auto_renew)
VALUES (50, 12, 1, CURRENT_DATE, CURRENT_DATE + INTERVAL '7 days', TRUE);
RAISE NOTICE 'ОШИБКА ТЕСТА: Архивный тариф не был заблокирован!';
EXCEPTION
    WHEN OTHERS THEN
        RAISE NOTICE 'ТЕСТ 1C ПРОЙДЕН УСПЕШНО. Триггер отклонил операцию: %', SQLERRM;
END;
$$;


-- ТЕСТ 2. Проверка триггера trg_validate_delivery_payment (BEFORE INSERT)

-- Подготовим неуспешный платеж (status = 'failed') для проверки
INSERT INTO payments (subscription_id, amount, paid_at, payment_method, status)
VALUES (1, 1150.00, CURRENT_TIMESTAMP, 'card', 'failed');

-- 2A. НЕГАТИВНЫЙ ТЕСТ (Ожидается ошибка RAISE EXCEPTION от триггера):
--     Попытка создать доставку по последнему неуспешному платежу
DO $$
DECLARE
v_failed_pay_id INTEGER;
BEGIN
SELECT MAX(payment_id) INTO v_failed_pay_id FROM payments WHERE status = 'failed';

INSERT INTO deliveries (subscription_id, payment_id, delivery_address, scheduled_date, status)
VALUES (1, v_failed_pay_id, 'г. Казань, ул. Баумана, д. 1', CURRENT_DATE + 2, 'scheduled');

RAISE NOTICE 'ОШИБКА ТЕСТА: Доставка по неоплаченному счету не была заблокирована!';
EXCEPTION
    WHEN OTHERS THEN
        RAISE NOTICE 'ТЕСТ 2A ПРОЙДЕН УСПЕШНО. Триггер отклонил операцию: %', SQLERRM;
END;
$$;


-- ТЕСТ 3. Проверка триггера AFTER INSERT (trg_sync_subscription_on_payment)
--         и триггера аудита (trg_audit_subscriptions)

-- 3A. ПОЗИТИВНЫЙ ТЕСТ: Вносим успешный платеж по последней созданной подписке (user_id = 49)
--     Триггер AFTER INSERT должен автоматически сдвинуть next_billing_date на 30 дней,
--     а триггер аудита должен записать это изменение в таблицу audit_log.
INSERT INTO payments (subscription_id, amount, paid_at, payment_method, status)
SELECT subscription_id, 2990.00, CURRENT_TIMESTAMP, 'sbp', 'success'
FROM subscriptions
WHERE user_id = 49
ORDER BY subscription_id DESC
LIMIT 1;

-- Проверяем, что дата продлилась, а в audit_log появились записи INSERT и UPDATE:
SELECT
    log_id,
    table_name,
    operation,
    record_id,
    changed_by,
    changed_at,
    LEFT(old_data, 70) AS old_data_preview,
    LEFT(new_data, 70) AS new_data_preview
FROM audit_log
ORDER BY log_id DESC
LIMIT 5;


-- ТЕСТ 4. Проверка бизнес-функции fn_subscribe_client (негативный вызов)
DO $$
BEGIN
    -- Попытка оформить подписку на администратора (user_id = 1, role = 'admin')
    PERFORM fn_subscribe_client(1, 2, 'card', 'г. Казань, Кремль');
    RAISE NOTICE 'ОШИБКА ТЕСТА: Подписка на администратора не была отклонена!';
EXCEPTION
    WHEN OTHERS THEN
        RAISE NOTICE 'ТЕСТ 4 ПРОЙДЕН УСПЕШНО. Функция отклонила операцию: %', SQLERRM;
END;
$$;