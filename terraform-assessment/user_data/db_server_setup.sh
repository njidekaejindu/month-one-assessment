#!/bin/bash
# Update packages
yum update -y

# Install PostgreSQL server (Amazon Linux 2)
yum install -y postgresql-server postgresql

# Initialize database
postgresql-setup initdb

# Enable and start PostgreSQL
systemctl enable postgresql
systemctl start postgresql

# Paths to config files
PG_CONF="/var/lib/pgsql/data/postgresql.conf"
PG_HBA="/var/lib/pgsql/data/pg_hba.conf"

# Listen on all interfaces (not just localhost)
sed -i "s/^#listen_addresses = 'localhost'/listen_addresses = '*'/g" "$PG_CONF"

# Allow connections from within the VPC (10.0.0.0/16)
echo "host    all             all             10.0.0.0/16           md5" >> "$PG_HBA"

# Restart PostgreSQL to apply changes
systemctl restart postgresql

# Configure database: set postgres password, create app DB and user
sudo -u postgres psql <<EOF
ALTER USER postgres WITH PASSWORD 'StrongPostgresPass123!';
CREATE DATABASE techcorp_app;
CREATE USER techcorp_user WITH PASSWORD 'StrongAppPass123!';
GRANT ALL PRIVILEGES ON DATABASE techcorp_app TO techcorp_user;
EOF
