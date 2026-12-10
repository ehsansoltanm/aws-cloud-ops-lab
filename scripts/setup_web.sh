#!/bin/bash
# Day 2 setup: install nginx and open the firewall for SSH and HTTP.
# I ran these commands by hand on Day 2; this script collects them so the setup can be repeated.
# Usage: ./setup_web.sh   (the user needs sudo rights)

set -e   # stop at the first command that fails

echo "== Install nginx =="
sudo apt update
sudo apt install -y nginx
sudo systemctl enable --now nginx

echo "== Firewall (ufw) =="
sudo ufw default deny incoming
sudo ufw default allow outgoing
sudo ufw allow OpenSSH        # allow SSH BEFORE enabling, or I lock myself out
sudo ufw allow 80/tcp         # HTTP for the website
sudo ufw --force enable       # --force = do not ask for confirmation
sudo ufw status verbose

echo "== Test from inside the server =="
curl -I http://localhost
