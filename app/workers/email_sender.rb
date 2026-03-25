#!/usr/bin/env ruby
# encoding: utf-8
# Worker emailowy - nasluchuje na kolejce emails
# Uruchamiany: ruby workers/email_sender.rb

$stdout.sync = true
$stderr.sync = true

$LOAD_PATH.unshift File.join(File.dirname(__FILE__), '..')

require 'bunny'
require 'pg'
require 'logger'
require 'json'
require 'mail'

require_relative '../models/user'
require_relative '../models/order'
require_relative '../services/email_service'

DB_CONFIG  = { 
  host: ENV["POSTGRES_HOST"], 
  port: ENV["POSTGRES_PORT"], 
  dbname: ENV["POSTGRES_DB"], 
  user: ENV["POSTGRES_USER"], 
  password: ENV["POSTGRES_PASSWORD"] 
}

RABBIT_URL = ENV["RABBIT_URL"]
QUEUE_NAME = 'ecommerce.emails'

class MultiIO
  def initialize(*targets); @targets = targets; end
  def write(*args); @targets.each { |t| t.write(*args) }; end
  def close; @targets.each(&:close); end
end

$logger = Logger.new(
  MultiIO.new(STDOUT, File.open(File.join(File.dirname(__FILE__), '../logs/worker.log'), 'a'))
)

pid_file = File.join(File.dirname(__FILE__), '../tmp/pids/email_sender.pid')
File.write(pid_file, Process.pid)
$logger.info "Email sender worker started, PID: #{Process.pid}"

begin
  $db = PG.connect(DB_CONFIG)
rescue PG::Error => e
  $logger.fatal "DB connection failed: #{e.message}"
  exit 1
end

connection = Bunny.new(RABBIT_URL)
begin
  connection.start
rescue Bunny::TCPConnectionFailed => e
  $logger.fatal "RabbitMQ connection failed: #{e.message}"
  exit 1
end

channel = connection.create_channel
channel.prefetch(1)
queue   = channel.queue(QUEUE_NAME, durable: true)

$logger.info "Waiting for messages on: #{QUEUE_NAME}"

email_svc = EmailService.new

queue.subscribe(block: true, manual_ack: true) do |delivery_info, _props, body|
  begin
    message = JSON.parse(body)
    $logger.info "Email job received: #{message['type']} for order #{message['order_id']}"

    order = Order.find(message['order_id'])

    unless order
      $logger.warn "Order #{message['order_id']} not found for email"
      channel.ack(delivery_info.delivery_tag)
      next
    end

    case message['type']
    when 'order_confirmation'
      email_svc.send_confirmation(order)
    when 'status_update'
      email_svc.send_status_update(order, message['old_status'])
    else
      $logger.warn "Unknown email type: #{message['type']}"
    end

    channel.ack(delivery_info.delivery_tag)

  rescue => e
    $logger.error "Email worker error: #{e.message}"
    channel.nack(delivery_info.delivery_tag, false, false)  # drop message
  end
end

at_exit do
  connection.close
  $db.close
  File.delete(pid_file) if File.exist?(pid_file)
end
