#!/usr/bin/env bash
# Jalankan sekali di dalam Ubuntu 24.04 (proot-distro)
set -euo pipefail
cd /opt/server
apt-get update
# Baris "diversion by <paket> from" (keluaran dpkg -S) diubah kembali menjadi nama paketnya
DEBIAN_FRONTEND=noninteractive apt-get install -y ca-certificates openssl \
  $(sed 's/^diversion by \([^ ]*\) .*$/\1/' deps/*.txt | sort -u)

mkdir -p php/etc www phpmyadmin/tmp
cat > php/etc/php.ini <<'INI'
memory_limit=256M
upload_max_filesize=64M
post_max_size=64M
max_execution_time=300
date.timezone=Asia/Jakarta
mysqli.default_socket=/tmp/mysql.sock
pdo_mysql.default_socket=/tmp/mysql.sock
INI

cat > my.cnf <<'CNF'
[mysqld]
basedir=/opt/server/mysql
datadir=/opt/server/data
socket=/tmp/mysql.sock
pid-file=/tmp/mysqld.pid
log-error=/opt/server/mysql.log
bind-address=127.0.0.1
port=3306
user=root
innodb_use_native_aio=0
innodb_buffer_pool_size=128M
performance_schema=OFF
max_connections=30
skip-log-bin
[client]
socket=/tmp/mysql.sock
CNF

[ -d data/mysql ] || mysql/bin/mysqld --defaults-file=/opt/server/my.cnf --initialize-insecure

# Login cookie butuh ekstensi sodium. Tanpa sodium: langsung masuk sebagai root (Apache hanya di 127.0.0.1)
if php/bin/php -n -r 'exit(function_exists("sodium_crypto_secretbox") ? 0 : 1);'; then AUTH=cookie; else AUTH=config; fi

[ -f phpmyadmin/config.inc.php ] || cat > phpmyadmin/config.inc.php <<PHP
<?php
\$cfg['blowfish_secret'] = '$(openssl rand -hex 16)';
\$cfg['Servers'][1]['auth_type'] = '$AUTH';
\$cfg['Servers'][1]['user'] = 'root';
\$cfg['Servers'][1]['password'] = '';
\$cfg['Servers'][1]['host'] = 'localhost';
\$cfg['Servers'][1]['AllowNoPassword'] = true;
PHP

cat > php/etc/php-fpm.conf <<'FPM'
[global]
error_log=/opt/server/php-fpm.log
[www]
user=root
group=root
listen=127.0.0.1:9000
pm=ondemand
pm.max_children=8
FPM

PMA=/opt/server/phpmyadmin
[ -f $PMA/public/index.php ] && PMA=$PMA/public
{
  echo 'ServerRoot /opt/server/apache'
  for m in mpm_event unixd authz_core mime dir log_config proxy proxy_fcgi rewrite; do
    [ -f apache/modules/mod_$m.so ] && echo "LoadModule ${m}_module modules/mod_$m.so"
  done
  cat <<CONF
Listen 127.0.0.1:8081
Listen 127.0.0.1:8000
ServerName localhost
User daemon
Group daemon
PidFile /tmp/httpd.pid
ErrorLog /opt/server/apache.log
Mutex file:/tmp default
AcceptFilter http none
TypesConfig conf/mime.types
DirectoryIndex index.php index.html
<FilesMatch "\.php\$">
  SetHandler "proxy:fcgi://127.0.0.1:9000"
</FilesMatch>
<Directory />
  Require all denied
</Directory>
<VirtualHost 127.0.0.1:8081>
  DocumentRoot $PMA
  <Directory $PMA>
    Require all granted
  </Directory>
</VirtualHost>
<VirtualHost 127.0.0.1:8000>
  DocumentRoot /opt/server/www
  <Directory /opt/server/www>
    AllowOverride All
    Require all granted
  </Directory>
</VirtualHost>
CONF
} > apache/conf/server.conf

[ -f www/index.php ] || echo '<?php phpinfo();' > www/index.php
echo "Selesai. Jalankan: bash /opt/server/start.sh"
