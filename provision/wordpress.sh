#!/bin/bash
set -e

ENV_FILE="/vagrant/.env"
[ ! -f "$ENV_FILE" ] && ENV_FILE="/vagrant/.env.example"
set -a
source "$ENV_FILE"
set +a

WP_DIR="/var/www/wordpress"

if [ ! -f /usr/local/bin/wp ]; then
    curl -sO https://raw.githubusercontent.com/wp-cli/builds/gh-pages/phar/wp-cli.phar
    chmod +x wp-cli.phar
    mv wp-cli.phar /usr/local/bin/wp
fi

mkdir -p "$WP_DIR"
chown -R www-data:www-data "$WP_DIR"

sudo -u www-data wp core download --path="$WP_DIR" --force

sudo -u www-data wp config create \
    --path="$WP_DIR" \
    --dbname="$DB_NAME" \
    --dbuser="$DB_USER" \
    --dbpass="$DB_PASS" \
    --dbhost="127.0.0.1" \
    --force

sudo -u www-data wp core install \
    --path="$WP_DIR" \
    --url="$WP_URL" \
    --title="$WP_TITLE" \
    --admin_user="$WP_ADMIN_USER" \
    --admin_password="$WP_ADMIN_PASS" \
    --admin_email="$WP_ADMIN_EMAIL" \
    --skip-email

sudo -u www-data wp language core install es_ES --activate --path="$WP_DIR"
sudo -u www-data wp option update timezone_string "Europe/Madrid" --path="$WP_DIR"
sudo -u www-data wp rewrite structure '/%postname%/' --path="$WP_DIR"
sudo -u www-data wp rewrite flush --path="$WP_DIR"

sudo -u www-data wp theme install astra --activate --path="$WP_DIR"
sudo -u www-data wp plugin install limit-login-attempts-reloaded wordpress-seo --activate --path="$WP_DIR"

sudo -u www-data wp user create "$WP_EDITOR_USER" "$WP_EDITOR_EMAIL" \
    --role=editor --user_pass="$WP_EDITOR_PASS" --path="$WP_DIR" || true

sudo -u www-data wp user create "$WP_AUTHOR_USER" "$WP_AUTHOR_EMAIL" \
    --role=author --user_pass="$WP_AUTHOR_PASS" --path="$WP_DIR" || true

sudo -u www-data wp user create "$WP_CONTRIB_USER" "$WP_CONTRIB_EMAIL" \
    --role=contributor --user_pass="$WP_CONTRIB_PASS" --path="$WP_DIR" || true

if [ "$(sudo -u www-data wp post list --post_type=page --format=count --path="$WP_DIR")" -lt 2 ]; then
    sudo -u www-data wp post create --post_type=page --post_status=publish \
        --post_title="Sobre el Proyecto" \
        --post_content="Página corporativa desplegada automáticamente con Vagrant y WP-CLI." \
        --path="$WP_DIR"
fi

if [ "$(sudo -u www-data wp post list --post_type=post --format=count --path="$WP_DIR")" -lt 3 ]; then
    sudo -u www-data wp post create --post_type=post --post_status=publish \
        --post_title="Bienvenida al sitio" \
        --post_content="Primera entrada publicada automáticamente durante el aprovisionamiento." \
        --path="$WP_DIR"

    sudo -u www-data wp post create --post_type=post --post_status=publish \
        --post_title="Arquitectura LEMP Segura" \
        --post_content="Este entorno funciona sobre Debian 12, Nginx con HTTP/2, PHP-FPM y MariaDB." \
        --path="$WP_DIR"
fi

chown -R www-data:www-data "$WP_DIR"
find "$WP_DIR" -type d -exec chmod 755 {} \;
find "$WP_DIR" -type f -exec chmod 644 {} \;
chmod 640 "$WP_DIR/wp-config.php"