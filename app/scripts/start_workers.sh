#!/bin/bash
# Skrypt startowy workerow RabbitMQ
# Uruchom PO start_app.sh bo workery potrzebuja tych samych zasobow
# Kazdy worker to oddzielny proces Ruby!
# Tomek: "nie uruchamiac wiecej niz jednej instancji kazdego workera"

set -e

echo "================================================"
echo " Sklep Ecommerce - Workers Start"
echo " $(date)"
echo "================================================"

if [ ! -f "app.rb" ]; then
    echo "BLAD: Uruchom z katalogu projektu!"
    exit 1
fi

mkdir -p logs tmp/pids

# Sprawdz RabbitMQ - workery bez niego nie maja sensu
echo "Sprawdzam RabbitMQ..."
MAX_WAIT=30
WAIT=0
while ! rabbitmqctl status &>/dev/null; do
    if [ $WAIT -ge $MAX_WAIT ]; then
        echo "BLAD: RabbitMQ nie odpowiada po ${MAX_WAIT}s"
        echo "Uruchom: sudo rabbitmq-server -detached"
        exit 1
    fi
    echo "Czekam na RabbitMQ... ($WAIT/${MAX_WAIT}s)"
    sleep 5
    WAIT=$((WAIT + 5))
done
echo "RabbitMQ: OK"

# Funkcja startujaca workera
start_worker() {
    local worker_name=$1
    local worker_file=$2
    local pid_file="./tmp/pids/${worker_name}.pid"

    # Sprawdz czy juz dziala
    if [ -f "$pid_file" ]; then
        OLD_PID=$(cat "$pid_file")
        if kill -0 "$OLD_PID" 2>/dev/null; then
            echo "UWAGA: $worker_name juz dziala (PID: $OLD_PID) - pomijam"
            return
        fi
        rm -f "$pid_file"
    fi

    echo "Uruchamianie: $worker_name..."
    bundle exec ruby "$worker_file" \
        >> "./logs/worker.log" 2>&1 &

    local pid=$!
    echo $pid > "$pid_file"

    sleep 1

    if kill -0 "$pid" 2>/dev/null; then
        echo "$worker_name uruchomiony (PID: $pid)"
    else
        echo "BLAD: $worker_name nie uruchomil sie! Sprawdz logi."
    fi
}

# Uruchamianie workerow
start_worker "order_processor"  "workers/order_processor.rb"
start_worker "email_sender"     "workers/email_sender.rb"
start_worker "payment_processor" "workers/payment_processor.rb"

echo ""
echo "Workery uruchomione. Logi: ./logs/worker.log"
echo ""
echo "Status workerow:"
for pid_file in tmp/pids/*.pid; do
    if [ -f "$pid_file" ]; then
        name=$(basename "$pid_file" .pid)
        pid=$(cat "$pid_file")
        if kill -0 "$pid" 2>/dev/null; then
            echo "  [OK]  $name (PID: $pid)"
        else
            echo "  [ERR] $name - nie dziala!"
        fi
    fi
done

echo ""
echo "Aby zatrzymac workery: ./stop_workers.sh"
echo "Logi: tail -f ./logs/worker.log"
