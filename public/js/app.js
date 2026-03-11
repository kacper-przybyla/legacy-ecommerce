// Glowny skrypt JS
// jQuery required (ladowany w layout.erb)
// TODO: przepisac na vanilla JS "kiedys"

$(document).ready(function() {

    // Auto-dismiss flash messages
    setTimeout(function() {
        $('.alert').fadeOut('slow');
    }, 5000);

    // Potwierdzenie przy usuwaniu
    $('[data-confirm]').on('click', function(e) {
        var msg = $(this).data('confirm') || 'Czy na pewno?';
        if (!confirm(msg)) {
            e.preventDefault();
        }
    });

    // Quantity controls
    $('.quantity-input').on('change', function() {
        var val = parseInt($(this).val());
        var max = parseInt($(this).attr('max')) || 99;
        if (val < 1) $(this).val(1);
        if (val > max) $(this).val(max);
    });

    // Podgląd zdjęcia przed uploadem
    $('input[type=file]').on('change', function() {
        var file = this.files[0];
        if (file && file.type.startsWith('image/')) {
            var reader = new FileReader();
            reader.onload = function(e) {
                // Jesli jest element preview to aktualizuj
                var preview = $('#image-preview');
                if (preview.length) {
                    preview.attr('src', e.target.result).show();
                }
            };
            reader.readAsDataURL(file);
        }
    });

    // Admin: kolorowanie wierszy zamowien
    $('table tr').each(function() {
        var status = $(this).find('.label').text().trim();
        if (status === 'pending' || status === 'Oczekujące') {
            $(this).addClass('warning');
        }
    });

    // Debug mode indicator - dev only
    // console.log('App loaded. Version: 1.4.2 (2022-03-15)');
    // Tomek: zakomentowane zeby nie bylo w konsoli klienta

});

// Funkcja do AJAX cart update (nie uzywana, zostawiona "na wszelki wypadek")
function updateCartAjax(productId, quantity) {
    $.ajax({
        url: '/cart/update_ajax',  // Ten endpoint nie istnieje!
        method: 'POST',
        data: { product_id: productId, quantity: quantity },
        success: function(response) {
            console.log('Cart updated:', response);
        },
        error: function(xhr) {
            console.error('Cart update failed:', xhr.status);
        }
    });
}
