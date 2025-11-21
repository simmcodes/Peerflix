#!/bin/bash
set -e

# Check if arguments are provided
if [ "$#" -lt 1 ]; then
    echo "Usage: $0 <public_ip> [admin_email]"
    exit 1
fi

PUBLIC_IP=$1
ADMIN_EMAIL=${2:-"admin@example.com"}
PEERTUBE_DIR="/home/ubuntu/peertube"

echo "Starting PeerTube deployment with IP: $PUBLIC_IP and admin email: $ADMIN_EMAIL"

# Update system packages
echo "Updating system packages..."
apt update
apt upgrade -y

# Install required packages
echo "Installing required packages..."
apt install -y apt-transport-https ca-certificates curl software-properties-common git

# Install Docker
echo "Installing Docker..."
curl -fsSL https://download.docker.com/linux/ubuntu/gpg | apt-key add -
add-apt-repository "deb [arch=amd64] https://download.docker.com/linux/ubuntu $(lsb_release -cs) stable"
apt update
apt install -y docker-ce docker-ce-cli containerd.io

# Install Docker Compose
echo "Installing Docker Compose..."
curl -L "https://github.com/docker/compose/releases/download/v2.18.1/docker-compose-$(uname -s)-$(uname -m)" -o /usr/local/bin/docker-compose
chmod +x /usr/local/bin/docker-compose
ln -sf /usr/local/bin/docker-compose /usr/local/bin/docker

# Set up PeerTube directory
echo "Creating PeerTube directory..."
mkdir -p $PEERTUBE_DIR
cd $PEERTUBE_DIR

# Get Docker Compose file
echo "Downloading Docker Compose file..."
curl -o docker-compose.yml https://raw.githubusercontent.com/chocobozzz/PeerTube/master/support/docker/production/docker-compose.yml

# Get environment file
echo "Downloading environment file..."
curl -o .env https://raw.githubusercontent.com/Chocobozzz/PeerTube/master/support/docker/production/.env

# Generate a random password for PostgreSQL
POSTGRES_PASSWORD=$(openssl rand -hex 16)

# Generate a random secret for PeerTube
PEERTUBE_SECRET=$(openssl rand -hex 32)

# Configure environment file
echo "Configuring environment file..."
sed -i "s/<MY POSTGRES USERNAME>/peertube/g" .env
sed -i "s/<MY POSTGRES PASSWORD>/$POSTGRES_PASSWORD/g" .env
sed -i "s/<MY DOMAIN>/$PUBLIC_IP/g" .env
sed -i "s/<MY EMAIL ADDRESS>/$ADMIN_EMAIL/g" .env
sed -i "s/<MY PEERTUBE SECRET>/$PEERTUBE_SECRET/g" .env
sed -i "s/PEERTUBE_WEBSERVER_HTTPS=true/PEERTUBE_WEBSERVER_HTTPS=false/g" .env

# Create Nginx directory
echo "Setting up Nginx configuration..."
mkdir -p $PEERTUBE_DIR/docker-volume/nginx $PEERTUBE_DIR/docker-volume/nginx-logs
curl -o $PEERTUBE_DIR/docker-volume/nginx/peertube https://raw.githubusercontent.com/Chocobozzz/PeerTube/master/support/nginx/peertube

# Create custom Nginx configuration for HTTP only
cat > $PEERTUBE_DIR/docker-volume/nginx/peertube << 'EOF'
# HTTP Server configuration
server {
  listen 80;
  listen [::]:80;
  server_name _;

  access_log /var/log/nginx/peertube.access.log; 
  error_log /var/log/nginx/peertube.error.log;

  location / {
    proxy_pass http://peertube:9000;
    proxy_set_header X-Real-IP $remote_addr;
    proxy_set_header Host $host;
    proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for;

    client_max_body_size 100M;
  }

  # Bypass PeerTube for performance reasons
  location ~ ^/client/(.*\.(js|css|woff2|otf|ttf|woff|eot))$ {
    add_header Cache-Control "public, max-age=31536000, immutable";
    try_files /storage/client-overrides/$1 /client/$1 @peertube;
  }

  # Bypass PeerTube for performance reasons
  location ~ ^/static/(thumbnails|avatars)/ {
    if ($request_method = 'OPTIONS') {
      add_header 'Access-Control-Allow-Origin' '*';
      add_header 'Access-Control-Allow-Methods' 'GET, OPTIONS';
      add_header 'Access-Control-Allow-Headers' 'Range,DNT,X-CustomHeader,Keep-Alive,User-Agent,X-Requested-With,If-Modified-Since,Cache-Control,Content-Type';
      add_header 'Access-Control-Max-Age' 1728000;
      add_header 'Content-Type' 'text/plain charset=UTF-8';
      add_header 'Content-Length' 0;
      return 204;
    }

    add_header 'Access-Control-Allow-Origin' '*';
    add_header 'Access-Control-Allow-Methods' 'GET, OPTIONS';
    add_header 'Access-Control-Allow-Headers' 'Range,DNT,X-CustomHeader,Keep-Alive,User-Agent,X-Requested-With,If-Modified-Since,Cache-Control,Content-Type';
    add_header Cache-Control "public, max-age=7200";

    try_files $uri @peertube;
  }

  location @peertube {
    proxy_pass http://peertube:9000;
    proxy_set_header X-Real-IP $remote_addr;
    proxy_set_header Host $host;
    proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for;

    client_max_body_size 100M;
  }
}
EOF

# Modify docker-compose.yml to remove HTTPS and certbot
echo "Modifying docker-compose.yml..."
sed -i 's/- "443:443"/#- "443:443"/g' docker-compose.yml

# Comment out the certbot section in docker-compose.yml
sed -i '/certbot:/,/webserver/{s/^/#/}' docker-compose.yml

# Comment out certbot volumes references
sed -i 's/- certbot-www:\/var\/www\/certbot/#- certbot-www:\/var\/www\/certbot/g' docker-compose.yml
sed -i 's/- \.\/docker-volume\/certbot\/conf:\/etc\/letsencrypt/#- \.\/docker-volume\/certbot\/conf:\/etc\/letsencrypt/g' docker-compose.yml

# Comment out the certbot-www volume
sed -i 's/certbot-www:/#certbot-www:/g' docker-compose.yml

# Create required directories
echo "Creating required directories..."
mkdir -p $PEERTUBE_DIR/docker-volume/data
mkdir -p $PEERTUBE_DIR/docker-volume/config
mkdir -p $PEERTUBE_DIR/docker-volume/db
mkdir -p $PEERTUBE_DIR/docker-volume/redis
mkdir -p $PEERTUBE_DIR/docker-volume/opendkim/keys

# Create custom configuration to change title to "Peerflix"
echo "Customizing PeerTube title to 'Peerflix'..."
mkdir -p $PEERTUBE_DIR/docker-volume/config
cat > $PEERTUBE_DIR/docker-volume/config/production.yaml << EOF
instance:
  name: 'Peerflix'
EOF


# Set proper permissions
echo "Setting permissions..."
chown -R ubuntu:ubuntu $PEERTUBE_DIR

# Start containers
echo "Starting PeerTube containers..."
cd $PEERTUBE_DIR
docker compose up -d postgres redis
sleep 10
docker compose up -d postfix
sleep 5
docker compose up -d peertube
sleep 10
docker compose up -d webserver

# Print admin credentials
echo "Waiting for PeerTube to initialize..."
sleep 30
echo "PeerTube deployment completed with custom title 'Peerflix'!"
echo "You can access Peerflix at: http://$PUBLIC_IP"
echo "Admin username is 'root'"
echo "To get the admin password, run: docker compose logs peertube | grep -A1 root"
echo "Or set a new password with: docker compose exec -u peertube peertube npm run reset-password -- -u root"