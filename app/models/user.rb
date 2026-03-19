# encoding: utf-8
# Model uzytkownika
# TODO: walidacja emaila

require 'bcrypt'

class User
  attr_accessor :id, :email, :name, :role, :password_hash, :created_at

  def initialize(attrs = {})
    @id            = attrs['id'] || attrs[:id]
    @email         = attrs['email'] || attrs[:email]
    @name          = attrs['name'] || attrs[:name]
    @role          = attrs['role'] || attrs[:role] || 'customer'
    @password_hash = attrs['password_hash'] || attrs[:password_hash]
    @created_at    = attrs['created_at'] || attrs[:created_at]
  end

  def self.find(id)
    result = $db.exec_params(
      "SELECT * FROM users WHERE id = $1 LIMIT 1",
      [id]
    )
    return nil if result.ntuples == 0
    new(result[0])
  rescue => e
    $logger.error "User.find error: #{e.message}"
    nil
  end

  def self.find_by_email(email)
    result = $db.exec_params(
      "SELECT * FROM users WHERE email = $1 LIMIT 1",
      [email.downcase]
    )
    return nil if result.ntuples == 0
    new(result[0])
  rescue => e
    $logger.error "User.find_by_email error: #{e.message}"
    nil
  end

  def self.authenticate(email, password)
    user = find_by_email(email)
    return nil unless user
    return nil unless BCrypt::Password.new(user.password_hash) == password
    user
  rescue => e
    $logger.error "Auth error: #{e.message}"
    nil
  end

  def self.create(attrs)
    password_hash = BCrypt::Password.create(attrs[:password]).to_s

    result = $db.exec_params(
      "INSERT INTO users (email, name, password_hash, role, created_at)
       VALUES ($1, $2, $3, $4, NOW())
       RETURNING *",
      [attrs[:email].downcase, attrs[:name], password_hash, attrs[:role] || 'customer']
    )
    new(result[0])
  rescue PG::UniqueViolation
    nil  # email juz istnieje
  rescue => e
    $logger.error "User.create error: #{e.message}"
    nil
  end

  def self.count
    result = $db.exec("SELECT COUNT(*) FROM users")
    result[0]['count'].to_i
  end

  def admin?
    role == 'admin'
  end

  def to_s
    "User##{id}(#{email})"
  end
end
