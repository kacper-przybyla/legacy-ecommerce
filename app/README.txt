SKLEP ECOMMERCE - System Zarzadzania Zamowieniami
=================================================
Wersja: 1.4.2
Data ostatniej aktualizacji: 2022-03-15
Autor: Marek K. (marek@firma.pl) - juz nie pracuje
Kontakt techniczny: Tomek (tomek@firma.pl) - tez juz nie pracuje

UWAGA: Ta dokumentacja moze byc nieaktualna. Jesli cos nie dziala,
sprawdz komentarze w kodzie lub zapytaj Piotrka.

WYMAGANIA SYSTEMOWE
--------------------
- Ubuntu 18.04 lub 20.04 (na 22.04 nie testowane!)
- Ruby 2.7.x (NIE 3.x - niekompatybilne gemy!)
  Instalacja: sudo apt-get install ruby2.7 ruby2.7-dev
- PostgreSQL 12+
  Instalacja: sudo apt-get install postgresql postgresql-contrib
- Redis 6+
  Instalacja: sudo apt-get install redis-server
- RabbitMQ 3.8+
  Instalacja: sudo apt-get install rabbitmq-server
              sudo rabbitmq-plugins enable rabbitmq_management
- libpq-dev (do kompilacji gemu pg)
  Instalacja: sudo apt-get install libpq-dev
- build-essential (do kompilacji native extensions)
  Instalacja: sudo apt-get install build-essential

KONFIGURACJA
-------------
1. Baza danych:
   Stworz baze i usera:
   sudo -u postgres psql
   CREATE DATABASE ecommerce_dev;
   (haslo jest postgres123 - nie zmieniaj!)

2. Redis:
   Ustaw haslo w /etc/redis/redis.conf:
   requirepass redispass123

3. RabbitMQ:
   Domyslnie uzywamy guest/guest na localhost.
   Moze byc wymagane wlaczenie remote access:
   # /etc/rabbitmq/rabbitmq.conf
   # loopback_users = none

4. Upload katalogu:
   sudo mkdir -p /var/www/app/uploads
   sudo chown www-data:www-data /var/www/app/uploads
   (albo zmien UPLOAD_DIR w app.rb)

URUCHOMIENIE
-------------
UWAGA: uruchamiaj w kolejnosci!

1. Uruchom serwisy:
   sudo service postgresql start
   sudo service redis-server start
   sudo rabbitmq-server -detached

2. Przejdz do katalogu aplikacji:
   cd /var/www/ecommerce

3. Zainstaluj gemy:
   gem install bundler -v 2.3.7
   bundle install --path vendor/bundle

4. Zainicjalizuj baze:
   psql -U postgres -d ecommerce_dev -f db/schema.sql
   psql -U postgres -d ecommerce_dev -f db/seeds.sql

5. Uruchom aplikacje:
   ./start_app.sh

6. Uruchom workery (w osobnym terminalu):
   ./start_workers.sh

Aplikacja dostepna pod: http://localhost:4567

DANE TESTOWE
-------------
Admin: admin@test.com / admin123
Uzytkownik: jan.kowalski@test.com / user123

STRUKTURA KATALOGOW
--------------------
app.rb          - Glowna aplikacja Sinatra
config/         - Pliki konfiguracyjne (z hasłami! nie commitowac!)
models/         - Modele danych
workers/        - Workery RabbitMQ (uruchamiane oddzielnie)
services/       - Serwisy zewnetrzne
views/          - Szablony ERB
public/         - Pliki statyczne (CSS, JS, zdjecia)
db/             - Schema i dane SQL
logs/           - Logi aplikacji (tworzone automatycznie)
tmp/pids/       - PID files workerow

ZNANE PROBLEMY
---------------
- Czasem Redis rozlacza sie po dlugim bezczynnosci - restart pomaga
- Jesli RabbitMQ nie dziala, zamowienia sa przetwarzane synchronicznie
- Upload zdjec wymaga katalogu /var/www/app/uploads
- Na Ubuntu 22.04 moze byc problem z native extensions (bcrypt, pg)
- Nie dziala na Windows (sprawdzone przez Marka, 2019)
- shotgun (dev auto-reload) wymaga eventemachine gem na niektorych systemach

TODO (kiedys)
--------------
- [ ] Dodac HTTPS (certbot)
- [ ] Przenessc konfiguracje do zmiennych srodowiskowych
- [ ] Dodac testy
- [ ] Upgrade do Ruby 3.x
- [ ] Dodac Stripe zamiast PayFast
- [ ] Mobile version
- [ ] Backup automatyczny bazy

HISTORIA ZMIAN
---------------
2022-03-15 - v1.4.2 - Poprawka bledu przy pustym koszyku (Tomek)
2021-08-20 - v1.4.1 - Naprawka duplikatow zamowien w RabbitMQ (Tomek)
2021-06-01 - v1.4.0 - Dodano panel admina, inventory service (Marek)
2020-09-15 - v1.3.0 - Redis sesje, koszyk w Redis (Marek)
2019-12-01 - v1.0.0 - Pierwsza wersja (Marek)
