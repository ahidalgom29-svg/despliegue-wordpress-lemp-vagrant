#!/bin/bash
set -e

WP_DIR="/var/www/wordpress"

sudo -u www-data wp config set DISALLOW_FILE_EDIT true --raw --path="$WP_DIR"
chmod 640 "$WP_DIR/wp-config.php"

sed -i 's/# server_tokens off;/server_tokens off;/' /etc/nginx/nginx.conf

THEME_FUNC="$WP_DIR/wp-content/themes/astra/functions.php"
if ! grep -q "quitar_version_recursos" "$THEME_FUNC"; then
    cat << 'EOF' >> "$THEME_FUNC"

remove_action('wp_head', 'wp_generator');
add_filter('the_generator', '__return_empty_string');

function quitar_version_recursos($src) {
    if (strpos($src, 'ver=')) {
        $src = remove_query_arg('ver', $src);
    }
    return $src;
}
add_filter('style_loader_src', 'quitar_version_recursos', 9999);
add_filter('script_loader_src', 'quitar_version_recursos', 9999);

add_filter('rest_endpoints', function ($endpoints) {
    if (isset($endpoints['/wp/v2/users'])) {
        unset($endpoints['/wp/v2/users']);
    }
    if (isset($endpoints['/wp/v2/users/(?P<id>[\d]+)'])) {
        unset($endpoints['/wp/v2/users/(?P<id>[\d]+)']);
    }
    return $endpoints;
});
EOF
fi

rm -f "$WP_DIR/readme.html"
rm -f "$WP_DIR/license.txt"
rm -f "$WP_DIR/wp-config-sample.php"

cat << 'EOF' > /etc/nginx/conf.d/security-hardening.conf
add_header X-Frame-Options "SAMEORIGIN" always;
add_header X-Content-Type-Options "nosniff" always;
EOF

if ! grep -q "xmlrpc.php" /etc/nginx/sites-available/wordpress; then
    sed -i '/location ~ \\.ht/i \    location = /xmlrpc.php {\n        deny all;\n    }\n' /etc/nginx/sites-available/wordpress
fi

nginx -t
systemctl restart nginx