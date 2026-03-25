#!/bin/bash
# Skrypt startowy aplikacji webowej
# Autor: Marek, poprawki Tomek
# UWAGA: uruchamiac z glownego katalogu projektu!
# cd /var/www/ecommerce && ./start_app.sh

set -e

echo "================================================"
echo " Sklep Ecommerce - Start"
echo " $(date)"
echo "================================================"


# Inicjalizacja bazy danych (jesli potrzeba)
export PGPASSWORD="$POSTGRES_PASSWORD"
echo "Sprawdzam baze danych..."
if ! psql -h "$POSTGRES_HOST" -U "$POSTGRES_USER" -d "$POSTGRES_DB" -c "\d users" &>/dev/null; then
    echo "Baza danych PostgreSQL pusta - wgrywam schema i seed..."
    psql -h "$POSTGRES_HOST" -U "$POSTGRES_USER" -d "$POSTGRES_DB" -f db/schema.sql
    psql -h "$POSTGRES_HOST" -U "$POSTGRES_USER" -d "$POSTGRES_DB" -f db/seeds.sql
fi


echo ""
echo "Uruchamianie aplikacji na porcie 4567..."
echo "Logi: app/logs/app.log"
echo ""

# Uruchomienie Puma
export RACK_ENV=$ENVIRONMENT

if [ "$ENVIRONMENT" = "development" ]; then
    exec rerun --pattern '**/*.rb' -- bundle exec puma config.ru --bind tcp://$SINATRA_BIND:$SINATRA_PORT --workers 2 --threads 2:8
else
    exec bundle exec puma config.ru --bind tcp://$SINATRA_BIND:$SINATRA_PORT --workers 2 --threads 2:8
fi

