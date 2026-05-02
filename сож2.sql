-- =====================================================
-- СӨЖ-2: Ресторан және кафе тапсырыс жүйесі
-- PostgreSQL SQL листинг
-- =====================================================

DROP VIEW IF EXISTS v_order_details CASCADE;
DROP TABLE IF EXISTS audit_logs CASCADE;
DROP TABLE IF EXISTS payments CASCADE;
DROP TABLE IF EXISTS order_items CASCADE;
DROP TABLE IF EXISTS orders CASCADE;
DROP TABLE IF EXISTS employees CASCADE;
DROP TABLE IF EXISTS menu_items CASCADE;
DROP TABLE IF EXISTS menu_categories CASCADE;
DROP TABLE IF EXISTS cafe_tables CASCADE;
DROP TABLE IF EXISTS restaurants CASCADE;
DROP TABLE IF EXISTS customers CASCADE;

-- =====================================================
-- 1. КЕСТЕЛЕР
-- =====================================================

CREATE TABLE customers (
    customer_id SERIAL PRIMARY KEY,
    full_name VARCHAR(100) NOT NULL,
    phone VARCHAR(20) UNIQUE NOT NULL,
    email VARCHAR(100) UNIQUE
);

CREATE TABLE restaurants (
    restaurant_id SERIAL PRIMARY KEY,
    name VARCHAR(100) NOT NULL,
    address VARCHAR(150) NOT NULL
);

CREATE TABLE cafe_tables (
    table_id SERIAL PRIMARY KEY,
    restaurant_id INT NOT NULL REFERENCES restaurants(restaurant_id) ON DELETE CASCADE,
    table_number INT NOT NULL,
    seats INT NOT NULL CHECK (seats > 0),
    UNIQUE (restaurant_id, table_number)
);

CREATE TABLE menu_categories (
    category_id SERIAL PRIMARY KEY,
    category_name VARCHAR(100) UNIQUE NOT NULL
);

CREATE TABLE menu_items (
    item_id SERIAL PRIMARY KEY,
    category_id INT NOT NULL REFERENCES menu_categories(category_id),
    item_name VARCHAR(100) NOT NULL,
    price NUMERIC(10,2) NOT NULL CHECK (price > 0)
);

CREATE TABLE employees (
    employee_id SERIAL PRIMARY KEY,
    restaurant_id INT NOT NULL REFERENCES restaurants(restaurant_id),
    full_name VARCHAR(100) NOT NULL,
    position VARCHAR(50) NOT NULL
);

CREATE TABLE orders (
    order_id SERIAL PRIMARY KEY,
    customer_id INT NOT NULL REFERENCES customers(customer_id),
    table_id INT NOT NULL REFERENCES cafe_tables(table_id),
    employee_id INT REFERENCES employees(employee_id),
    order_date TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    status VARCHAR(30) DEFAULT 'NEW'
        CHECK (status IN ('NEW', 'PAID', 'CANCELLED', 'CLOSED'))
);

CREATE TABLE order_items (
    order_item_id SERIAL PRIMARY KEY,
    order_id INT NOT NULL REFERENCES orders(order_id) ON DELETE CASCADE,
    item_id INT NOT NULL REFERENCES menu_items(item_id),
    quantity INT NOT NULL CHECK (quantity > 0),
    price NUMERIC(10,2) NOT NULL CHECK (price > 0)
);

CREATE TABLE payments (
    payment_id SERIAL PRIMARY KEY,
    order_id INT UNIQUE NOT NULL REFERENCES orders(order_id) ON DELETE CASCADE,
    amount NUMERIC(10,2) NOT NULL CHECK (amount > 0),
    payment_method VARCHAR(30) NOT NULL
        CHECK (payment_method IN ('cash', 'card', 'kaspi')),
    payment_date TIMESTAMP DEFAULT CURRENT_TIMESTAMP
);

CREATE TABLE audit_logs (
    log_id SERIAL PRIMARY KEY,
    table_name VARCHAR(50),
    action_name VARCHAR(50),
    description TEXT,
    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
);

-- =====================================================
-- 2. VIEW FOR INSTEAD OF TRIGGER
-- =====================================================

CREATE VIEW v_order_details AS
SELECT
    o.order_id,
    c.full_name AS customer_name,
    mi.item_name,
    oi.quantity,
    oi.price
FROM orders o
JOIN customers c ON o.customer_id = c.customer_id
JOIN order_items oi ON o.order_id = oi.order_id
JOIN menu_items mi ON oi.item_id = mi.item_id;

-- =====================================================
-- 3. ТЕСТ ДЕРЕКТЕР
-- =====================================================

INSERT INTO customers(full_name, phone, email) VALUES
('Айгүл Нұрланқызы', '87001112233', 'aigul@mail.com'),
('Ержан Сапар', '87004445566', 'erzhan@mail.com'),
('Айнұр Ерденетқызы', '87007778899', 'ainur@mail.com');

INSERT INTO restaurants(name, address) VALUES
('Cafe Aroma', 'Алматы, Абая 25'),
('Restaurant Satti', 'Алматы, Достық 100');

INSERT INTO cafe_tables(restaurant_id, table_number, seats) VALUES
(1, 1, 2),
(1, 2, 4),
(2, 1, 6);

INSERT INTO menu_categories(category_name) VALUES
('Сусындар'),
('Негізгі тағамдар'),
('Десерттер');

INSERT INTO menu_items(category_id, item_name, price) VALUES
(1, 'Капучино', 1200),
(1, 'Лимонад', 1500),
(2, 'Паста', 3500),
(2, 'Бургер', 3000),
(3, 'Чизкейк', 2200);

INSERT INTO employees(restaurant_id, full_name, position) VALUES
(1, 'Мадина Қасым', 'waiter'),
(1, 'Арман Төлеген', 'cashier'),
(2, 'Данияр Серік', 'waiter');

-- =====================================================
-- 4. ҚОЛДАНУШЫ ФУНКЦИЯЛАРЫ
-- =====================================================

-- 1) Тапсырыстың жалпы сомасын есептеу
CREATE OR REPLACE FUNCTION fn_order_total(p_order_id INT)
RETURNS NUMERIC AS $$
DECLARE
    v_total NUMERIC;
BEGIN
    SELECT COALESCE(SUM(quantity * price), 0)
    INTO v_total
    FROM order_items
    WHERE order_id = p_order_id;

    RETURN v_total;
END;
$$ LANGUAGE plpgsql;

-- 2) Клиенттің тапсырыс санын шығару
CREATE OR REPLACE FUNCTION fn_customer_order_count(p_customer_id INT)
RETURNS INT AS $$
DECLARE
    v_count INT;
BEGIN
    SELECT COUNT(*)
    INTO v_count
    FROM orders
    WHERE customer_id = p_customer_id;

    RETURN v_count;
END;
$$ LANGUAGE plpgsql;

-- 3) Орташа чекті есептеу
CREATE OR REPLACE FUNCTION fn_average_check()
RETURNS NUMERIC AS $$
DECLARE
    v_avg NUMERIC;
BEGIN
    SELECT COALESCE(AVG(amount), 0)
    INTO v_avg
    FROM payments;

    RETURN v_avg;
END;
$$ LANGUAGE plpgsql;

-- 4) Тапсырыс статусы
CREATE OR REPLACE FUNCTION fn_order_status(p_order_id INT)
RETURNS VARCHAR AS $$
DECLARE
    v_status VARCHAR;
BEGIN
    SELECT status
    INTO v_status
    FROM orders
    WHERE order_id = p_order_id;

    RETURN v_status;
END;
$$ LANGUAGE plpgsql;

-- =====================================================
-- 5. ПРОЦЕДУРАЛАР
-- =====================================================

-- 1) Жаңа тапсырыс қосу
CREATE OR REPLACE PROCEDURE pr_create_order(
    p_customer_id INT,
    p_table_id INT,
    p_employee_id INT
)
LANGUAGE plpgsql
AS $$
BEGIN
    INSERT INTO orders(customer_id, table_id, employee_id, status)
    VALUES (p_customer_id, p_table_id, p_employee_id, 'NEW');
END;
$$;

-- 2) Тапсырысқа тағам қосу
CREATE OR REPLACE PROCEDURE pr_add_order_item(
    p_order_id INT,
    p_item_id INT,
    p_quantity INT
)
LANGUAGE plpgsql
AS $$
DECLARE
    v_price NUMERIC;
BEGIN
    SELECT price INTO v_price
    FROM menu_items
    WHERE item_id = p_item_id;

    INSERT INTO order_items(order_id, item_id, quantity, price)
    VALUES (p_order_id, p_item_id, p_quantity, v_price);
END;
$$;

-- 3) Төлем жасау
CREATE OR REPLACE PROCEDURE pr_add_payment(
    p_order_id INT,
    p_method VARCHAR
)
LANGUAGE plpgsql
AS $$
DECLARE
    v_total NUMERIC;
BEGIN
    v_total := fn_order_total(p_order_id);

    INSERT INTO payments(order_id, amount, payment_method)
    VALUES (p_order_id, v_total, p_method);

    UPDATE orders
    SET status = 'PAID'
    WHERE order_id = p_order_id;
END;
$$;

-- 4) Тапсырысты жабу
CREATE OR REPLACE PROCEDURE pr_close_order(p_order_id INT)
LANGUAGE plpgsql
AS $$
BEGIN
    UPDATE orders
    SET status = 'CLOSED'
    WHERE order_id = p_order_id;
END;
$$;

-- =====================================================
-- 6. ТРИГГЕРЛЕР
-- =====================================================

-- 1) ЛОГ-ТРИГГЕР: жаңа тапсырыс қосылғанда лог жазу
CREATE OR REPLACE FUNCTION trg_log_order_insert()
RETURNS TRIGGER AS $$
BEGIN
    INSERT INTO audit_logs(table_name, action_name, description)
    VALUES ('orders', 'INSERT', 'Жаңа тапсырыс қосылды. ID=' || NEW.order_id);

    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

CREATE TRIGGER trg_after_order_insert
AFTER INSERT ON orders
FOR EACH ROW
EXECUTE FUNCTION trg_log_order_insert();

-- 2) ЖОЛ ДЕҢГЕЙІНДЕГІ BEFORE TRIGGER: quantity тексеру
CREATE OR REPLACE FUNCTION trg_check_quantity()
RETURNS TRIGGER AS $$
BEGIN
    IF NEW.quantity <= 0 THEN
        RAISE EXCEPTION 'Quantity 0-ден үлкен болуы керек';
    END IF;

    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

CREATE TRIGGER trg_before_order_item_insert
BEFORE INSERT ON order_items
FOR EACH ROW
EXECUTE FUNCTION trg_check_quantity();

-- 3) PAYMENT лог-триггер
CREATE OR REPLACE FUNCTION trg_log_payment()
RETURNS TRIGGER AS $$
BEGIN
    INSERT INTO audit_logs(table_name, action_name, description)
    VALUES ('payments', 'INSERT', 'Төлем жасалды. Сома=' || NEW.amount);

    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

CREATE TRIGGER trg_after_payment_insert
AFTER INSERT ON payments
FOR EACH ROW
EXECUTE FUNCTION trg_log_payment();

-- 4) ОПЕРАТОР ДЕҢГЕЙІНДЕГІ TRIGGER
CREATE OR REPLACE FUNCTION trg_statement_log()
RETURNS TRIGGER AS $$
BEGIN
    INSERT INTO audit_logs(table_name, action_name, description)
    VALUES ('menu_items', 'STATEMENT INSERT', 'Menu_items кестесіне INSERT операциясы орындалды');

    RETURN NULL;
END;
$$ LANGUAGE plpgsql;

CREATE TRIGGER trg_menu_statement
AFTER INSERT ON menu_items
FOR EACH STATEMENT
EXECUTE FUNCTION trg_statement_log();

-- 5) INSTEAD OF TRIGGER VIEW үшін
CREATE OR REPLACE FUNCTION trg_instead_of_view()
RETURNS TRIGGER AS $$
BEGIN
    INSERT INTO audit_logs(table_name, action_name, description)
    VALUES ('v_order_details', 'INSTEAD OF INSERT', 'View арқылы insert әрекеті ұсталды');

    RETURN NULL;
END;
$$ LANGUAGE plpgsql;

CREATE TRIGGER trg_instead_order_view
INSTEAD OF INSERT ON v_order_details
FOR EACH ROW
EXECUTE FUNCTION trg_instead_of_view();

-- 6) ЖҮЙЕЛІК ТРИГГЕР мысалы: DDL event trigger
CREATE OR REPLACE FUNCTION trg_system_ddl_log()
RETURNS event_trigger AS $$
BEGIN
    INSERT INTO audit_logs(table_name, action_name, description)
    VALUES ('DATABASE', 'DDL_COMMAND', 'Деректер қорында құрылымдық өзгеріс орындалды');
END;
$$ LANGUAGE plpgsql;

DROP EVENT TRIGGER IF EXISTS trg_system_ddl;

CREATE EVENT TRIGGER trg_system_ddl
ON ddl_command_end
EXECUTE FUNCTION trg_system_ddl_log();

-- =====================================================
-- 7. ПРОЦЕДУРА / ФУНКЦИЯ / ТРИГГЕР ТЕСТІЛЕУ
-- =====================================================

-- Жаңа тапсырыс қосу
CALL pr_create_order(1, 1, 1);

-- Соңғы тапсырысқа тағам қосу
CALL pr_add_order_item(1, 1, 2);
CALL pr_add_order_item(1, 3, 1);

-- Жалпы сомасын тексеру
SELECT fn_order_total(1) AS total_amount;

-- Төлем жасау
CALL pr_add_payment(1, 'kaspi');

-- Статус тексеру
SELECT fn_order_status(1) AS order_status;

-- Клиент тапсырыс саны
SELECT fn_customer_order_count(1) AS customer_orders;

-- Орташа чек
SELECT fn_average_check() AS average_check;

-- Логтарды көру
SELECT * FROM audit_logs;

-- Statement trigger тексеру
INSERT INTO menu_items(category_id, item_name, price)
VALUES (3, 'Тирамису', 2500);

-- INSTEAD OF trigger тексеру
INSERT INTO v_order_details(order_id, customer_name, item_name, quantity, price)
VALUES (1, 'Test Customer', 'Test Item', 1, 1000);

SELECT * FROM audit_logs;

-- =====================================================
-- 8. ТРАНЗАКЦИЯЛАР
-- =====================================================

-- A) COMMIT мысалы
BEGIN;

INSERT INTO customers(full_name, phone, email)
VALUES ('Тест Клиент', '87009990000', 'test@mail.com');

COMMIT;

-- Нәтиже:
SELECT * FROM customers;

-- B) SAVEPOINT және ROLLBACK мысалы
BEGIN;

INSERT INTO customers(full_name, phone, email)
VALUES ('Rollback Client', '87008887766', 'rollback@mail.com');

SAVEPOINT save_customer;

INSERT INTO orders(customer_id, table_id, employee_id, status)
VALUES (999, 1, 1, 'NEW');

ROLLBACK TO save_customer;

COMMIT;

-- C) Дұрыс транзакция
BEGIN;

INSERT INTO orders(customer_id, table_id, employee_id, status)
VALUES (2, 2, 1, 'NEW');

SAVEPOINT save_order;

INSERT INTO order_items(order_id, item_id, quantity, price)
VALUES (2, 2, 2, 1500);

COMMIT;

SELECT * FROM orders;
SELECT * FROM order_items;
SELECT * FROM payments;
SELECT * FROM audit_logs;



INSERT INTO customers(full_name, phone, email)
VALUES ('Test User', '87000000000', 'test@mail.com');




-- ==========================================
-- ДҰРЫС ТРАНЗАКЦИЯ ТЕСТІ
-- ==========================================

-- 1) Қате транзакциядан шығу
ROLLBACK;

-- 2) Бар деректерді көру
SELECT * FROM customers;
SELECT * FROM cafe_tables;
SELECT * FROM employees;
SELECT * FROM menu_items;

-- 3) Өзгерістерді сақтайтын транзакция
BEGIN;

INSERT INTO customers(full_name, phone, email)
VALUES ('Тест Клиент', '87009990000', 'test@mail.com');

COMMIT;

SELECT * FROM customers;

-- 4) SAVEPOINT және ROLLBACK тесті
BEGIN;

INSERT INTO customers(full_name, phone, email)
VALUES ('Rollback Client', '87008887766', 'rollback@mail.com');

SAVEPOINT save_customer;

-- әдейі бір тапсырыс қосамыз
INSERT INTO orders(customer_id, table_id, employee_id, status)
VALUES (1, 1, 1, 'NEW');

-- осы жерден кейінгі өзгерісті кері қайтарамыз
ROLLBACK TO save_customer;

COMMIT;

SELECT * FROM customers;
SELECT * FROM orders;

-- 5) Дұрыс транзакция
BEGIN;

INSERT INTO orders(customer_id, table_id, employee_id, status)
VALUES (2, 2, 1, 'NEW');

SAVEPOINT save_order;

INSERT INTO order_items(order_id, item_id, quantity, price)
VALUES (1, 2, 2, 1500);

COMMIT;

SELECT * FROM orders;
SELECT * FROM order_items;
SELECT * FROM audit_logs;

INSERT INTO customers(full_name, phone, email)
VALUES ('Тест Клиент', '87001234568', 'test2@mail.com');

ROLLBACK;



INSERT INTO customers(full_name, phone, email)
VALUES ('Test Клиент', '87005554433', 'new@mail.com');

INSERT INTO orders(customer_id, table_id, employee_id, status)
VALUES (1, 1, 1, 'NEW');

INSERT INTO order_items(order_id, item_id, quantity, price)
VALUES (1, 1, 2, 1200);
SELECT * FROM customers;
SELECT * FROM orders;
SELECT * FROM order_items;
SELECT * FROM audit_logs;



