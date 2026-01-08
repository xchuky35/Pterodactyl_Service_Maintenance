# CHUKY PTERODACTYL PANEL BAKIM & OPTİMİZASYON SCRIPTİ

Bu script, Pterodactyl Panel kurulu sunucularda bakım, temizlik, servis stabilitesi ve performans optimizasyonu amacıyla hazırlanmıştır.
Tek menü üzerinden panelle ilgili en kritik işlemleri güvenli şekilde gerçekleştirir.

⚠️ Not: Script SADECE Panel içindir. wings veya node işlemleri içermez.

🎯 Amaç

Laravel önbellek ve log şişmelerini temizlemek

Panel servislerini güvenli şekilde resetlemek

Yanlış izinlerden kaynaklanan 500 / blank panel hatalarını düzeltmek

Queue (pteroq) ve Redis kaynaklı takılmaları gidermek

Paneli production ortamına uygun optimize etmek

📦 Kapsam Dahilindeki Servisler
Bileşen	Açıklama
Nginx	Web sunucusu
PHP-FPM	php8.1 / php8.2 / php8.3 otomatik algılanır
Pteroq	Pterodactyl Queue Worker
Redis	Otomatik algılama (varsa resetler)
Laravel Artisan	Cache / Optimize / Queue yönetimi
❌ Kapsam Dışı

Wings (Node)

Docker / Game server işlemleri

Database yedekleme

Otomatik panel update (isteğe bağlı eklenebilir)

🛠️ Özellikler
🧹 Log & Cache Temizleme

storage/logs/*.log temizliği

Laravel:

cache:clear

config:clear

route:clear

view:clear

event:clear

🔄 Servis Reset

PHP-FPM (aktif sürüm otomatik tespit)

Nginx

Redis (varsa)

Pteroq

Laravel Queue restart

🔑 İzin Onarma

Panel dizin sahipliği otomatik algılanır

storage ve bootstrap/cache için doğru yazma izinleri

.env güvenliği (640)

⚡ Optimize (Production)

config:cache

route:cache (uyumsuzluk olursa otomatik bypass)

view:cache

🩺 Health Check

nginx -t konfigürasyon testi

Servis durum kontrolü

Cron job hatırlatma

📋 Menü İçeriği
[1] Logları & Cache Temizle
[2] Panel Servis Reset
[3] Panel İzin Onar
[4] FULL PANEL BAKIM
[5] Optimize Et
[6] Health Check
[0] Çıkış

🚀 Kurulum
nano panel-bakim.sh


Scripti yapıştır ve kaydet.

chmod +x panel-bakim.sh

sudo ./panel-bakim.sh

⚠️ Gereksinimler

Ubuntu / Debian tabanlı sistem

Root erişimi

Pterodactyl Panel kurulu olmalı

PHP 8.1+ (8.2 / 8.3 destekli)

🧠 Güvenlik Önlemleri

Root kontrolü vardır

Yanlış dizinde rm çalışmaz

Servisler varsa restart edilir

Hata yakalama (trap) aktif

Yanlış artisan dizininde çalışmaz

🧩 Olası Sorunlar & Çözümler
Panel beyaz ekran / 500 hatası

→ [3] Panel İzin Onar
→ ardından [2] Servis Reset

Panel yavaş / takılıyor

→ [1] Log & Cache Temizle
→ [5] Optimize Et

Queue çalışmıyor

→ [2] Servis Reset
→ [6] Health Check

🔧 İleri Seviye (Opsiyonel)

İstenirse eklenebilir:

Panel update (git pull + migrate)

Queue failed jobs yönetimi

Otomatik cron doğrulama

Disk doluluk uyarıları

Log rotate entegrasyonu

👤 Geliştirici

Alp “Chuky” Tekbıçak
🌐 https://alpify.com.tr

📜 Lisans

Bu script kişisel ve ticari projelerde serbestçe kullanılabilir.
Satış veya dağıtım yapılacaksa geliştirici bilgisi korunmalıdır.

İstersen bir sonraki adımda:

install.sh + uninstall.sh

logrotate config

panel update modülü

cron auto-fix

hazırlayabilirim.
