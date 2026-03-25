# encoding: utf-8
# Model produktu
# Marek: dodal price_gross zeby bylo z VAT ale nie do konca dziala
# Tomek: zmienilem z float na decimal ale nie sprawdzalem na produkcji

class Product
  attr_accessor :id, :name, :description, :price, :category,
                :stock, :image_url, :active, :featured, :sku, :created_at

  VAT_RATE = (ENV["VAT_RATE"] || 0.23).to_f  # 23% VAT - Polish standard

  def initialize(attrs = {})
    @id          = attrs['id']&.to_i || attrs[:id]
    @name        = attrs['name'] || attrs[:name]
    @description = attrs['description'] || attrs[:description]
    @price       = (attrs['price'] || attrs[:price]).to_f
    @category    = attrs['category'] || attrs[:category]
    @stock       = (attrs['stock'] || attrs[:stock] || 0).to_i
    @image_url   = attrs['image_url'] || attrs[:image_url]
    @active      = attrs['active'] == 't' || attrs['active'] == true || attrs[:active]
    @featured    = attrs['featured'] == 't' || attrs['featured'] == true || attrs[:featured]
    @sku         = attrs['sku'] || attrs[:sku]
    @created_at  = attrs['created_at'] || attrs[:created_at]
  end

  def price_gross
    (price * (1 + VAT_RATE)).round(2)
  end

  def in_stock?
    stock > 0
  end

  def self.find(id)
    result = $db.exec_params(
      "SELECT * FROM products WHERE id = $1 LIMIT 1",
      [id.to_i]
    )
    return nil if result.ntuples == 0
    new(result[0])
  end

  def self.all
    result = $db.exec("SELECT * FROM products ORDER BY created_at DESC")
    result.map { |r| new(r) }
  end

  def self.all_active
    result = $db.exec(
      "SELECT * FROM products WHERE active = true ORDER BY name ASC LIMIT 50"
    )
    result.map { |r| new(r) }
  end

  def self.featured(limit = 6)
    result = $db.exec_params(
      "SELECT * FROM products WHERE active = true AND featured = true LIMIT $1",
      [limit]
    )
    result.map { |r| new(r) }
  end

  def self.search(query)
    # UWAGA: podatne na SQL injection jesli ktos nie uzywa parametrow
    # ale tutaj uzywamy parametrow wiec ok
    result = $db.exec_params(
      "SELECT * FROM products
       WHERE active = true
       AND (name ILIKE $1 OR description ILIKE $1)
       ORDER BY name",
      ["%#{query}%"]
    )
    result.map { |r| new(r) }
  end

  def self.by_category(category)
    result = $db.exec_params(
      "SELECT * FROM products WHERE active = true AND category = $1 ORDER BY name",
      [category]
    )
    result.map { |r| new(r) }
  end

  def self.paginate(page, per_page)
    offset = (page - 1) * per_page
    result = $db.exec_params(
      "SELECT * FROM products WHERE active = true ORDER BY name LIMIT $1 OFFSET $2",
      [per_page, offset]
    )
    result.map { |r| new(r) }
  end

  def self.related(category, exclude_id, limit = 4)
    result = $db.exec_params(
      "SELECT * FROM products
       WHERE active = true AND category = $1 AND id != $2
       ORDER BY RANDOM()
       LIMIT $3",
      [category, exclude_id, limit]
    )
    result.map { |r| new(r) }
  end

  def self.categories
    result = $db.exec(
      "SELECT DISTINCT category FROM products WHERE active = true ORDER BY category"
    )
    result.map { |r| r['category'] }
  end

  def self.create(attrs)
    result = $db.exec_params(
      "INSERT INTO products (name, description, price, category, stock, image_url, active, featured, created_at)
       VALUES ($1, $2, $3, $4, $5, $6, $7, $8, NOW())
       RETURNING *",
      [
        attrs[:name],
        attrs[:description],
        attrs[:price],
        attrs[:category],
        attrs[:stock] || 0,
        attrs[:image_url],
        true,
        false
      ]
    )
    new(result[0])
  rescue => e
    $logger.error "Product.create error: #{e.message}"
    nil
  end

  def update_stock(quantity)
    $db.exec_params(
      "UPDATE products SET stock = stock - $1 WHERE id = $2",
      [quantity, @id]
    )
    @stock -= quantity
  end

  def self.count
    result = $db.exec("SELECT COUNT(*) FROM products")
    result[0]['count'].to_i
  end

  def to_json(*args)
    {
      id:          @id,
      name:        @name,
      price:       @price,
      price_gross: price_gross,
      category:    @category,
      stock:       @stock,
      in_stock:    in_stock?
    }.to_json
  end
end
