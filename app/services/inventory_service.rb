# encoding: utf-8
# Serwis stanu magazynowego
# Niby proste ale Tomek to skomplikowal przez te rezerwacje
# Rezerwacje sa trzymane w Redis z TTL 15 minut

class InventoryService
  RESERVATION_TTL = ENV["REDIS_RESERVATION_TTL"]  # 15 minut w sekundach

  def self.available?(product_id, quantity)
    product = Product.find(product_id)
    return false unless product

    reserved = reserved_quantity(product_id)
    actual_available = product.stock - reserved

    $logger.debug "Inventory check: product=#{product_id}, stock=#{product.stock}, reserved=#{reserved}, needed=#{quantity}"
    actual_available >= quantity
  end

  def self.reserve(product_id, quantity, cart_id)
    return unless $redis
    key = "inventory:reservation:#{product_id}:#{cart_id}"
    $redis.setex(key, RESERVATION_TTL, quantity)
    $logger.info "Reserved #{quantity} units of product #{product_id} for cart #{cart_id}"
  rescue => e
    $logger.error "Inventory reserve failed: #{e.message}"
  end

  def self.release(product_id, cart_id)
    return unless $redis
    key = "inventory:reservation:#{product_id}:#{cart_id}"
    $redis.del(key)
  rescue => e
    $logger.error "Inventory release failed: #{e.message}"
  end

  def self.confirm_sale(product_id, quantity)
    # Zmniejsz stan magazynowy w bazie
    $db.exec_params(
      "UPDATE products SET stock = stock - $1 WHERE id = $2 AND stock >= $1",
      [quantity, product_id]
    )
  rescue => e
    $logger.error "Inventory confirm_sale failed: #{e.message}"
  end

  def self.restock(product_id, quantity)
    $db.exec_params(
      "UPDATE products SET stock = stock + $1 WHERE id = $2",
      [quantity, product_id]
    )
    $logger.info "Restocked product #{product_id}: +#{quantity}"
  rescue => e
    $logger.error "Restock failed: #{e.message}"
  end

  private

  def self.reserved_quantity(product_id)
    return 0 unless $redis
    keys = $redis.keys("inventory:reservation:#{product_id}:*")
    return 0 if keys.empty?

    # Sumowanie rezerwacji - moze byc wolne przy duzo kluczach
    # TODO: uzyc Redis hash zamiast oddzielnych kluczy
    keys.sum { |k| $redis.get(k).to_i }
  rescue => e
    $logger.error "reserved_quantity error: #{e.message}"
    0
  end
end
