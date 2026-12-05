DROP TABLE IF EXISTS audit_log CASCADE;
DROP TABLE IF EXISTS deliveries CASCADE;
DROP TABLE IF EXISTS payments CASCADE;
DROP TABLE IF EXISTS subscriptions CASCADE;
DROP TABLE IF EXISTS plan_items CASCADE;
DROP TABLE IF EXISTS items CASCADE;
DROP TABLE IF EXISTS plans CASCADE;
DROP TABLE IF EXISTS billing_periods CASCADE;
DROP TABLE IF EXISTS subscription_statuses CASCADE;
DROP TABLE IF EXISTS users CASCADE;

CREATE TABLE users (
                       user_id SERIAL PRIMARY KEY,
                       full_name VARCHAR(150) NOT NULL,
                       email VARCHAR(100) NOT NULL UNIQUE,
                       phone VARCHAR(20) NOT NULL UNIQUE,
                       role VARCHAR(20) NOT NULL DEFAULT 'client',
                       created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
                       CONSTRAINT chk_user_role CHECK (role IN ('client', 'manager', 'admin')),
                       CONSTRAINT chk_user_email CHECK (email LIKE '%_@__%.__%')
);

CREATE TABLE subscription_statuses (
                                       status_id SERIAL PRIMARY KEY,
                                       code VARCHAR(30) NOT NULL UNIQUE,
                                       name VARCHAR(100) NOT NULL
);

CREATE TABLE billing_periods (
                                 period_id SERIAL PRIMARY KEY,
                                 name VARCHAR(50) NOT NULL UNIQUE,
                                 days_count INTEGER NOT NULL,
                                 CONSTRAINT chk_days_positive CHECK (days_count > 0)
);

CREATE TABLE plans (
                       plan_id SERIAL PRIMARY KEY,
                       title VARCHAR(120) NOT NULL UNIQUE,
                       description TEXT,
                       period_id INTEGER NOT NULL,
                       base_price NUMERIC(10, 2) NOT NULL,
                       is_active BOOLEAN NOT NULL DEFAULT TRUE,
                       CONSTRAINT fk_plans_period FOREIGN KEY (period_id)
                           REFERENCES billing_periods(period_id)
                           ON UPDATE CASCADE ON DELETE RESTRICT,
                       CONSTRAINT chk_plan_price CHECK (base_price >= 0)
);

CREATE TABLE items (
                       item_id SERIAL PRIMARY KEY,
                       name VARCHAR(150) NOT NULL,
                       item_type VARCHAR(20) NOT NULL,
                       unit_price NUMERIC(10, 2) NOT NULL,
                       is_available BOOLEAN NOT NULL DEFAULT TRUE,
                       CONSTRAINT chk_item_type CHECK (item_type IN ('product', 'service')),
                       CONSTRAINT chk_item_price CHECK (unit_price >= 0)
);

CREATE TABLE plan_items (
                            plan_id INTEGER NOT NULL,
                            item_id INTEGER NOT NULL,
                            quantity INTEGER NOT NULL DEFAULT 1,
                            PRIMARY KEY (plan_id, item_id),
                            CONSTRAINT fk_plan_items_plan FOREIGN KEY (plan_id)
                                REFERENCES plans(plan_id)
                                ON UPDATE CASCADE ON DELETE CASCADE,
                            CONSTRAINT fk_plan_items_item FOREIGN KEY (item_id)
                                REFERENCES items(item_id)
                                ON UPDATE CASCADE ON DELETE RESTRICT,
                            CONSTRAINT chk_item_quantity CHECK (quantity > 0)
);

CREATE TABLE subscriptions (
                               subscription_id SERIAL PRIMARY KEY,
                               user_id INTEGER NOT NULL,
                               plan_id INTEGER NOT NULL,
                               status_id INTEGER NOT NULL,
                               start_date DATE NOT NULL DEFAULT CURRENT_DATE,
                               next_billing_date DATE NOT NULL,
                               auto_renew BOOLEAN NOT NULL DEFAULT TRUE,
                               CONSTRAINT fk_sub_user FOREIGN KEY (user_id)
                                   REFERENCES users(user_id)
                                   ON UPDATE CASCADE ON DELETE CASCADE,
                               CONSTRAINT fk_sub_plan FOREIGN KEY (plan_id)
                                   REFERENCES plans(plan_id)
                                   ON UPDATE CASCADE ON DELETE RESTRICT,
                               CONSTRAINT fk_sub_status FOREIGN KEY (status_id)
                                   REFERENCES subscription_statuses(status_id)
                                   ON UPDATE CASCADE ON DELETE RESTRICT,
                               CONSTRAINT chk_sub_dates CHECK (next_billing_date >= start_date)
);

CREATE TABLE payments (
                          payment_id SERIAL PRIMARY KEY,
                          subscription_id INTEGER NOT NULL,
                          amount NUMERIC(10, 2) NOT NULL,
                          paid_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
                          payment_method VARCHAR(30) NOT NULL,
                          status VARCHAR(20) NOT NULL DEFAULT 'success',
                          CONSTRAINT fk_pay_subscription FOREIGN KEY (subscription_id)
                              REFERENCES subscriptions(subscription_id)
                              ON UPDATE CASCADE ON DELETE CASCADE,
                          CONSTRAINT chk_pay_amount CHECK (amount >= 0),
                          CONSTRAINT chk_pay_method CHECK (payment_method IN ('card', 'sbp', 'wallet')),
                          CONSTRAINT chk_pay_status CHECK (status IN ('pending', 'success', 'failed', 'refunded'))
);

CREATE TABLE deliveries (
                            delivery_id SERIAL PRIMARY KEY,
                            subscription_id INTEGER NOT NULL,
                            payment_id INTEGER NOT NULL UNIQUE,
                            delivery_address VARCHAR(255) NOT NULL,
                            scheduled_date DATE NOT NULL,
                            delivered_at TIMESTAMP,
                            status VARCHAR(20) NOT NULL DEFAULT 'scheduled',
                            CONSTRAINT fk_del_subscription FOREIGN KEY (subscription_id)
                                REFERENCES subscriptions(subscription_id)
                                ON UPDATE CASCADE ON DELETE CASCADE,
                            CONSTRAINT fk_del_payment FOREIGN KEY (payment_id)
                                REFERENCES payments(payment_id)
                                ON UPDATE CASCADE ON DELETE RESTRICT,
                            CONSTRAINT chk_del_status CHECK (status IN ('scheduled', 'in_transit', 'delivered', 'canceled')),
                            CONSTRAINT chk_del_dates CHECK (delivered_at IS NULL OR delivered_at::date >= scheduled_date)
    );

CREATE TABLE audit_log (
                           log_id SERIAL PRIMARY KEY,
                           table_name VARCHAR(50) NOT NULL,
                           operation VARCHAR(10) NOT NULL,
                           record_id INTEGER NOT NULL,
                           old_data TEXT,
                           new_data TEXT,
                           changed_by VARCHAR(100) NOT NULL DEFAULT CURRENT_USER,
                           changed_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP
);
