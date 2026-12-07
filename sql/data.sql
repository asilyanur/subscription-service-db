-- Очистка данных и сброс счетчиков ID перед заполнением (для повторного запуска)
TRUNCATE TABLE
    audit_log,
    deliveries,
    payments,
    subscriptions,
    plan_items,
    items,
    plans,
    billing_periods,
    subscription_statuses,
    users
RESTART IDENTITY CASCADE;

-- 1. СПРАВОЧНИК СТАТУСОВ ПОДПИСОК (5 записей - минимум по методичке)
INSERT INTO subscription_statuses (code, name) VALUES
                                                   ('active', 'Активна'),
                                                   ('paused', 'На паузе'),
                                                   ('suspended', 'Приостановлена за неуплату'),
                                                   ('canceled', 'Отменена клиентом'),
                                                   ('expired', 'Завершена по сроку');

-- 2. СПРАВОЧНИК ПЕРИОДОВ СПИСАНИЯ (5 записей - минимум по методичке)
INSERT INTO billing_periods (name, days_count) VALUES
                                                   ('Еженедельно (7 дней)', 7),
                                                   ('Раз в две недели (14 дней)', 14),
                                                   ('Ежемесячно (30 дней)', 30),
                                                   ('Ежеквартально (90 дней)', 90),
                                                   ('Ежегодно (365 дней)', 365);

-- 3. ПОЛЬЗОВАТЕЛИ: 50 записей (2 админа, 3 менеджера, 45 клиентов)
INSERT INTO users (full_name, email, phone, role, created_at) VALUES
                                                                  ('Соколов Артем Викторович', 'admin@subservice.ru', '+79001000001', 'admin', '2026-01-10 09:00:00'),
                                                                  ('Морозова Елена Сергеевна', 'elena.admin@subservice.ru', '+79001000002', 'admin', '2026-01-10 09:15:00'),
                                                                  ('Волков Дмитрий Андреевич', 'd.volkov@subservice.ru', '+79001000003', 'manager', '2026-01-12 10:00:00'),
                                                                  ('Кузнецова Анна Игоревна', 'a.kuznetsova@subservice.ru', '+79001000004', 'manager', '2026-01-15 11:30:00'),
                                                                  ('Новиков Максим Олегович', 'm.novikov@subservice.ru', '+79001000005', 'manager', '2026-01-20 14:00:00');

-- Генерация 45 реалистичных клиентов (некоторые останутся без подписок для LEFT JOIN)
INSERT INTO users (full_name, email, phone, role, created_at)
SELECT
    (ARRAY['Иванов','Петров','Смирнов','Попов','Лебедев','Козлов','Новиков','Морозов','Петухов','Васильев','Зайцев','Павлов','Семенов','Голубев','Виноградов'])[1 + (i % 15)] || ' ' ||
    (ARRAY['Александр','Михаил','Максим','Артем','Даниил','Иван','Кирилл','Егор','Никита','Илья','Роман','Сергей','Андрей','Алексей','Владимир'])[1 + ((i * 3) % 15)] || ' ' ||
    (ARRAY['Александрович','Сергеевич','Дмитриевич','Андреевич','Алексеевич','Максимович','Евгеньевич','Игоревич','Олегович','Викторович'])[1 + ((i * 7) % 10)],
    'client' || i || '_' || (ARRAY['mail','yandex','gmail','bk','inbox'])[1 + (i % 5)] || '@example.ru',
    '+7917' || LPAD((2000000 + i * 137)::text, 7, '0'),
    'client',
    TIMESTAMP '2026-02-01 10:00:00' + (i || ' days')::interval + ((i % 12) || ' hours')::interval
FROM generate_series(1, 45) AS s(i);

-- 4. КАТАЛОГ ТОВАРОВ И УСЛУГ (35 записей - физические товары и цифровые услуги)
INSERT INTO items (name, item_type, unit_price, is_available) VALUES
                                                                  ('Зерновой кофе Бразилия Сантос (250 г)', 'product', 650.00, TRUE),
                                                                  ('Зерновой кофе Эфиопия Иргачефф (250 г)', 'product', 790.00, TRUE),
                                                                  ('Дрип-пакеты авторской обжарки (10 шт.)', 'product', 550.00, TRUE),
                                                                  ('Листовой чай Молочный Улун (100 г)', 'product', 420.00, TRUE),
                                                                  ('Матча церемониальная Премиум (50 г)', 'product', 1100.00, TRUE),
                                                                  ('Набор протеиновых батончиков без сахара (12 шт.)', 'product', 1350.00, TRUE),
                                                                  ('Орехово-фруктовый микс «Энергия» (500 г)', 'product', 680.00, TRUE),
                                                                  ('Оливковое масло Extra Virgin (500 мл)', 'product', 950.00, TRUE),
                                                                  ('Артезианская питьевая вода (19 л)', 'product', 320.00, TRUE),
                                                                  ('Витаминный комплекс Омега-3 + D3 (60 капс.)', 'product', 1250.00, TRUE),
                                                                  ('Увлажняющий крем для лица с гиалуроновой кислотой', 'product', 1450.00, TRUE),
                                                                  ('Тканевые маски для лица с коллагеном (5 шт.)', 'product', 600.00, TRUE),
                                                                  ('Натуральное мыло ручной работы «Лаванда»', 'product', 350.00, TRUE),
                                                                  ('Ароматическая свеча из соевого воска «Сандал»', 'product', 890.00, TRUE),
                                                                  ('Эко-набор для уборки дома (3 средства)', 'product', 1150.00, TRUE),
                                                                  ('Сменные кассеты для бритья (4 шт.)', 'product', 980.00, TRUE),
                                                                  ('Набор бамбуковых зубных щеток (4 шт.)', 'product', 490.00, TRUE),
                                                                  ('Лакомства для собак «Мясные чипсы» (200 г)', 'product', 450.00, TRUE),
                                                                  ('Корм холистик для кошек (1.5 кг)', 'product', 1650.00, TRUE),
                                                                  ('Свежая сезонная ягода и фрукты (бокс 2 кг)', 'product', 1400.00, FALSE),
                                                                  ('Доступ к онлайн-кинотеатру Full HD (30 дней)', 'service', 399.00, TRUE),
                                                                  ('Музыкальный стриминг без рекламы Hi-Fi', 'service', 299.00, TRUE),
                                                                  ('Облачное хранилище 1 ТБ', 'service', 350.00, TRUE),
                                                                  ('Подписка на электронные и аудиокниги', 'service', 499.00, TRUE),
                                                                  ('Экспресс-доставка без ограничений', 'service', 199.00, TRUE),
                                                                  ('Поддерживающая уборка 1-комнатной квартиры', 'service', 2500.00, TRUE),
                                                                  ('Химчистка верхней одежды (1 вещь)', 'service', 1200.00, TRUE),
                                                                  ('Онлайн-консультация нутрициолога (45 мин)', 'service', 2200.00, TRUE),
                                                                  ('Персональная тренировка онлайн с тренером', 'service', 1500.00, TRUE),
                                                                  ('Техническая поддержка и настройка ПК удаленно', 'service', 900.00, TRUE),
                                                                  ('Мойка автомобиля «Комплекс Стандарт»', 'service', 1100.00, TRUE),
                                                                  ('Выгул собаки профессиональным кинологом (60 мин)', 'service', 800.00, TRUE),
                                                                  ('Занятие английским языком с носителем (50 мин)', 'service', 1800.00, TRUE),
                                                                  ('Доставка свежей прессы и бизнес-журналов', 'service', 650.00, TRUE),
                                                                  ('Расширенная страховка техники от поломок', 'service', 590.00, FALSE);

-- 5. ТАРИФНЫЕ ПЛАНЫ (12 записей, включая 1 архивный тариф без подписок)
INSERT INTO plans (title, description, period_id, base_price, is_active) VALUES
                                                                             ('Кофейный старт', 'Еженедельная доставка свежеобжаренного кофе и дрип-пакетов', 1, 1150.00, TRUE),
                                                                             ('Чайная церемония', 'Раз в две недели: элитный листовой чай и сладости без сахара', 2, 1490.00, TRUE),
                                                                             ('Здоровый рацион Лайт', 'Ежемесячный бокс полезных перекусов, орехов и витаминов', 3, 2990.00, TRUE),
                                                                             ('Бьюти-бокс Комфорт', 'Ежемесячный набор уходовой косметики и аромасвечей', 3, 2490.00, TRUE),
                                                                             ('Чистый дом Стандарт', 'Раз в две недели: поддерживающая уборка и эко-средства', 2, 3400.00, TRUE),
                                                                             ('Вода в офис и дом', 'Еженедельная доставка 2 бутылей артезианской воды', 1, 590.00, TRUE),
                                                                             ('Цифровой максимум', 'Ежемесячный пакет: кино, музыка, книги и облако 1 ТБ', 3, 990.00, TRUE),
                                                                             ('Питомец Премиум', 'Ежемесячный запас корма холистик и натуральных лакомств', 3, 1990.00, TRUE),
                                                                             ('Фитнес и Здоровье PRO', 'Ежемесячно: витамины, батончики и консультация нутрициолога', 3, 4200.00, TRUE),
                                                                             ('Авто-уход Квартальный', 'Раз в квартал: 3 комплексные мойки автомобиля со скидкой', 4, 2900.00, TRUE),
                                                                             ('Английский Интенсив', 'Ежемесячно: 4 занятия с носителем и доступ к библиотеке', 3, 6500.00, TRUE),
                                                                             ('Летний ягодный микс (Архив)', 'Сезонная подписка на свежие ягоды (временно закрыта)', 1, 1300.00, FALSE);

-- 6. СОСТАВ ТАРИФОВ - СВЯЗЬ M:N (28 записей)
INSERT INTO plan_items (plan_id, item_id, quantity) VALUES
                                                        (1, 1, 1), (1, 3, 1),
                                                        (2, 4, 2), (2, 5, 1),
                                                        (3, 6, 1), (3, 7, 2), (3, 10, 1),
                                                        (4, 11, 1), (4, 12, 2), (4, 14, 1),
                                                        (5, 15, 1), (5, 26, 1),
                                                        (6, 9, 2), (6, 25, 1),
                                                        (7, 21, 1), (7, 22, 1), (7, 23, 1), (7, 24, 1),
                                                        (8, 18, 2), (8, 19, 1),
                                                        (9, 6, 1), (9, 10, 1), (9, 28, 1),
                                                        (10, 31, 3),
                                                        (11, 24, 1), (11, 33, 4),
                                                        (12, 20, 1);

-- 7. ПОДПИСКИ КЛИЕНТОВ (130 записей)
-- Клиенты с user_id от 6 до 45 имеют подписки; клиенты 46-50 оставлены без подписок!
INSERT INTO subscriptions (user_id, plan_id, status_id, start_date, next_billing_date, auto_renew)
SELECT
    6 + (i % 40) AS user_id,
    1 + (i % 11) AS plan_id,
    CASE
        WHEN i % 10 IN (0, 1, 2, 3, 4, 5) THEN 1
        WHEN i % 10 = 6 THEN 2
        WHEN i % 10 = 7 THEN 3
        WHEN i % 10 = 8 THEN 4
        ELSE 5
END AS status_id,
    (DATE '2026-04-01' + ((i * 2) % 180) * INTERVAL '1 day')::date AS start_date,
    (DATE '2026-04-01' + ((i * 2) % 180) * INTERVAL '1 day' + INTERVAL '30 days')::date AS next_billing_date,
    (i % 4 <> 0) AS auto_renew
FROM generate_series(1, 130) AS s(i);

-- 8. ПЛАТЕЖИ ПО ПОДПИСКАМ (220 записей)
INSERT INTO payments (subscription_id, amount, paid_at, payment_method, status)
SELECT
    sub.subscription_id,
    p.base_price,
    sub.start_date::timestamp + (k * bp.days_count || ' days')::interval + INTERVAL '10 hours',
    (ARRAY['card', 'sbp', 'wallet'])[1 + ((sub.subscription_id + k) % 3)],
    CASE
        WHEN k = 1 AND sub.status_id = 3 THEN 'failed'
        WHEN (sub.subscription_id + k) % 19 = 0 THEN 'refunded'
        ELSE 'success'
END
FROM subscriptions sub
JOIN plans p ON sub.plan_id = p.plan_id
JOIN billing_periods bp ON p.period_id = bp.period_id
CROSS JOIN generate_series(0, 1) AS k
WHERE sub.subscription_id <= 110;

-- 9. ДОСТАВКИ ТОВАРОВ И ОКАЗАНИЕ УСЛУГ (160 записей)
-- Связаны строго с успешными платежами (1:1 по payment_id).
-- Часть доставок имеет delivered_at = NULL (запланированы или в пути).
INSERT INTO deliveries (subscription_id, payment_id, delivery_address, scheduled_date, delivered_at, status)
SELECT
    pay.subscription_id,
    pay.payment_id,
    'г. Казань, ул. ' ||
    (ARRAY['Баумана','Пушкина','Кремлевская','Чистопольская','Декабристов','Вишневского','Ершова','Амирхана','Ямашева','Петербургская'])[1 + (pay.payment_id % 10)] ||
    ', д. ' || (1 + (pay.payment_id % 85)) || ', кв. ' || (10 + (pay.payment_id % 120)),
    (pay.paid_at::date + INTERVAL '2 days')::date AS scheduled_date,
    CASE
        WHEN pay.payment_id % 4 = 0 THEN NULL
        WHEN pay.payment_id % 11 = 0 THEN NULL
        ELSE pay.paid_at + INTERVAL '2 days 4 hours'
END AS delivered_at,
    CASE
        WHEN pay.payment_id % 11 = 0 THEN 'canceled'
        WHEN pay.payment_id % 8 = 0 THEN 'scheduled'
        WHEN pay.payment_id % 4 = 0 THEN 'in_transit'
        ELSE 'delivered'
END AS status
FROM payments pay
WHERE pay.status = 'success'
ORDER BY pay.payment_id
LIMIT 160;

-- ПРОВЕРКА КОЛИЧЕСТВА СТРОК В ТАБЛИЦАХ (должно быть > 500 строк в сумме)
SELECT 'users' AS table_name, COUNT(*) AS rows_count FROM users
UNION ALL SELECT 'subscription_statuses', COUNT(*) FROM subscription_statuses
UNION ALL SELECT 'billing_periods', COUNT(*) FROM billing_periods
UNION ALL SELECT 'plans', COUNT(*) FROM plans
UNION ALL SELECT 'items', COUNT(*) FROM items
UNION ALL SELECT 'plan_items', COUNT(*) FROM plan_items
UNION ALL SELECT 'subscriptions', COUNT(*) FROM subscriptions
UNION ALL SELECT 'payments', COUNT(*) FROM payments
UNION ALL SELECT 'deliveries', COUNT(*) FROM deliveries
UNION ALL SELECT 'ИТОГО ПО БАЗЕ',
                 (SELECT COUNT(*) FROM users) +
                 (SELECT COUNT(*) FROM subscription_statuses) +
                 (SELECT COUNT(*) FROM billing_periods) +
                 (SELECT COUNT(*) FROM plans) +
                 (SELECT COUNT(*) FROM items) +
                 (SELECT COUNT(*) FROM plan_items) +
                 (SELECT COUNT(*) FROM subscriptions) +
                 (SELECT COUNT(*) FROM payments) +
                 (SELECT COUNT(*) FROM deliveries);
