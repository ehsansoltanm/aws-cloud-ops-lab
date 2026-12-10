# Day 2 — Networking & security: security groups, nginx, ports, DNS, firewall

**Goal:** run a web server on the EC2 instance, make it reachable from the internet,
and understand **who can reach what** — and why.

**Server:** `lab-server` — EC2 t3.micro, Ubuntu 24.04, eu-north-1 (Stockholm)

Script: [`scripts/setup_web.sh`](../scripts/setup_web.sh)

## 1. Client and server

- **Client:** my laptop. PowerShell + the `ssh` program. Prompt: `PS C:\Users\...>`
- **Server:** `lab-server` in Stockholm. Prompt: `ubuntu@ip-172-31-34-55:~$`
- After `ssh -i lab-key.pem ubuntu@<PUBLIC_IP>`, every command I type runs **on the server**.
  PowerShell is only the remote control.
- `ip-172-31-34-55` is the **private** IP inside the AWS network (not reachable from the internet).
  The **public** IP changes every time the instance is stopped and started (no Elastic IP).

## 2. Security group = AWS firewall in front of the instance

![Security group inbound rules](security-group-rules.png)

| Type | Port | Source | Why |
|---|---|---|---|
| SSH | 22 | My IP (`x.x.x.x/32`) | SSH = full control of the server → only my address |
| HTTP | 80 | `0.0.0.0/0` | The website is for everyone |

- `/32` = exactly one IP address. `0.0.0.0/0` = every address on the internet.
- Everything not allowed is **denied by default**.
- Security groups are **stateful**: if a request is allowed in, the answer is allowed out automatically.
- My laptop uses a phone hotspot → my public IP changes often → SSH `Connection timed out`
  → fix: edit the SSH rule → Source: **My IP**.

## 3. nginx — the web server

```
sudo apt update
sudo apt install -y nginx
systemctl status nginx          # active (running)
ps aux | grep nginx             # 1 master process + worker processes
```

- **nginx** = web server: listens on port 80 and sends web pages to browsers.
- **Master process** (runs as root) reads the config and manages the workers;
  **worker processes** answer the requests.
- A **service** is a program that runs in the background; a **server** is the machine.

## 4. Test inside first, then outside

```
curl -I http://localhost
```

- `curl` = send a web request from the command line, `-I` = show only the headers.
- `localhost` = the server itself. If this fails, the problem is **on the server**.
- Then from outside: browser → `http://<PUBLIC_IP>` → "Welcome to nginx!"
  First it timed out → the security group had no HTTP rule → added port 80 → it worked.

![nginx welcome page](nginx-welcome.png)

| Status code | Meaning |
|---|---|
| `200` | OK |
| `301` / `302` | Redirect to another address |
| `404` | Page not found |
| `500` | Error inside the application |
| `502` | Bad gateway: the web server could not reach the app behind it |
| `000` | curl got no answer at all (could not connect) |

## 5. Which program listens on which port

```
sudo ss -tulpn
```

| Flag | Meaning |
|---|---|
| `-t` | TCP |
| `-u` | UDP |
| `-l` | only **listening** sockets |
| `-p` | show the **process** |
| `-n` | numbers, don't resolve names |

- `0.0.0.0:80` → nginx listens on **all** network interfaces → reachable from outside (if firewalls allow).
- `127.0.0.53:53` → listens only on **localhost** → reachable only from inside the server.
- `0.0.0.0:22` → SSH.

## 6. DNS

```
dig google.com
```

- DNS turns a name into an IP address (an **A record**).
- `status: NOERROR` = found, `NXDOMAIN` = the name does not exist, `SERVFAIL` = the DNS server failed.
- **TTL** = how many seconds the answer may be cached.

## 7. ufw — the firewall inside Linux

```
sudo ufw default deny incoming
sudo ufw default allow outgoing
sudo ufw allow OpenSSH       # FIRST, or enabling ufw locks me out of SSH
sudo ufw allow 80/tcp
sudo ufw enable
sudo ufw status verbose
```

**Defence in depth** = two independent layers:

```
Internet → AWS security group (cloud level) → ufw (Linux level) → nginx :80
```

If one layer is misconfigured, the other still protects the server.

## 8. Troubleshooting

Timed out vs refused vs denied:

| Message | Meaning | Typical cause |
|---|---|---|
| `Connection timed out` | No answer at all | Blocked by security group / firewall, wrong IP |
| `Connection refused` | Server reached, nothing listens on that port | Service stopped, wrong port |
| `Permission denied (publickey)` | SSH reached, login refused | Wrong user (`ubunto` typo) or wrong key |

Slow connection: PowerShell was very slow. Speed test: laptop **100 Kbps**, phone and second computer
**~9 Mbps** on the same hotspot → the problem was the first laptop, not AWS.
Compare devices before blaming the server.

## 9. Command cheat sheet

| Command | What it does |
|---|---|
| `ssh -i key.pem ubuntu@<IP>` | Connect to the server with a key (`-i` = identity file) |
| `systemctl status nginx` | Is the service running? |
| `sudo systemctl restart nginx` | Restart a service |
| `journalctl -u nginx` | Logs of a service (`-u` = unit) |
| `ps aux \| grep nginx` | Find processes by name |
| `curl -I http://localhost` | Headers of a web page (`-I`) |
| `sudo ss -tulpn` | Listening ports and their processes |
| `dig <name>` | DNS lookup |
| `sudo ufw status verbose` | Firewall rules |

## 10. Interview answers I can now give

- **Security group vs ufw?** Security group = AWS firewall in front of the instance; ufw = firewall inside Linux. Using both = defence in depth.
- **Why SSH only from my IP?** SSH gives full control; exposing it to the whole internet invites brute-force attacks.
- **Website does not open — what do you check?** `curl localhost` on the server first (is nginx up?), then `ss -tulpn` (is it listening on 0.0.0.0:80?), then ufw, then the security group, then DNS.
- **Timed out vs refused?** Timed out = blocked or wrong address; refused = reached, but nothing listens.
- **0.0.0.0 vs 127.0.0.1?** 0.0.0.0 = all interfaces, reachable from outside; 127.0.0.1 = only from the machine itself.
