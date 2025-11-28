#!/bin/bash
# Update packages
yum update -y

# Install Apache HTTP Server
yum install -y httpd

# Enable and start Apache
systemctl enable httpd
systemctl start httpd

# Get instance ID from instance metadata
INSTANCE_ID=$(curl -s http://169.254.169.254/latest/meta-data/instance-id)

# Simple HTML page
cat <<EOF >/var/www/html/index.html
<!DOCTYPE html>
<html>
  <head>
    <title>TechCorp Web Server</title>
  </head>
  <body>
    <h1>Welcome to the TechCorp Web Application</h1>
    <p>This page is served by EC2 instance: <strong>${INSTANCE_ID}</strong></p>
  </body>
</html>
EOF
