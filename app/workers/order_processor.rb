#!/usr/bin/env ruby
# encoding: utf-8
# Worker zamowien - nasluchuje na kolejce payments
# Uruchamiany oddzielnie: ruby workers/order_processor.rb
# PID zapisywany do tmp/pids/order_processor.pid
#
# UWAGA: nie uruchamiac wielu instancji bez zrozumienia konsekwencji!
# Tomek uruchomil 3 instancje i zamowienia sie powtorzly - 2021-08-15

$stdout.sync = true
$stderr.sync = true

$LOAD_PATH.unshift File.join(File.dirname(__FILE__), '..')

require 'bunny'
require 'pg'
require 'redis'
require 'logger'
require 'json'

require_relative '../models/user'
require_relative '../models/product'
require_relative '../models/order'
require_relative '../services/payment_gateway'
require_relative '../services/inventory_service'

# Hardcoded - tak samo jak w app.rb
DB_CONFIG  = { 
  host: ENV["POSTGRES_HOST"], 
  port: ENV["POSTGRES_PORT"], 
  dbname: ENV["POSTGRES_DB"], 
  user: ENV["POSTGRES_USER"], 
  password: ENV["POSTGRES_PASSWORD"] 
}

RABBIT_URL = ENV["RABBIT_URL"]
REDIS_URL  = ENV["REDIS_URL"]
QUEUE_NAME = 'ecommerce.payments'

class MultiIO
  def initialize(*targets); @targets = targets; end
  def write(*args); @targets.each { |t| t.write(*args) }; end
  def close; @targets.each(&:close); end
end

# Logger - zapisuje do worker.log
$logger = Logger.new(
  MultiIO.new(STDOUT, File.open(File.join(File.dirname(__FILE__), '../logs/worker.log'), 'a'))
)

# PID file
pid_file = File.join(File.dirname(__FILE__), '../tmp/pids/order_processor.pid')
File.write(pid_file, Process.pid)
$logger.info "Order processor started, PID: #{Process.pid}"

# Polaczenie z baza - bez retry, jak pada to pada
begin
  $db = PG.connect(DB_CONFIG)
  $logger.info "DB connected"
rescue PG::Error => e
  $logger.fatal "Cannot connect to DB: #{e.message}"
  exit 1
end

begin
  $redis = Redis.new(url: REDIS_URL)
  $redis.ping
  $logger.info "Redis connected"
rescue => e
  $logger.error "Redis unavailable: #{e.message}"
  $redis = nil
end

# Polaczenie z RabbitMQ - bez retry
connection = Bunny.new(RABBIT_URL)
begin
  connection.start
  $logger.info "RabbitMQ connected"
rescue Bunny::TCPConnectionFailed => e
  $logger.fatal "Cannot connect to RabbitMQ: #{e.message}"
  $logger.fatal "Is RabbitMQ running? sudo rabbitmq-server -detached"
  exit 1
end

channel = connection.create_channel
channel.prefetch(1)  # Jeden komunikat na raz

queue = channel.queue(QUEUE_NAME, durable: true)

$logger.info "Waiting for messages on queue: #{QUEUE_NAME}"
$logger.info "Press CTRL+C to stop"

# Glowna petla
queue.subscribe(block: true, manual_ack: true) do |delivery_info, properties, body|
  begin
    $logger.info "Received message: #{body}"
    message = JSON.parse(body)

    order_id = message['order_id']
    order    = Order.find(order_id)

    if order.nil?
      $logger.error "Order #{order_id} not found, acknowledging to remove from queue"
      channel.ack(delivery_info.delivery_tag)
      next
    end

    $logger.info "Processing payment for order #{order.id}"
    order.update_status('processing')

    # Przetworz platnosc
    gateway = PaymentGateway.new
    result  = gateway.process(order)

    if result[:success]
      $logger.info "Payment successful for order #{order.id}: #{result[:transaction_id]}"

      # Zaktualizuj stan magazynowy
      order.items.each do |item|
        InventoryService.confirm_sale(item['product_id'], item['quantity'])
      end

      channel.ack(delivery_info.delivery_tag)
    else
      $logger.error "Payment failed for order #{order.id}: #{result[:error]}"
      # Nie ponawiamy - zamowienie jest cancelled
      # TODO: mechanizm ponawiania dla tymczasowych bledow
      channel.ack(delivery_info.delivery_tag)
    end

  rescue JSON::ParserError => e
    $logger.error "Invalid JSON in message: #{body}"
    channel.ack(delivery_info.delivery_tag)  # Wyrzucamy zepsute wiadomosci
  rescue => e
    $logger.error "Error processing message: #{e.message}"
    $logger.error e.backtrace.first(5).join("\n")
    # Nack - wiadomosc wraca do kolejki
    # Ale nie mamy dead letter queue wiec moze zapetlic nieskonczona ilosc razy
    channel.nack(delivery_info.delivery_tag, false, true)
  end
end

# Cleanup
at_exit do
  $logger.info "Shutting down order processor..."
  connection.close
  $db.close
  File.delete(pid_file) if File.exist?(pid_file)
end
