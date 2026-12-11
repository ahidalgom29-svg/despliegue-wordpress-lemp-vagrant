#!/bin/bash
set -e

ENV_FILE="/vagrant/.env"
[ ! -f "$ENV_FILE" ] && ENV_FILE="/vagrant/.env.example"
set -a
source "$ENV_FILE"
set +a

WP_DIR="/var/www/wordpress"
PHP_VER=$(php -r "echo PHP_MAJOR_VERSION.'.'.PHP_MINOR_VERSION;")
SSL_DIR="/etc/nginx/ssl"

mkdir -p "$SSL_DIR"

cat << 'EOF' > /tmp/openssl-san.cnf
[req]
default_bits       = 2048
prompt             = no
default_md         = sha256
distinguished_name = dn
req_extensions     = req_ext

[dn]
C  = ES
ST = Extremadura
L  = Merida
O  = ASIR
CN = localhost

[req_ext]
subjectAltName = @alt_names

[alt_names]
DNS.1 = localhost
IP.1  = 127.0.0.1
EOF

openssl req -x509 -nodes -days 365 -newkey rsa:2048 \
    -keyout "$SSL_DIR/wordpress.key" \
    -out "$SSL_DIR/wordpress.crt" \
    -config /tmp/openssl-san.cnf \
    -extensions req_ext

chmod 600 "$SSL_DIR/wordpress.key"
rm -f /tmp/openssl-san.cnf

rm -f /etc/nginx/sites-enabled/default

cat << EOF > /etc/nginx/sites-available/wordpress
server {
    listen 80;
    server_name localhost;
    return 301 https://\$host:8443\$request_uri;
}

server {
    listen 443 ssl http2;
    server_name localhost;

    root ${WP_DIR};
    index index.php index.html;

    ssl_certificate     ${SSL_DIR}/wordpress.crt;
    ssl_certificate_key ${SSL_DIR}/wordpress.key;
    ssl_protocols       TLSv1.2 TLSv1.3;
    ssl_ciphers         HIGH:!aNULL:!MD5;

    location / {
        try_files \$uri \$uri/ /index.php?\$args;
    }

    location ~ \.php\$ {
        include snippets/fastcgi-php.conf;
        fastcgi_pass unix:/run/php/php${PHP_VER}-fpm.sock;
        fastcgi_param HTTPS on;
    }

    location ~ /\.ht {
        deny all;
    }
}
EOF

ln -sf /etc/nginx/sites-available/wordpress /etc/nginx/sites-enabled/wordpress

sudo -u www-data wp option update home "$WP_URL" --path="$WP_DIR"
sudo -u www-data wp option update siteurl "$WP_URL" --path="$WP_DIR"
sudo -u www-data wp config set FORCE_SSL_ADMIN true --raw --path="$WP_DIR"

chmod 640 "$WP_DIR/wp-config.php"

nginx -t
systemctl restart nginx