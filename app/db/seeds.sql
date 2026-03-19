-- Dane testowe / seed data
-- Uruchomienie: psql -U postgres -d ecommerce_dev -f db/seeds.sql
-- UWAGA: usuwa istniejace dane! Nie uruchamiac na produkcji!

-- Admin: admin@test.com / admin123
-- User: jan@test.com / user123

BEGIN;

-- Truncate (kolejnosc ma znaczenie - FK constraints)
TRUNCATE TABLE inventory_log RESTART IDENTITY CASCADE;
TRUNCATE TABLE orders        RESTART IDENTITY CASCADE;
TRUNCATE TABLE products      RESTART IDENTITY CASCADE;
TRUNCATE TABLE users         RESTART IDENTITY CASCADE;

-- ===========================================================================
-- UZYTKOWNICY
-- Hash BCrypt dla 'admin123': $2a$12$DuOTyY30debexvuZ28ay2eqgvJTH6aP8OCt4qJeWdLDZY6puzX98i
-- Hash BCrypt dla 'user123':  $2a$12$KTZkBfSgUBqle70SQkfVb.eR8wnzrkIgXDnUXLzwPFEv01hB.1ya6
-- ===========================================================================
INSERT INTO users (email, name, password_hash, role, phone, created_at) VALUES
(
    'admin@test.com',
    'Administrator',
    '$2a$12$DuOTyY30debexvuZ28ay2eqgvJTH6aP8OCt4qJeWdLDZY6puzX98i',
    'admin',
    '500-100-200',
    NOW() - INTERVAL '2 years'
),
(
    'jan.kowalski@test.com',
    'Jan Kowalski',
    '$2a$12$KTZkBfSgUBqle70SQkfVb.eR8wnzrkIgXDnUXLzwPFEv01hB.1ya6',
    'customer',
    '600-200-300',
    NOW() - INTERVAL '6 months'
),
(
    'anna.nowak@test.com',
    'Anna Nowak',
    '$2a$12$KTZkBfSgUBqle70SQkfVb.eR8wnzrkIgXDnUXLzwPFEv01hB.1ya6',
    'customer',
    '700-300-400',
    NOW() - INTERVAL '3 months'
),
(
    'test@test.com',
    'Test User',
    '$2a$12$KTZkBfSgUBqle70SQkfVb.eR8wnzrkIgXDnUXLzwPFEv01hB.1ya6',
    'customer',
    NULL,
    NOW() - INTERVAL '1 month'
);

-- ===========================================================================
-- PRODUKTY
-- ===========================================================================
INSERT INTO products (name, description, price, category, stock, active, featured, sku, created_at) VALUES
-- Elektronika
(
    'Laptop Dell Inspiron 15',
    'Laptop do pracy i nauki. Procesor Intel Core i5, 8GB RAM, 256GB SSD. Bateria do 8h. Stan: uzywany, dobry.',
    2499.99, 'elektronika', 5, true, true, 'DELL-INSP-15-001', NOW() - INTERVAL '1 year'
),
(
    'Smartphone Samsung Galaxy A52',
    'Telefon w dobrym stanie. 6.5 cala, 128GB, aparat 64MP. Ladowarka w zestawie.',
    899.00, 'elektronika', 12, true, true, 'SAM-A52-128', NOW() - INTERVAL '8 months'
),
(
    'Sluchawki bezprzewodowe Sony WH-1000XM4',
    'Sluchawki z aktywna redukcja szumow. Czas pracy baterii: 30h. Kolor: czarny.',
    1299.00, 'elektronika', 3, true, false, 'SONY-WH1000XM4-BLK', NOW() - INTERVAL '6 months'
),
(
    'Klawiatura mechaniczna Logitech G413',
    'Klawiatura do gier, przelaczniki Romer-G, podswietlenie. USB.',
    399.00, 'elektronika', 8, true, false, 'LOGI-G413-BLK', NOW() - INTERVAL '10 months'
),
(
    'Monitor LG 27" 4K',
    'Monitor IPS 27 cali, rozdzielczosc 3840x2160, 60Hz, HDMI/DisplayPort.',
    1899.00, 'elektronika', 2, true, true, 'LG-27UK850-B', NOW() - INTERVAL '5 months'
),
-- Odzież
(
    'Kurtka zimowa Nike Therma-FIT',
    'Ciepla kurtka na zime. Rozmiar L. Kolor: granatowy. 100% poliester.',
    449.00, 'odziez', 15, true, false, 'NIKE-THERMA-L-NAV', NOW() - INTERVAL '1 year'
),
(
    'Spodnie Levi''s 501 Original',
    'Klasyczne dzinsy prosto skrojone. Rozmiar 32/32. Kolor: ciemny niebieski.',
    299.00, 'odziez', 7, true, true, 'LEVIS-501-3232-DBL', NOW() - INTERVAL '7 months'
),
(
    'T-shirt bawelniany bialy (M)',
    'Zwykly bialy t-shirt, 100% bawelna. Rozmiar M. Pack 3 sztuki.',
    89.99, 'odziez', 50, true, false, 'TSHIRT-WHT-M-3PK', NOW() - INTERVAL '11 months'
),
-- Ksiazki
(
    'Clean Code - Robert C. Martin',
    'Podrecznik dobrego programowania. Wydanie polskie. Stan: nowy, folia.',
    79.90, 'ksiazki', 20, true, false, 'BOOK-CLEANCODE-PL', NOW() - INTERVAL '2 years'
),
(
    'Docker Deep Dive - Nigel Poulton',
    'Przewodnik po Dockerze. Wydanie angielskie 2023. Idealny dla devopsow.',
    65.00, 'ksiazki', 30, true, true, 'BOOK-DOCKER-EN-2023', NOW() - INTERVAL '3 months'
),
(
    'The Phoenix Project',
    'Podrecznik DevOps w formie powiesci. Obowiazkowa lektura. Jezyk: angielski.',
    75.00, 'ksiazki', 18, true, false, 'BOOK-PHOENIX-EN', NOW() - INTERVAL '1 year'
),
-- Dom i ogrod
(
    'Ekspres do kawy DeLonghi Magnifica',
    'Automatyczny ekspres do kawy. Zmielona kawa lub ziarna. 1450W.',
    2199.00, 'dom', 4, true, true, 'DELONGHI-MAGNIF-001', NOW() - INTERVAL '4 months'
),
(
    'Zestaw nozy kuchennych Wusthof Classic',
    'Komplet 5 nozy ze stali nierdzewnej. Blok z drewna w zestawie.',
    699.00, 'dom', 6, true, false, 'WUSTHOF-SET-5', NOW() - INTERVAL '9 months'
),
(
    'Rower gorski Trek Marlin 5',
    'Rower gorski 29", rama aluminiowa, 21 biegow Shimano. Kolor: niebieski.',
    2799.00, 'sport', 3, true, true, 'TREK-MARLIN5-29-BL', NOW() - INTERVAL '6 months'
),
(
    'Mata do jogi 6mm NBR',
    'Mata antyposligowa do cwiczen, 183x61cm, grubosc 6mm. Kolor: fioletowy.',
    129.00, 'sport', 25, true, false, 'YOGA-MAT-6MM-PURP', NOW() - INTERVAL '1 year'
),
-- Nieaktywny produkt (wycofany)
(
    'Stary model telefonu (WYCOFANY)',
    'Ten produkt jest wycofany ze sprzedazy.',
    199.00, 'elektronika', 0, false, false, 'OLD-PHONE-001', NOW() - INTERVAL '3 years'
);

-- ===========================================================================
-- PRZYKLADOWE ZAMOWIENIA
-- ===========================================================================
INSERT INTO orders (user_id, status, total, items_data, shipping_name, shipping_address, shipping_city, shipping_zip, payment_method, payment_ref, created_at, updated_at)
VALUES
(
    2, 'delivered', 964.00,
    '[{"product_id":2,"product_name":"Smartphone Samsung Galaxy A52","price":899.00,"quantity":1,"subtotal":899.00},{"product_id":15,"product_name":"Mata do jogi 6mm NBR","price":129.00,"quantity":0.5,"subtotal":65.00}]'::jsonb,
    'Jan Kowalski', 'ul. Warszawska 15/3', 'Krakow', '30-001',
    'card', 'TXN_20231201_001', NOW() - INTERVAL '3 months', NOW() - INTERVAL '3 months'
),
(
    2, 'paid', 79.90,
    '[{"product_id":9,"product_name":"Clean Code","price":79.90,"quantity":1,"subtotal":79.90}]'::jsonb,
    'Jan Kowalski', 'ul. Warszawska 15/3', 'Krakow', '30-001',
    'card', 'TXN_20240115_042', NOW() - INTERVAL '1 month', NOW() - INTERVAL '1 month'
),
(
    3, 'shipped', 2848.99,
    '[{"product_id":1,"product_name":"Laptop Dell Inspiron 15","price":2499.99,"quantity":1,"subtotal":2499.99},{"product_id":10,"product_name":"Docker Deep Dive","price":65.00,"quantity":1,"subtotal":65.00},{"product_id":9,"product_name":"Clean Code","price":79.90,"quantity":1,"subtotal":79.90},{"product_id":8,"product_name":"T-shirt bawelniany","price":89.99,"quantity":1,"subtotal":89.99}]'::jsonb,
    'Anna Nowak', 'ul. Kwiatowa 7', 'Warszawa', '00-001',
    'transfer', 'TXN_20240201_087', NOW() - INTERVAL '2 weeks', NOW() - INTERVAL '1 week'
),
(
    4, 'pending', 399.00,
    '[{"product_id":4,"product_name":"Klawiatura mechaniczna Logitech G413","price":399.00,"quantity":1,"subtotal":399.00}]'::jsonb,
    'Test User', 'ul. Testowa 1', 'Testowo', '99-999',
    'card', NULL, NOW() - INTERVAL '2 days', NOW() - INTERVAL '2 days'
);

-- Stan magazynowy - log
INSERT INTO inventory_log (product_id, change_qty, reason, order_id, created_at) VALUES
(2, -1, 'sale', 1, NOW() - INTERVAL '3 months'),
(9, -1, 'sale', 2, NOW() - INTERVAL '1 month'),
(1, -1, 'sale', 3, NOW() - INTERVAL '2 weeks'),
(4, -1, 'sale', 4, NOW() - INTERVAL '2 days');

COMMIT;

-- Weryfikacja
SELECT 'Users:'    AS table_name, COUNT(*) FROM users    UNION ALL
SELECT 'Products:' AS table_name, COUNT(*) FROM products UNION ALL
SELECT 'Orders:'   AS table_name, COUNT(*) FROM orders;
