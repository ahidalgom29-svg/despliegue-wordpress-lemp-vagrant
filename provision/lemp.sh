#!/bin/bash
set -e

ENV_FILE="/vagrant/.env"
[ ! -f "$ENV_FILE" ] && ENV_FILE="/vagrant/.env.example"
set -a
source "$ENV_FILE"
set +a

export DEBIAN_FRONTEND=noninteractive

apt-get update -y
apt-get install -y nginx mariadb-server php-fpm php-mysql php-curl php-gd \
    php-mbstring php-xml php-xmlrpc php-soap php-intl php-zip curl unzip

sed -i 's/^bind-address.*/bind-address = 127.0.0.1/' /etc/mysql/mariadb.conf.d/50-server.cnf

systemctl enable mariadb
systemctl restart mariadb

mysql -e "CREATE DATABASE IF NOT EXISTS ${DB_NAME} DEFAULT CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;"
mysql -e "CREATE USER IF NOT EXISTS '${DB_USER}'@'localhost' IDENTIFIED BY '${DB_PASS}';"
mysql -e "GRANT ALL PRIVILEGES ON ${DB_NAME}.* TO '${DB_USER}'@'localhost';"
mysql -e "FLUSH PRIVILEGES;"

PHP_VER=$(php -r "echo PHP_MAJOR_VERSION.'.'.PHP_MINOR_VERSION;")
PHP_INI="/etc/php/${PHP_VER}/fpm/php.ini"

sed -i 's/^upload_max_filesize.*/upload_max_filesize = 64M/' "$PHP_INI"
sed -i 's/^post_max_size.*/post_max_size = 64M/' "$PHP_INI"
sed -i 's/^memory_limit.*/memory_limit = 256M/' "$PHP_INI"

cat << 'EOF' > /etc/nginx/conf.d/uploads.conf
client_max_body_size 64M;
EOF

systemctl enable php${PHP_VER}-fpm
systemctl restart php${PHP_VER}-fpm
systemctl enable nginx
systemctl restart nginx