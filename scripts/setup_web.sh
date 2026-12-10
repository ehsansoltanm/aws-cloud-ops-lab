#!/bin/bash
# Day 2 setup: install nginx and open the Linux firewall for SSH and HTTP.
# These are the commands I ran by hand on Day 2, collected in one script.
# Usage: ./setup_web.sh   (the user needs sudo rights)

set -e   # stop at the first command that fails

echo "== Install nginx =="
sudo apt update
sudo apt install -y nginx
systemctl status nginx --no-pager

echo "== Firewall (ufw) =="
sudo ufw allow OpenSSH        # allow SSH BEFORE enabling, or I lock myself out
sudo ufw allow 80/tcp         # HTTP for the website
sudo ufw --force enable       # --force = do not ask for confirmation
sudo ufw status verbose

echo "== Test from inside the server =="
curl -I http://localhost
