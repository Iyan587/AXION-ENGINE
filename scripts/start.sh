#!/usr/bin/env bash
cd /opt/server
PIDS=()
cleanup() { kill "${PIDS[@]}" 2>/dev/null; wait; }
trap cleanup EXIT
trap exit INT TERM

mysql/bin/mysqld --defaults-file=/opt/server/my.cnf & PIDS+=($!)
php/sbin/php-fpm -F -R -y /opt/server/php/etc/php-fpm.conf -c /opt/server/php/etc/php.ini & PIDS+=($!)
apache/bin/httpd -f /opt/server/apache/conf/server.conf -DFOREGROUND & PIDS+=($!)

echo "phpMyAdmin : http://127.0.0.1:8081  (user: root, password kosong)"
echo "Web kamu   : http://127.0.0.1:8000  (folder /opt/server/www)"
echo "Ctrl+C untuk berhenti. Log: /opt/server/*.log"
wait
