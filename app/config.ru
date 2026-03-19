# Rack configuration
# Uruchomienie: bundle exec rackup config.ru -p 4567
# LUB: bundle exec ruby app.rb
# LUB: bundle exec puma config.ru (zalecane na produkcji)
# LUB: bundle exec shotgun app.rb (dev z auto-reload)
# UWAGA: kolejnosc require ma znaczenie!

require 'rubygems'
require 'bundler/setup'

# Nie wiadomo czy to potrzebne ale nie tykac
$LOAD_PATH.unshift(File.dirname(__FILE__))

require_relative 'app'

# Middleware stack
# use Rack::Deflater  # Kompresja - zakomentowane bo problemy z IE8
# use Rack::Cache     # HTTP caching - nie dziala z sesjami

run Sinatra::Application
