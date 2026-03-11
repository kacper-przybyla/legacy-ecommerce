# encoding: utf-8
# Model zamowienia
# Statusy: pending -> processing -> paid -> shipped -> delivered -> cancelled
# UWAGA: nie zmieniac nazw statusow - sa hardcoded w emailach i w panelu admina

class Order
  STATUSES = %w[pending processing paid shipped delivered cancelled refunded].freeze

  attr_accessor :id, :user_id, :status, :total, :items_data,
                :shipping_name, :shipping_address, :shipping_city,
                :shipping_zip, :payment_method, :payment_ref,
                :created_at, :updated_at,
                :user_email, :user_name  # z JOIN w zapytaniach admina

  def initialize(attrs = {})
    @id               = attrs['id']&.to_i || attrs[:id]
    @user_id          = attrs['user_id']&.to_i || attrs[:user_id]
    @status           = attrs['status'] || attrs[:status] || 'pending'
    @total            = (attrs['total'] || attrs[:total]).to_f
    @items_data       = attrs['items_data'] || attrs[:items_data]
    @shipping_name    = attrs['shipping_name'] || attrs[:shipping_name]
    @shipping_address = attrs['shipping_address'] || attrs[:shipping_address]
    @shipping_city    = attrs['shipping_city'] || attrs[:shipping_city]
    @shipping_zip     = attrs['shipping_zip'] || attrs[:shipping_zip]
    @payment_method   = attrs['payment_method'] || attrs[:payment_method]
    @payment_ref      = attrs['payment_ref'] || attrs[:payment_ref]
    @created_at       = attrs['created_at'] || attrs[:created_at]
    @updated_at       = attrs['updated_at'] || attrs[:updated_at]
    @user_email       = attrs['user_email'] || attrs[:user_email]
    @user_name        = attrs['user_name']  || attrs[:user_name]
  end

  def items
    return [] unless @items_data
    JSON.parse(@items_data)
  rescue
    []
  end

  def self.find(id)
    result = $db.exec_params(
      "SELECT * FROM orders WHERE id = $1 LIMIT 1",
      [id.to_i]
    )
    return nil if result.ntuples == 0
    new(result[0])
  end

  def self.create(attrs)
    items_json = attrs[:items].map do |item|
      {
        product_id:   item[:product].id,
        product_name: item[:product].name,
        price:        item[:product].price,
        quantity:     item[:quantity],
        subtotal:     item[:subtotal]
      }
    end.to_json

    result = $db.exec_params(
      "INSERT INTO orders
         (user_id, status, total, items_data, shipping_name, shipping_address,
          shipping_city, shipping_zip, payment_method, created_at, updated_at)
       VALUES ($1, $2, $3, $4, $5, $6, $7, $8, $9, NOW(), NOW())
       RETURNING *",
      [
        attrs[:user_id],
        'pending',
        attrs[:total],
        items_json,
        attrs[:shipping_name],
        attrs[:shipping_addr],
        attrs[:shipping_city],
        attrs[:shipping_zip],
        attrs[:payment_method] || 'card'
      ]
    )
    new(result[0])
  rescue => e
    $logger.error "Order.create error: #{e.message}"
    $logger.error e.backtrace.first(3).join("\n")
    nil
  end

  def update_status(new_status)
    return false unless STATUSES.include?(new_status)
    $db.exec_params(
      "UPDATE orders SET status = $1, updated_at = NOW() WHERE id = $2",
      [new_status, @id]
    )
    @status = new_status
    true
  end

  def update_payment_ref(ref)
    $db.exec_params(
      "UPDATE orders SET payment_ref = $1, status = 'paid', updated_at = NOW() WHERE id = $2",
      [ref, @id]
    )
    @payment_ref = ref
    @status = 'paid'
  end

  def self.for_user(user_id)
    result = $db.exec_params(
      "SELECT * FROM orders WHERE user_id = $1 ORDER BY created_at DESC",
      [user_id]
    )
    result.map { |r| new(r) }
  end

  def self.all_with_users
    result = $db.exec(
      "SELECT o.*, u.email as user_email, u.name as user_name
       FROM orders o
       LEFT JOIN users u ON o.user_id = u.id
       ORDER BY o.created_at DESC
       LIMIT 100"
    )
    result.map { |r| new(r) }
  end

  def self.by_status(status)
    result = $db.exec_params(
      "SELECT o.*, u.email as user_email
       FROM orders o
       LEFT JOIN users u ON o.user_id = u.id
       WHERE o.status = $1
       ORDER BY o.created_at DESC",
      [status]
    )
    result.map { |r| new(r) }
  end

  def self.recent(limit = 10)
    result = $db.exec_params(
      "SELECT o.*, u.email as user_email
       FROM orders o
       LEFT JOIN users u ON o.user_id = u.id
       ORDER BY o.created_at DESC
       LIMIT $1",
      [limit]
    )
    result.map { |r| new(r) }
  end

  def self.count
    $db.exec("SELECT COUNT(*) FROM orders")[0]['count'].to_i
  end

  def self.count_by_status(status)
    $db.exec_params(
      "SELECT COUNT(*) FROM orders WHERE status = $1",
      [status]
    )[0]['count'].to_i
  end

  def self.revenue_today
    result = $db.exec(
      "SELECT COALESCE(SUM(total), 0) as revenue
       FROM orders
       WHERE status IN ('paid','shipped','delivered')
       AND DATE(created_at) = CURRENT_DATE"
    )
    result[0]['revenue'].to_f
  end

  def self.revenue_month
    result = $db.exec(
      "SELECT COALESCE(SUM(total), 0) as revenue
       FROM orders
       WHERE status IN ('paid','shipped','delivered')
       AND DATE_TRUNC('month', created_at) = DATE_TRUNC('month', CURRENT_DATE)"
    )
    result[0]['revenue'].to_f
  end

  def status_label
    {
      'pending'    => 'Oczekujące',
      'processing' => 'W trakcie',
      'paid'       => 'Opłacone',
      'shipped'    => 'Wysłane',
      'delivered'  => 'Dostarczone',
      'cancelled'  => 'Anulowane',
      'refunded'   => 'Zwrócone'
    }[@status] || @status
  end
end
