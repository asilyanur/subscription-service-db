-- 1. ТРИГГЕР BEFORE INSERT / UPDATE НА ТАБЛИЦЕ deliveries
-- Назначение (Бизнес-правило №7): Запрещает создавать или переносить доставку
--             на платеж, который не имеет статуса 'success' (успешно оплачен),
--             а также проверяет соответствие subscription_id платежа и доставки.
CREATE OR REPLACE FUNCTION trg_fn_validate_delivery_payment()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
DECLARE
    v_pay_status VARCHAR(20);
    v_pay_sub_id INTEGER;
BEGIN
SELECT status, subscription_id
INTO v_pay_status, v_pay_sub_id
FROM payments
WHERE payment_id = NEW.payment_id;

IF NOT FOUND THEN
        RAISE EXCEPTION 'Платеж с ID % не найден', NEW.payment_id;
END IF;

IF v_pay_status <> 'success' THEN
    RAISE EXCEPTION 'Нельзя оформить доставку: платеж ID % имеет статус "%" (требуется "success")',
        NEW.payment_id, v_pay_status;
END IF;

IF v_pay_sub_id <> NEW.subscription_id THEN
    RAISE EXCEPTION 'Несоответствие данных: платеж ID % относится к подписке %, а не к %',
        NEW.payment_id, v_pay_sub_id, NEW.subscription_id;
END IF;

RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_validate_delivery_payment ON deliveries;
CREATE TRIGGER trg_validate_delivery_payment
BEFORE INSERT OR UPDATE ON deliveries
FOR EACH ROW
EXECUTE FUNCTION trg_fn_validate_delivery_payment();


-- 2. ТРИГГЕР BEFORE INSERT / UPDATE НА ТАБЛИЦЕ subscriptions
-- Назначение (Бизнес-правила №4 и №6):
--   - При создании новой подписки запрещает выбирать архивный тариф (is_active = FALSE).
--   - Запрещает иметь клиенту более одной активной подписки на один и тот же тариф
--     даже при прямой вставке/обновлении в обход бизнес-функции.
CREATE OR REPLACE FUNCTION trg_fn_check_subscription_rules()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
DECLARE
    v_plan_active BOOLEAN;
    v_active_status_id INTEGER;
    v_duplicate_id INTEGER;
BEGIN
-- При создании новой подписки проверяем активность тарифа
    IF TG_OP = 'INSERT' THEN
SELECT is_active INTO v_plan_active
FROM plans
WHERE plan_id = NEW.plan_id;

IF NOT COALESCE(v_plan_active, FALSE) THEN
            RAISE EXCEPTION 'Триггер отклонил операцию: тарифный план ID % неактивен (в архиве)', NEW.plan_id;
END IF;
END IF;

-- Проверяем отсутствие дублирующей активной подписки
SELECT status_id INTO v_active_status_id
FROM subscription_statuses
WHERE code = 'active';

IF NEW.status_id = v_active_status_id THEN
SELECT subscription_id INTO v_duplicate_id
FROM subscriptions
WHERE user_id = NEW.user_id
  AND plan_id = NEW.plan_id
  AND status_id = v_active_status_id
  AND subscription_id <> COALESCE(NEW.subscription_id, -1)
LIMIT 1;

IF v_duplicate_id IS NOT NULL THEN
            RAISE EXCEPTION 'Триггер отклонил операцию: у клиента ID % уже есть активная подписка ID % на тариф ID %',
                NEW.user_id, v_duplicate_id, NEW.plan_id;
END IF;
END IF;

RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_check_subscription_rules ON subscriptions;
CREATE TRIGGER trg_check_subscription_rules
BEFORE INSERT OR UPDATE ON subscriptions
FOR EACH ROW
EXECUTE FUNCTION trg_fn_check_subscription_rules();


-- 3. ТРИГГЕР AFTER INSERT / UPDATE НА ТАБЛИЦЕ payments
-- Назначение (Бизнес-процесс биллинга):
--   - Если по подписке проходит успешный платеж (status = 'success'),
--     автоматически переводит подписку в статус 'active' и сдвигает
--     next_billing_date на количество дней тарифного периода.
--   - Если платеж завершился ошибкой ('failed'), переводит подписку в статус
--     'suspended' (Приостановлена за неуплату).
CREATE OR REPLACE FUNCTION trg_fn_sync_subscription_on_payment()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
DECLARE
    v_days_count INTEGER;
    v_active_id INTEGER;
    v_suspended_id INTEGER;
BEGIN
    SELECT status_id INTO v_active_id FROM subscription_statuses WHERE code = 'active';
    SELECT status_id INTO v_suspended_id FROM subscription_statuses WHERE code = 'suspended';

SELECT bp.days_count INTO v_days_count
FROM subscriptions s
JOIN plans p ON s.plan_id = p.plan_id
JOIN billing_periods bp ON p.period_id = bp.period_id
WHERE s.subscription_id = NEW.subscription_id;

IF NEW.status = 'success' AND (TG_OP = 'INSERT' OR OLD.status IS DISTINCT FROM 'success') THEN
UPDATE subscriptions
SET status_id = v_active_id,
    next_billing_date = (GREATEST(next_billing_date, NEW.paid_at::date) + (v_days_count || ' days')::interval)::date
WHERE subscription_id = NEW.subscription_id;
ELSIF NEW.status = 'failed' AND (TG_OP = 'INSERT' OR OLD.status IS DISTINCT FROM 'failed') THEN
UPDATE subscriptions
SET status_id = v_suspended_id
WHERE subscription_id = NEW.subscription_id;
END IF;

RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_sync_subscription_on_payment ON payments;
CREATE TRIGGER trg_sync_subscription_on_payment
AFTER INSERT OR UPDATE ON payments
FOR EACH ROW
EXECUTE FUNCTION trg_fn_sync_subscription_on_payment();


-- 4. ТРИГГЕР АУДИТА (AFTER INSERT / UPDATE / DELETE) НА ТАБЛИЦЕ subscriptions
-- Назначение (Бизнес-правило №10): Записывает все изменения статуса, тарифа
--             или параметров автопродления подписки в журнальную таблицу audit_log.
CREATE OR REPLACE FUNCTION trg_fn_audit_subscriptions()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
BEGIN
    IF TG_OP = 'INSERT' THEN
        INSERT INTO audit_log (table_name, operation, record_id, old_data, new_data)
        VALUES ('subscriptions', 'INSERT', NEW.subscription_id, NULL, row_to_json(NEW)::text);
RETURN NEW;
ELSIF TG_OP = 'UPDATE' THEN
        IF OLD IS DISTINCT FROM NEW THEN
            INSERT INTO audit_log (table_name, operation, record_id, old_data, new_data)
            VALUES ('subscriptions', 'UPDATE', NEW.subscription_id, row_to_json(OLD)::text, row_to_json(NEW)::text);
END IF;
RETURN NEW;
ELSIF TG_OP = 'DELETE' THEN
        INSERT INTO audit_log (table_name, operation, record_id, old_data, new_data)
        VALUES ('subscriptions', 'DELETE', OLD.subscription_id, row_to_json(OLD)::text, NULL);
RETURN OLD;
END IF;
RETURN NULL;
END;
$$;

DROP TRIGGER IF EXISTS trg_audit_subscriptions ON subscriptions;
CREATE TRIGGER trg_audit_subscriptions
AFTER INSERT OR UPDATE OR DELETE ON subscriptions
FOR EACH ROW
EXECUTE FUNCTION trg_fn_audit_subscriptions();