# encoding: utf-8
# Koszyk - trzymamy w Redis
# Jesli Redis nie dziala, koszyk sie gubi - wiadomo
# Tomek probowal zrobic fallback do cookie ale sie posypalo wiec usunalem

class Cart
  CART_TTL = 86400 * (ENV["CART_TTL_DAYS"] || 7).to_i # 7 dni

  def initialize(session_id)
    @session_id = session_id
    @key        = "cart:#{session_id}"
  end

  def self.for_session(session_id)
    new(session_id)
  end

  def items
    return {} unless $redis
    data = $redis.get(@key)
    return {} unless data
    JSON.parse(data)
  rescue => e
    $logger.error "Cart.items error: #{e.message}"
    {}
  end

  def items_with_products
    cart_items = items
    return [] if cart_items.empty?

    product_ids = cart_items.keys.map(&:to_i)

    # N+1 query - wiadomo, ale nie ma czasu naprawiac
    product_ids.map do |pid|
      product = Product.find(pid)
      next unless product
      {
        product:  product,
        quantity: cart_items[pid.to_s].to_i,
        subtotal: product.price * cart_items[pid.to_s].to_i
      }
    end.compact
  end

  def add_item(product_id, quantity = 1)
    return unless $redis
    current = items
    pid = product_id.to_s
    current[pid] = (current[pid] || 0).to_i + quantity
    save(current)
  end

  def remove_item(product_id)
    return unless $redis
    current = items
    current.delete(product_id.to_s)
    save(current)
  end

  def update_quantity(product_id, quantity)
    return unless $redis
    current = items
    current[product_id.to_s] = quantity
    save(current)
  end

  def clear
    return unless $redis
    $redis.del(@key)
  rescue => e
    $logger.error "Cart.clear error: #{e.message}"
  end

  def total
    items_with_products.sum { |item| item[:subtotal] }
  end

  def item_count
    items.values.map(&:to_i).sum
  end

  def empty?
    items.empty?
  end

  private

  def save(data)
    $redis.setex(@key, CART_TTL, data.to_json)
  rescue => e
    $logger.error "Cart.save error: #{e.message}"
  end
end
