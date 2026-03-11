source 'https://rubygems.org'

# Sinatra web framework - stara wersja, nie aktualizowac!
gem 'sinatra', '~> 2.0'
gem 'sinatra-contrib', '~> 2.0'

# Baza danych
gem 'pg', '~> 1.2'

# Cache / sesje
gem 'redis', '~> 4.0'
# rack-session ~> 0.3 wymaga rack >= 3.0 ale sinatra 2.x uzywa rack ~> 2.2 - konflikt!
# gem 'rack-session', '~> 0.3'

# RabbitMQ
gem 'bunny', '~> 2.19'

# Hasla
gem 'bcrypt', '~> 3.1'

# Serwer aplikacji
gem 'puma', '~> 5.0'

# Email
gem 'mail', '~> 2.7'

# HTTP klient do bramki platniczej
gem 'httparty', '~> 0.20'

# Parsowanie JSON
gem 'json', '~> 2.6'

# Logowanie
gem 'logger'

# Rack middleware
gem 'rack', '~> 2.2'

# TODO: upgrade to rack 3 someday

group :development do
  gem 'pry'
  gem 'pry-byebug'
  gem 'shotgun'  # Auto-reload (dziala tylko na linux)
  gem 'rack-test'
end

# UWAGA: nie usuwac tych gemow, produkcja sie wysypie
# gem 'nokogiri' # chyba nie uzywamy ale nie wiadomo
# gem 'rake' # moze byc potrzebne
gem 'rake'
