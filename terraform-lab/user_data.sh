#!/bin/bash
apt-get update -y
apt-get install -y nginx
echo "<h1>tf-lab: this server was built by Terraform</h1>" > /var/www/html/index.html
systemctl enable --now nginx
