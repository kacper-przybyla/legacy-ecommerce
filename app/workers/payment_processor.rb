#!/usr/bin/env ruby
# encoding: utf-8
# Worker inventory - nasluchuje na kolejce inventory
# Uwaga: ta kolejka jest uzywana do aktualizacji stanow magazynowych
# po potwierdzeniu platnosci. Nie mylic z order_processor!
# Historia: Marek zrobil to jako osobny worker bo "skalowanie"
# ale w praktyce rzadko uzywa sie wiecej niz jednej instancji

$stdout.sync = true
$stderr.sync = true

$LOAD_PATH.unshift File.join(File.dirname(__FILE__), '..')

require 'bunny'
require 'pg'
require 'redis'
require 'logger'
require 'json'

require_relative '../models/product'
require_relative '../models/order'
require_relative '../services/inventory_service'

DB_CONFIG  = { 
  host: ENV["POSTGRES_HOST"], 
  port: ENV["POSTGRES_PORT"], 
  dbname: ENV["POSTGRES_DB"], 
  user: ENV["POSTGRES_USER"], 
  password: ENV["POSTGRES_PASSWORD"] 
}

RABBIT_URL = ENV["RABBIT_URL"]
REDIS_URL  = ENV["REDIS_URL"]
QUEUE_NAME = 'ecommerce.inventory'

class MultiIO
  def initialize(*targets); @targets = targets; end
  def write(*args); @targets.each { |t| t.write(*args) }; end
  def close; @targets.each(&:close); end
end

log_path = File.join(File.dirname(__FILE__), '../logs/worker.log')
$logger  = Logger.new(MultiIO.new(STDOUT, File.open(log_path, 'a')))

pid_file = File.join(File.dirname(__FILE__), '../tmp/pids/payment_processor.pid')
File.write(pid_file, Process.pid)
$logger.info "Inventory/Payment worker started, PID: #{Process.pid}"

begin
  $db = PG.connect(DB_CONFIG)
rescue PG::Error => e
  $logger.fatal "DB failed: #{e.message}"
  exit 1
end

begin
  $redis = Redis.new(url: REDIS_URL)
  $redis.ping
rescue => e
  $logger.warn "Redis unavailable: #{e.message}"
  $redis = nil
end

conn = Bunny.new(RABBIT_URL)
begin
  conn.start
rescue => e
  $logger.fatal "RabbitMQ failed: #{e.message}"
  exit 1
end

ch    = conn.create_channel
ch.prefetch(1)
queue = ch.queue(QUEUE_NAME, durable: true)

$logger.info "Inventory worker listening on: #{QUEUE_NAME}"

queue.subscribe(block: true, manual_ack: true) do |di, _props, body|
  begin
    msg = JSON.parse(body)
    $logger.info "Inventory job: #{msg.inspect}"

    case msg['type']
    when 'reserve'
      InventoryService.reserve(msg['product_id'], msg['quantity'], msg['cart_id'])

    when 'release'
      InventoryService.release(msg['product_id'], msg['cart_id'])

    when 'confirm'
      order = Order.find(msg['order_id'])
      if order
        order.items.each do |item|
          InventoryService.confirm_sale(item['product_id'], item['quantity'])
          $logger.info "Inventory confirmed: product=#{item['product_id']} qty=#{item['quantity']}"
        end
      end

    when 'restock'
      InventoryService.restock(msg['product_id'], msg['quantity'])

    else
      $logger.warn "Unknown inventory message type: #{msg['type']}"
    end

    ch.ack(di.delivery_tag)

  rescue => e
    $logger.error "Inventory worker error: #{e.message}"
    $logger.error e.backtrace.first(3).join("\n")
    ch.nack(di.delivery_tag, false, false)
  end
end

at_exit do
  conn.close
  $db.close
  File.delete(pid_file) if File.exist?(pid_file)
end
