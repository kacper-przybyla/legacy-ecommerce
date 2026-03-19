-- Schema bazy danych e-commerce
-- Wersja: 1.4 (ostatnia zmiana: Tomek, 2022-01-10)
-- UWAGA: migracje sa robione recznie, nie ma narzedzia!
-- Przed uruchomieniem: createdb ecommerce_dev

-- Rozszerzenia
CREATE EXTENSION IF NOT EXISTS "uuid-ossp";
CREATE EXTENSION IF NOT EXISTS "pg_trgm";  -- dla wyszukiwania ILIKE

-- ===========================================================================
-- TABELA: users
-- ===========================================================================
CREATE TABLE IF NOT EXISTS users (
    id            SERIAL PRIMARY KEY,
    email         VARCHAR(255) NOT NULL UNIQUE,
    name          VARCHAR(255) NOT NULL,
    password_hash VARCHAR(255) NOT NULL,
    role          VARCHAR(50)  NOT NULL DEFAULT 'customer',
    -- role: 'customer', 'admin', 'moderator' (moderator nie jest uzywany ale zostal)
    phone         VARCHAR(50),
    address       TEXT,
    created_at    TIMESTAMP NOT NULL DEFAULT NOW(),
    updated_at    TIMESTAMP,
    last_login_at TIMESTAMP
);

CREATE INDEX idx_users_email ON users(email);
-- CREATE INDEX idx_users_role ON users(role);  -- zakomentowane bo "za wolne" wg Marka

-- ===========================================================================
-- TABELA: products
-- ===========================================================================
CREATE TABLE IF NOT EXISTS products (
    id          SERIAL PRIMARY KEY,
    name        VARCHAR(255) NOT NULL,
    description TEXT,
    price       DECIMAL(10,2) NOT NULL DEFAULT 0.00,
    category    VARCHAR(100),
    stock       INTEGER NOT NULL DEFAULT 0,
    image_url   VARCHAR(500),
    active      BOOLEAN NOT NULL DEFAULT TRUE,
    featured    BOOLEAN NOT NULL DEFAULT FALSE,
    sku         VARCHAR(100) UNIQUE,
    weight_kg   DECIMAL(6,3),  -- potrzebne do kalkulacji wysylki (nie zaimplementowane)
    created_at  TIMESTAMP NOT NULL DEFAULT NOW(),
    updated_at  TIMESTAMP
);

CREATE INDEX idx_products_category ON products(category);
CREATE INDEX idx_products_active   ON products(active);
-- Indeks dla wyszukiwania tekstowego
CREATE INDEX idx_products_name_trgm ON products USING gin (name gin_trgm_ops);

-- ===========================================================================
-- TABELA: orders
-- ===========================================================================
CREATE TABLE IF NOT EXISTS orders (
    id               SERIAL PRIMARY KEY,
    user_id          INTEGER NOT NULL REFERENCES users(id),
    status           VARCHAR(50) NOT NULL DEFAULT 'pending',
    -- statusy: pending, processing, paid, shipped, delivered, cancelled, refunded
    total            DECIMAL(10,2) NOT NULL DEFAULT 0.00,
    items_data       JSONB,  -- snapshop produktow w momencie zamowienia
    shipping_name    VARCHAR(255),
    shipping_address TEXT,
    shipping_city    VARCHAR(100),
    shipping_zip     VARCHAR(20),
    payment_method   VARCHAR(50) DEFAULT 'card',
    payment_ref      VARCHAR(255),  -- ID transakcji z bramki platniczej
    notes            TEXT,  -- notatki admina
    created_at       TIMESTAMP NOT NULL DEFAULT NOW(),
    updated_at       TIMESTAMP
);

CREATE INDEX idx_orders_user_id   ON orders(user_id);
CREATE INDEX idx_orders_status    ON orders(status);
CREATE INDEX idx_orders_created   ON orders(created_at DESC);

-- ===========================================================================
-- TABELA: sessions (backup gdyby Redis padl - nie uzywane aktualnie)
-- ===========================================================================
-- CREATE TABLE IF NOT EXISTS sessions (
--     id         VARCHAR(255) PRIMARY KEY,
--     data       TEXT,
--     expires_at TIMESTAMP
-- );
-- Tomek: "nie uzywamy tego ale moze sie przydac"

-- ===========================================================================
-- TABELA: categories (planowana ale nie zaimplementowana)
-- ===========================================================================
-- CREATE TABLE IF NOT EXISTS categories (
--     id         SERIAL PRIMARY KEY,
--     name       VARCHAR(100) NOT NULL,
--     slug       VARCHAR(100) NOT NULL UNIQUE,
--     parent_id  INTEGER REFERENCES categories(id)
-- );
-- TODO: Marek mial to zaimplementowac ale nie zdazyl

-- ===========================================================================
-- TABELA: inventory_log (historia zmian stanu magazynowego)
-- ===========================================================================
CREATE TABLE IF NOT EXISTS inventory_log (
    id          SERIAL PRIMARY KEY,
    product_id  INTEGER NOT NULL REFERENCES products(id),
    change_qty  INTEGER NOT NULL,  -- ujemna = sprzedaz, dodatnia = dostawa
    reason      VARCHAR(100),
    order_id    INTEGER REFERENCES orders(id),
    created_at  TIMESTAMP NOT NULL DEFAULT NOW()
);

-- ===========================================================================
-- WIDOKI (nie uzywane w kodzie ale przydatne do zapytan)
-- ===========================================================================
CREATE OR REPLACE VIEW order_summary AS
SELECT
    o.id,
    o.status,
    o.total,
    o.created_at,
    u.email    AS user_email,
    u.name     AS user_name
FROM orders o
JOIN users u ON o.user_id = u.id;
