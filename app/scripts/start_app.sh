#!/bin/bash
# Skrypt startowy aplikacji webowej
# Autor: Marek, poprawki Tomek
# UWAGA: uruchamiac z glownego katalogu projektu!
# cd /var/www/ecommerce && ./start_app.sh

set -e

APP_DIR="/var/www/ecommerce"        # HARDCODED - zmienic jesli inna lokalizacja
RUBY_VERSION="2.7.0"
LOG_FILE="./logs/app.log"
PID_FILE="./tmp/pids/app.pid"

echo "================================================"
echo " Sklep Ecommerce - Start"
echo " $(date)"
echo "================================================"

# Sprawdz czy jestesmy w wlasciwym katalogu
if [ ! -f "app.rb" ]; then
    echo "BLAD: Uruchom skrypt z katalogu projektu!"
    echo "Uzyj: cd /var/www/ecommerce && ./start_app.sh"
    exit 1
fi

# Sprawdz czy Ruby jest zainstalowany
if ! command -v ruby &> /dev/null; then
    echo "BLAD: Ruby nie jest zainstalowany!"
    echo "Zainstaluj: sudo apt-get install ruby2.7"
    exit 1
fi

echo "Ruby version: $(ruby --version)"

# Sprawdz czy bundle jest zainstalowany
if ! command -v bundle &> /dev/null; then
    echo "Instaluje bundler..."
    gem install bundler -v 2.3.7
fi

# Tworzenie katalogow
mkdir -p logs tmp/pids public/uploads

# Sprawdz czy aplikacja juz dziala
if [ -f "$PID_FILE" ]; then
    OLD_PID=$(cat "$PID_FILE")
    if kill -0 "$OLD_PID" 2>/dev/null; then
        echo "UWAGA: Aplikacja juz dziala (PID: $OLD_PID)"
        echo "Aby zatrzymac: kill $OLD_PID"
        exit 1
    else
        echo "Usuwam stary PID file..."
        rm -f "$PID_FILE"
    fi
fi

# Sprawdz polaczenie z baza danych
echo "Sprawdzam polaczenie z PostgreSQL..."
if ! pg_isready -h localhost -p 5432 -U postgres -q; then
    echo "BLAD: PostgreSQL nie odpowiada!"
    echo "Uruchom: sudo service postgresql start"
    echo "Lub sprawdz czy jest zainstalowany: sudo apt-get install postgresql"
    exit 1
fi
echo "PostgreSQL: OK"

# Sprawdz Redis
echo "Sprawdzam Redis..."
if ! redis-cli -a redispass123 ping &>/dev/null; then
    echo "OSTRZEZENIE: Redis nie odpowiada - sesje/koszyk moga nie dzialac"
    echo "Uruchom: redis-server /etc/redis/redis.conf"
    # Nie failujemy - app dziala bez redis (degraded mode)
fi

# Sprawdz RabbitMQ
echo "Sprawdzam RabbitMQ..."
if ! curl -s http://localhost:15672/api/overview -u guest:guest &>/dev/null; then
    echo "OSTRZEZENIE: RabbitMQ nie odpowiada - kolejkowanie wylaczone"
    echo "Uruchom: sudo rabbitmq-server -detached"
fi

# Instalacja gemow jesli potrzeba
echo "Instalacja gemow (bundle install)..."
bundle install --path vendor/bundle --without development
# UWAGA: --without development nie dziala jesli ktos uzywa pry w prod

# Inicjalizacja bazy danych (jesli potrzeba)
echo "Sprawdzam baze danych..."
if ! psql -h localhost -U postgres -d ecommerce_dev -c "SELECT 1 FROM users LIMIT 1" &>/dev/null; then
    echo "Tworzenie bazy danych..."
    createdb -h localhost -U postgres ecommerce_dev 2>/dev/null || true
    psql -h localhost -U postgres -d ecommerce_dev -f db/schema.sql
    echo "Ladowanie danych testowych..."
    psql -h localhost -U postgres -d ecommerce_dev -f db/seeds.sql
fi

echo ""
echo "Uruchamianie aplikacji na porcie 4567..."
echo "Logi: $LOG_FILE"
echo ""

# Uruchomienie Puma
export RACK_ENV=development
bundle exec puma config.ru \
    --port 4567 \
    --bind tcp://0.0.0.0:4567 \
    --workers 2 \
    --threads 2:8 \
    --pidfile "$PID_FILE" \
    >> "$LOG_FILE" 2>&1 &

sleep 2

if [ -f "$PID_FILE" ] && kill -0 "$(cat $PID_FILE)" 2>/dev/null; then
    echo "Aplikacja uruchomiona! PID: $(cat $PID_FILE)"
    echo "Dostepna pod: http://localhost:4567"
    echo ""
    echo "Aby zatrzymac: kill \$(cat $PID_FILE)"
    echo "Lub: ./stop_app.sh"
else
    echo "BLAD: Aplikacja nie uruchomila sie!"
    echo "Sprawdz logi: tail -50 $LOG_FILE"
    exit 1
fi
