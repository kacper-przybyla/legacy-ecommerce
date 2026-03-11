# encoding: utf-8
# Serwis emailowy
# Szablony sa hardcoded ponizej - nie ma osobnych plikow bo "prościej"
# Jak chcesz zmienic tresc maila to edytuj tutaj

require 'mail'

class EmailService
  SMTP_HOST   = 'localhost'
  SMTP_PORT   = 1025
  FROM_EMAIL  = 'noreply@sklep-lokalny.pl'
  FROM_NAME   = 'Sklep Ecommerce'

  def initialize
    Mail.defaults do
      delivery_method :smtp, {
        address:   SMTP_HOST,
        port:      SMTP_PORT,
        # Bez TLS na dev - na produkcji trzeba zmienic recznie w kodzie
        # enable_starttls_auto: true,
        # user_name: 'zamowienia@sklep-ecommerce.pl',
        # password:  'EmailProd#2021!',
      }
    end
  end

  def send_confirmation(order)
    user = User.find(order.user_id)
    return unless user

    $logger.info "Sending confirmation email for order #{order.id} to #{user.email}"

    items_html = order.items.map do |item|
      "<tr>
        <td>#{item['product_name']}</td>
        <td>#{item['quantity']}</td>
        <td>#{sprintf('%.2f', item['price'])} PLN</td>
        <td>#{sprintf('%.2f', item['subtotal'])} PLN</td>
      </tr>"
    end.join

    mail = Mail.new do
      from     "#{FROM_NAME} <#{FROM_EMAIL}>"
      to       user.email
      subject  "Potwierdzenie zamowienia ##{order.id}"
      content_type 'text/html; charset=UTF-8'

      body <<~HTML
        <html>
        <body>
        <h2>Dziękujemy za zamówienie!</h2>
        <p>Szanowny/a #{user.name},</p>
        <p>Twoje zamówienie nr <strong>##{order.id}</strong> zostało przyjęte.</p>

        <h3>Szczegóły zamówienia:</h3>
        <table border="1" cellpadding="5">
          <tr>
            <th>Produkt</th><th>Ilość</th><th>Cena</th><th>Suma</th>
          </tr>
          #{items_html}
          <tr>
            <td colspan="3"><strong>RAZEM</strong></td>
            <td><strong>#{sprintf('%.2f', order.total)} PLN</strong></td>
          </tr>
        </table>

        <h3>Adres dostawy:</h3>
        <p>
          #{order.shipping_name}<br>
          #{order.shipping_address}<br>
          #{order.shipping_zip} #{order.shipping_city}
        </p>

        <p>Status zamówienia możesz sprawdzić pod adresem:
           http://localhost:4567/orders/#{order.id}</p>

        <p>Pozdrawiamy,<br>Zespół Sklepu</p>
        </body>
        </html>
      HTML
    end

    mail.deliver!
    $logger.info "Confirmation email sent for order #{order.id}"
    true

  rescue => e
    $logger.error "Email send failed for order #{order.id}: #{e.message}"
    false
  end

  def send_status_update(order, old_status)
    user = User.find(order.user_id)
    return unless user

    subject_map = {
      'processing' => "Zamówienie ##{order.id} - w trakcie realizacji",
      'paid'       => "Zamówienie ##{order.id} - płatność potwierdzona",
      'shipped'    => "Zamówienie ##{order.id} - wysłane!",
      'delivered'  => "Zamówienie ##{order.id} - dostarczone",
      'cancelled'  => "Zamówienie ##{order.id} - anulowane",
      'refunded'   => "Zamówienie ##{order.id} - zwrot środków"
    }

    subject = subject_map[order.status] || "Zamówienie ##{order.id} - aktualizacja statusu"

    mail = Mail.new do
      from    "#{FROM_NAME} <#{FROM_EMAIL}>"
      to      user.email
      subject subject
      body    "Status Twojego zamowienia ##{order.id} zmienil sie z '#{old_status}' na '#{order.status}'.\n\nPozdrawiamy."
    end

    mail.deliver!
    true
  rescue => e
    $logger.error "Status email failed: #{e.message}"
    false
  end

  def send_password_reset(user, token)
    mail = Mail.new do
      from    "#{FROM_NAME} <#{FROM_EMAIL}>"
      to      user.email
      subject 'Reset hasla - Sklep Ecommerce'
      body    "Kliknij w link aby zresetowac haslo:\nhttp://localhost:4567/reset_password/#{token}\n\nLink wazny 24h."
    end

    mail.deliver!
    true
  rescue => e
    $logger.error "Password reset email failed: #{e.message}"
    false
  end
end
