#!/bin/sh
# OpenSpeedTest server for LinkWRT / OpenWrt (apk). Usage: openspeedtest.sh install|remove|status
PORT=8888
DIR=/www2
CONF=/etc/nginx/openspeedtest.conf
INIT=/etc/init.d/openspeedtest
URL=https://github.com/openspeedtest/Speed-Test/archive/refs/heads/main.zip

die() { echo "ERROR: $*" >&2; exit 1; }

install() {
	had_nginx=0; command -v nginx >/dev/null && had_nginx=1
	apk update || die "apk update failed"
	[ $had_nginx = 1 ] || apk add nginx-ssl || die "could not install nginx"
	# A new nginx must not compete with the router's own web server (uhttpd)
	[ $had_nginx = 1 ] || { /etc/init.d/nginx stop; /etc/init.d/nginx disable; }

	free=$(df -Pk /overlay | awk 'NR==2 {print $4}')
	[ "${free:-0}" -ge 102400 ] || die "less than 100 MB free on /overlay"

	mkdir -p $DIR
	curl -fsSL -o /tmp/ost.zip $URL || die "download failed"
	rm -rf $DIR/Speed-Test-main
	unzip -q -o /tmp/ost.zip -d $DIR || die "unzip failed"
	rm -f /tmp/ost.zip
	# nginx runs as "nobody", so it must be able to read the files
	chmod 755 $DIR
	chmod -R a+rX $DIR/Speed-Test-main
	[ -f $DIR/Speed-Test-main/index.html ] || die "index.html is missing after unzip"

	cat > $CONF <<CONF
user nobody nogroup;
worker_processes auto;
pid /var/run/openspeedtest.pid;
error_log /dev/null;
events { worker_connections 2048; multi_accept on; }
http {
	include /etc/nginx/mime.types;
	default_type application/octet-stream;
	server {
		listen $PORT;
		root $DIR/Speed-Test-main;
		index index.html;
		access_log off;
		server_tokens off;
		sendfile on;
		tcp_nodelay on;
		client_max_body_size 10000M;
		error_page 405 =200 \$uri;
		add_header Cache-Control "no-store, no-cache, max-age=0, no-transform";
	}
}
CONF

	cat > $INIT <<INITEOF
#!/bin/sh /etc/rc.common
USE_PROCD=1
START=81
start_service() {
	mkdir -p /var/lib/nginx /var/log/nginx
	procd_open_instance
	procd_set_param command /usr/sbin/nginx -c $CONF -g 'daemon off;'
	procd_set_param respawn
	procd_close_instance
}
INITEOF
	chmod +x $INIT
	$INIT enable
	$INIT restart
	sleep 2
	netstat -ltn | grep -q ":$PORT " || die "nginx did not start (run: nginx -t -c $CONF)"
	echo "OK: http://$(uci -q get network.lan.ipaddr | cut -d/ -f1):$PORT"
}

remove() {
	[ -x $INIT ] && { $INIT stop; $INIT disable; }
	rm -rf $INIT $CONF $DIR/Speed-Test-main
	echo "Removed. nginx is still installed (apk del nginx-ssl to remove it)."
}

case "$1" in
	install) install ;;
	remove) remove ;;
	status) netstat -ltn | grep -q ":$PORT " && echo running || echo stopped ;;
	*) echo "Usage: $0 install|remove|status"; exit 1 ;;
esac
