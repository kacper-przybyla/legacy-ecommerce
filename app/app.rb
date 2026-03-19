#!/usr/bin/env ruby
# encoding: utf-8

# Glowna aplikacja e-commerce
# Autor: Marek K. (marek@firma.pl)
# Data: gdzies w 2019, potem poprawki przez Tomka w 2021
# UWAGA: nie modyfikowac bez konsultacji z Markiem (ale Marek juz nie pracuje)

require 'sinatra'
require 'sinatra/reloader' if development?
require 'json'
require 'yaml'
require 'logger'
require 'pg'
require 'redis'
require 'bcrypt'
require 'bunny'

# MultiIO MUSI byc tutaj - uzywane przez logger ponizej
# (bylo na dole pliku - Tomek przesunal zeby nie bylo bledu NameError)
class MultiIO
  def initialize(*targets)
    @targets = targets
  end

  def write(*args)
    @targets.each { |t| t.write(*args) }
  end

  def close
    @targets.each(&:close)
  end
end

# Ladowanie modeli - kolejnosc ma znaczenie!
require_relative 'models/user'
require_relative 'models/product'
require_relative 'models/cart'
require_relative 'models/order'

# Serwisy
require_relative 'services/payment_gateway'
require_relative 'services/email_service'
require_relative 'services/inventory_service'

# ===========================================================================
# KONFIGURACJA - hardcoded bo YAML nie dziala na serwerze Marka
# ===========================================================================

APP_ROOT     = ENV["APP_ROOT_PATH"]
UPLOAD_DIR   = ENV["UPLOAD_DIR_PATH"]  # bylo: '/var/www/app/uploads' ale nie ma na tym serwerze
LOG_DIR      = ENV["LOG_DIR_PATH"]
TMP_DIR      = ENV["TMP_DIR_PATH"]
PID_DIR      = ENV["PID_DIR_PATH"]

DB_CONFIG = {
  host:     ENV["POSTGRES_HOST"],
  port:     ENV["POSTGRES_PORT"],
  dbname:   ENV["POSTGRES_DB"],
  user:     ENV["POSTGRES_USER"],
  password: ENV["POSTGRES_PASSWORD"]
}

REDIS_URL  = ENV["REDIS_URL"]
RABBIT_URL = ENV["RABBIT_URL"]

# ===========================================================================
# INICJALIZACJA
# ===========================================================================

# Logger - zapisuje do pliku i konsoli (dev mode)
$logger = Logger.new(MultiIO.new(STDOUT, File.open(File.join(LOG_DIR, 'app.log'), 'a')))
level_str = ENV['LOGGER_LEVEL'] || 'DEBUG'
$logger.level = Logger.const_get(level_str.upcase)# TODO: na produkcji zmienic na INFO


# Polaczenie z baza - bez retry, jak nie dziala to sie wysypie
begin
  $db = PG.connect(DB_CONFIG)
  $logger.info "Polaczono z baza danych PostgreSQL"
rescue PG::Error => e
  $logger.fatal "BLAD BAZY DANYCH: #{e.message}"
  $logger.fatal "Sprawdz czy PostgreSQL dziala: sudo service postgresql start"
  exit 1  # Twardwe wyjscie - aplikacja nie ruszy bez bazy
end

# Redis dla sesji
begin
  $redis = Redis.new(url: REDIS_URL)
  $redis.ping
  $logger.info "Polaczono z Redis"
rescue Redis::CannotConnectError => e
  $logger.error "Redis niedostepny: #{e.message}"
  $logger.error "Uruchom: redis-server /etc/redis/redis.conf"
  # Redis nie jest krytyczny - aplikacja dziala bez cache (wolniej)
end

# RabbitMQ - tylko sprawdzenie polaczenia
begin
  $rabbit_conn = Bunny.new(RABBIT_URL)
  $rabbit_conn.start
  $rabbit_channel = $rabbit_conn.create_channel
  $logger.info "Polaczono z RabbitMQ"
rescue Bunny::TCPConnectionFailed => e
  $logger.error "RabbitMQ niedostepny: #{e.message}"
  $logger.error "Uruchom: sudo rabbitmq-server -detached"
end

# Tworzenie potrzebnych katalogow
[LOG_DIR, TMP_DIR, PID_DIR].each do |dir|
  Dir.mkdir(dir) unless Dir.exist?(dir)
end

# Upload dir - musi byc /var/www/app/uploads (hardcoded w kilku miejscach)
unless Dir.exist?(UPLOAD_DIR)
  $logger.warn "UPLOAD_DIR nie istnieje: #{UPLOAD_DIR}"
  $logger.warn "Tworze katalog tymczasowy - NAPRAWIC PRZED PRODUKCJA"
  UPLOAD_DIR_ACTUAL = File.join(APP_ROOT, 'public', 'uploads')
  Dir.mkdir(UPLOAD_DIR_ACTUAL) unless Dir.exist?(UPLOAD_DIR_ACTUAL)
end

# ===========================================================================
# SINATRA KONFIGURACJA
# ===========================================================================

configure do
  set :server, ENV["SINATRA_SERVER"]
  set :port, ENV["SINATRA_PORT"]
  set :bind, ENV["SINATRA_BIND"]
  set :root, ENV["APP_ROOT_PATH"]
  set :views, ENV["VIEWS_DIR_PATH"]
  set :public_folder, ENV["PUBLIC_DIR_PATH"]

  # Sesje przez Redis
  use Rack::Session::Cookie,
      key:          ENV["RACK_SESSION_KEY"],
      path:         ENV["RACK_SESSION_PATH"],
      expire_after:  ENV["RACK_SESSION_EXPIRE_AFTER"].to_i,  # 1 dzien
      secret:       ENV["RACK_SESSION_SECRET"]
      # TODO: wziac z env var ale nie wiadomo jak sie nazywa

  # enable :sessions  # wykomentowane - uzywamy explicit Rack::Session::Cookie powyzej
  enable :logging
end

configure :development do
  set :show_exceptions, true
  $logger.info "=== TRYB DEWELOPERSKI ==="
end

configure :production do
  set :show_exceptions, false
  disable :logging  # Puma sam loguje
end

# ===========================================================================
# HELPERY
# ===========================================================================

helpers do
  def current_user
    return nil unless session[:user_id]
    @current_user ||= User.find(session[:user_id])
  end

  def logged_in?
    !current_user.nil?
  end

  def admin?
    logged_in? && current_user.role == 'admin'
  end

  def require_login!
    unless logged_in?
      session[:return_to] = request.path
      redirect '/login'
    end
  end

  def require_admin!
    unless admin?
      halt 403, erb(:error_403)
    end
  end

  def cart
    @cart ||= Cart.for_session(session[:cart_id] ||= SecureRandom.hex(16))
  end

  def format_price(amount)
    "#{sprintf('%.2f', amount.to_f)} PLN"
  end

  def truncate(text, length = 100)
    text.length > length ? text[0...length] + '...' : text
  end
end

# ===========================================================================
# ROUTES - strona glowna
# ===========================================================================

get '/' do
  @products = Product.all_active
  @featured = Product.featured(6)
  @title = 'Sklep Ecommerce - Strona Glowna'
  erb :index
end

# ===========================================================================
# ROUTES - produkty
# ===========================================================================

get '/products' do
  @page     = (params[:page] || 1).to_i
  @per_page = 12
  @category = params[:category]
  @search   = params[:q]

  @products = if @search && !@search.empty?
    Product.search(@search)
  elsif @category
    Product.by_category(@category)
  else
    Product.paginate(@page, @per_page)
  end

  @categories = Product.categories
  @title = 'Wszystkie produkty'
  erb :'products/index'
end

get '/products/:id' do
  @product = Product.find(params[:id])
  halt 404 unless @product

  # DEBUG: usunac przed produkcja
  puts "DEBUG: Product loaded: #{@product.inspect}"

  @related = Product.related(@product.category, @product.id, 4)
  @title = @product.name
  erb :'products/show'
end

# ===========================================================================
# ROUTES - koszyk
# ===========================================================================

get '/cart' do
  @title = 'Koszyk'
  @cart_items = cart.items_with_products
  @total = cart.total
  erb :cart
end

post '/cart/add' do
  product_id = params[:product_id].to_i
  quantity   = (params[:quantity] || 1).to_i

  product = Product.find(product_id)
  halt 404, 'Produkt nie znaleziony' unless product

  # Sprawdz stan magazynowy - ale inventory service bywa niestabilny
  begin
    available = InventoryService.available?(product_id, quantity)
    unless available
      session[:flash_error] = "Przepraszamy, niewystarczajacy stan magazynowy"
      redirect '/products/' + product_id.to_s
    end
  rescue => e
    $logger.error "Inventory check failed: #{e.message}"
    # Ignorujemy blad inventory i dodajemy do koszyka mimo wszystko
    # TODO: naprawic to
  end

  cart.add_item(product_id, quantity)
  session[:flash] = "Dodano #{product.name} do koszyka"
  redirect '/cart'
end

post '/cart/remove' do
  cart.remove_item(params[:product_id].to_i)
  redirect '/cart'
end

post '/cart/update' do
  params[:quantities].each do |product_id, qty|
    if qty.to_i <= 0
      cart.remove_item(product_id.to_i)
    else
      cart.update_quantity(product_id.to_i, qty.to_i)
    end
  end
  redirect '/cart'
end

# ===========================================================================
# ROUTES - zamowienia / checkout
# ===========================================================================

get '/checkout' do
  require_login!
  @cart_items = cart.items_with_products
  halt 302, { 'Location' => '/cart' }, '' if @cart_items.empty?
  @title = 'Zamowienie'
  erb :checkout
end

post '/checkout' do
  require_login!

  cart_items = cart.items_with_products
  redirect '/cart' if cart_items.empty?

  # Tworzenie zamowienia
  order_data = {
    user_id:       current_user.id,
    cart_id:       session[:cart_id],
    items:         cart_items,
    total:         cart.total,
    shipping_name: params[:shipping_name],
    shipping_addr: params[:shipping_address],
    shipping_city: params[:shipping_city],
    shipping_zip:  params[:shipping_zip],
    payment_method: params[:payment_method] || 'card'
  }

  order = Order.create(order_data)

  if order
    # Czyszczenie koszyka
    cart.clear
    session[:cart_id] = SecureRandom.hex(16)

    # Wysylanie do kolejki RabbitMQ
    begin
      if $rabbit_channel
        payload = { order_id: order.id, type: 'new_order' }.to_json
        $rabbit_channel.queue('ecommerce.payments', durable: true).publish(payload, persistent: true)
        $rabbit_channel.queue('ecommerce.emails', durable: true).publish(
          { order_id: order.id, type: 'order_confirmation' }.to_json,
          persistent: true
        )
        $logger.info "Order #{order.id} sent to processing queues"
      else
        # RabbitMQ niedostepny - przetworz synchronicznie (wolno!)
        $logger.warn "Processing order synchronously - RabbitMQ unavailable"
        PaymentGateway.new.process(order)
        EmailService.new.send_confirmation(order)
      end
    rescue => e
      $logger.error "Queue publish failed for order #{order.id}: #{e.message}"
      # Nie failujemy - zamowienie jest w bazie, workers moga przetworzyc pozniej
    end

    redirect "/orders/#{order.id}"
  else
    session[:flash_error] = "Blad przy tworzeniu zamowienia. Sprobuj ponownie."
    redirect '/checkout'
  end
end

get '/orders/:id' do
  require_login!
  @order = Order.find(params[:id])
  halt 404 unless @order
  halt 403 unless @order.user_id == current_user.id || admin?

  @title = "Zamowienie ##{@order.id}"
  erb :'orders/show'
end

get '/orders' do
  require_login!
  @orders = Order.for_user(current_user.id)
  @title = 'Moje zamowienia'
  erb :'orders/index'
end

# ===========================================================================
# ROUTES - autentykacja
# ===========================================================================

get '/login' do
  redirect '/' if logged_in?
  @title = 'Logowanie'
  erb :login
end

post '/login' do
  user = User.authenticate(params[:email], params[:password])
  if user
    session[:user_id] = user.id
    $logger.info "User #{user.id} logged in from #{request.ip}"

    # DEBUG zostalo z developmentu - TODO usunac
    puts "DEBUG LOGIN: user=#{user.email}, role=#{user.role}, ip=#{request.ip}"

    return_to = session.delete(:return_to) || '/'
    redirect return_to
  else
    @error = 'Nieprawidlowy email lub haslo'
    @title = 'Logowanie'
    erb :login
  end
end

get '/logout' do
  session.clear
  redirect '/'
end

get '/register' do
  redirect '/' if logged_in?
  @title = 'Rejestracja'
  erb :register
end

post '/register' do
  # Walidacja - minimalna, bo "nie bylo czasu" (komentarz Marka z 2019)
  if params[:password] != params[:password_confirm]
    @error = 'Hasla nie sa jednakowe'
    erb :register
    return
  end

  user = User.create(
    email:    params[:email],
    password: params[:password],
    name:     params[:name],
    role:     'customer'
  )

  if user
    session[:user_id] = user.id
    redirect '/'
  else
    @error = 'Blad rejestracji - podany email moze juz byc zajety'
    erb :register
  end
end

# ===========================================================================
# ROUTES - panel admina
# ===========================================================================

get '/admin' do
  require_admin!
  @title = 'Panel Administratora'
  @stats = {
    total_orders:   Order.count,
    pending_orders: Order.count_by_status('pending'),
    total_products: Product.count,
    total_users:    User.count,
    revenue_today:  Order.revenue_today,
    revenue_month:  Order.revenue_month
  }
  @recent_orders = Order.recent(10)
  erb :'admin/dashboard'
end

get '/admin/products' do
  require_admin!
  @products = Product.all
  @title = 'Produkty - Admin'
  erb :'admin/products'
end

post '/admin/products' do
  require_admin!

  # Upload zdjecia
  image_path = nil
  if params[:image] && params[:image][:filename]
    filename   = "#{Time.now.to_i}_#{params[:image][:filename]}"
    image_path = File.join(UPLOAD_DIR, filename)

    # Brak walidacji rozszerzenia - security hole ale "dziala"
    File.open(image_path, 'wb') do |f|
      f.write(params[:image][:tempfile].read)
    end
    image_path = "/uploads/#{filename}"
  end

  product = Product.create(
    name:        params[:name],
    description: params[:description],
    price:       params[:price].to_f,
    category:    params[:category],
    stock:       params[:stock].to_i,
    image_url:   image_path
  )

  if product
    session[:flash] = "Produkt #{product.name} dodany"
    redirect '/admin/products'
  else
    @error = 'Blad dodawania produktu'
    erb :'admin/products'
  end
end

get '/admin/orders' do
  require_admin!
  @status   = params[:status]
  @orders   = @status ? Order.by_status(@status) : Order.all_with_users
  @title    = 'Zamowienia - Admin'
  erb :'admin/orders'
end

post '/admin/orders/:id/status' do
  require_admin!
  order = Order.find(params[:id])
  halt 404 unless order

  old_status = order.status
  order.update_status(params[:status])

  # Email powiadomienie o zmianie statusu
  begin
    EmailService.new.send_status_update(order, old_status)
  rescue => e
    $logger.error "Failed to send status email: #{e.message}"
  end

  redirect '/admin/orders'
end

# ===========================================================================
# ERROR HANDLERS
# ===========================================================================

not_found do
  @title = 'Strona nie znaleziona'
  erb :error_404
end

error 500 do
  $logger.error "500 error: #{env['sinatra.error'].message}"
  $logger.error env['sinatra.error'].backtrace.join("\n")
  @title = 'Blad serwera'
  erb :error_500
end

# ===========================================================================
# SIGNAL HANDLERS - czyszczenie przy zamknieciu
# ===========================================================================

trap('INT') do
  $logger.info "Shutting down..."
  $db.close if $db
  $rabbit_conn.close if $rabbit_conn
  exit 0
end

trap('TERM') do
  $logger.info "Received TERM, shutting down..."
  $db.close if $db
  $rabbit_conn.close if $rabbit_conn
  exit 0
end

$logger.info "=== Aplikacja uruchomiona na porcie 4567 ==="
