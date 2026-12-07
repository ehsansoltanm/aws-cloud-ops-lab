# Daily log

## Day 1 – Linux
- What I did: Created an AWS account (Free plan) and a zero-spend budget alert. Created an SSH key pair (lab-key). Launched an Ubuntu 24.04 t3.micro EC2 in Stockholm (eu-north-1), with a security group that allows SSH only from my IP. Connected from Windows PowerShell with ssh and practised: whoami, pwd, hostname, ls -la, df -h, du -sh, free -h, top, ps aux, systemctl status, journalctl, ip a, ss -tulpn, ping. Stopped the instance at the end of each session.
- What broke: SSH said "Identity file not accessible", then "Connection timed out".
- How I fixed it: The key was still in Downloads, so I moved it to the .ssh folder and fixed its permissions with icacls. The timeout happened because my home IP had changed, so I updated the security group SSH rule to "My IP. "The security group allows SSH only from my public IP /32. When my ISP changed my dynamic IP, SSH timed out, so I updated the inbound rule.".

## Day 2 – Networking & security
- What I did:
- What broke:
- How I fixed it:
# Day 2 – Linux, networking and security (notes)

## 1. The big picture

Every website is a conversation between two sides:
- **Client** = the side that asks (my browser, or `curl`).
- **Server** = the side that answers.

**Server vs service:**
- **Server** = a machine (here: my EC2 called `lab-server`).
- **Service** = a program that runs all the time on that machine and does one job (here: `nginx` for web pages, `sshd` for SSH logins).
- One server runs many services. People also say "web server" for nginx, but they mean the program.

**The machines in my lab:**

| Name | What it is | Where | What I do on it |
|---|---|---|---|
| My PC | Windows, my local computer | Home, Turin | PowerShell, browser, GitHub. It is the client. |
| lab-server | AWS EC2, Ubuntu 24.04, t3.micro | AWS, Stockholm (eu-north-1) | Linux commands, nginx |
| CloudShell | A small helper machine from AWS | Inside AWS | Only Terraform |

**The full path of a web request:**

My PC → internet → AWS security group (the gate) → lab-server → Linux firewall / ufw (the door lock) → nginx (port 80) → the page comes back.

## 2. SSH login and my changing IP

```
ssh -i lab-key.pem ubuntu@<PUBLIC_IP>
```
- My PC (client) connects to port 22 of lab-server. `ubuntu` is the user on the server.
- The EC2 public IP changes after every stop/start.
- My **home public IP** (my router's address on the internet) also changes, because my provider gives a **dynamic IP**. My PC's local IP (192.168.x.x) is never seen by AWS.
- The security group allows SSH only from "My IP". When my home IP changed, SSH said **Connection timed out**. Fix: Security group → Edit inbound rules → SSH → Source: My IP → Save.

## 3. Install nginx and check it

**Idea:** put a real service on the server, then check it like a sysadmin.

```
sudo apt update
```
Downloads the newest list of software. Always run it before installing.

```
sudo apt install -y nginx
```
Installs nginx (a web server program). `-y` answers yes automatically.

```
systemctl status nginx
```
Checks the service. How to read it:
- `Loaded: ... enabled` → starts automatically at every boot.
- `Active: active (running)` → running now, no errors.
- `ExecStartPre=/usr/sbin/nginx -t` → systemd tests the nginx config before starting. `status=0/SUCCESS` = config OK.
- `master process` + `worker process` → the master manages, the workers answer visitors.
- Last lines = the latest logs (same as `journalctl -u nginx`).
- Press `q` to quit.

**What is nginx?** A web server and reverse proxy. It listens on port 80 and sends web pages (from `/var/www/html`). Companies also use it as a reverse proxy (in front of an app), a load balancer and for HTTPS.

## 4. Test from inside the server

```
curl -I http://localhost
```
- `curl` = a browser without a screen, for the terminal.
- `localhost` = this same machine. The request goes from curl to nginx inside the server, without touching the internet.
- `-I` = show only the headers.

My result:
- `HTTP/1.1 200 OK` → it worked.
- `Server: nginx/1.24.0 (Ubuntu)` → nginx answered.
- `Content-Type: text/html` → a web page.
- `Content-Length: 615` → the page size in bytes.
- `Connection: keep-alive` → the connection stays open for more requests.

Status codes to know: **200** OK · **404** page not found · **502** nginx cannot reach the app behind it · **connection refused** = no program listening.

## 5. The philosophy: test from the inside out

When a site is "down", test layer by layer:
1. **Inside the server:** `curl localhost` → is the program working?
2. **From outside:** browser on my PC → is the network path open (security group, firewall, internet)?

If inside works but outside fails, the problem is in between: the firewall or the security group. One command cuts the problem in half.

## 6. Open port 80 in the security group

**Before:** the browser at `http://<PUBLIC_IP>` showed `ERR_CONNECTION_TIMED_OUT`.

- **Timed out** = a firewall drops the packets, so there is no answer at all.
- **Connection refused** = the packet reached the server, but no program listens on that port.

**Fix:** Security group → Inbound rules → Edit → Add rule → Type: HTTP (port 80) → Source: Anywhere-IPv4 (0.0.0.0/0) → Save.
**After:** "Welcome to nginx!" in my browser.

**Least privilege in my security group:**
- **SSH (22)** = full control of the server → only from my IP (/32).
- **HTTP (80)** = only web pages → open to everyone.

**How to protect SSH:** only known IPs (never 0.0.0.0/0 for port 22) · key login, not passwords · never share the .pem key · in companies: VPN, bastion host or AWS SSM Session Manager (no open port 22).

"Not secure" in the browser = HTTP, not HTTPS (no encryption). Real sites use HTTPS on port 443 with a certificate (for example Let's Encrypt).

## 7. Which programs listen on which ports

**Idea:** the security group is the gate outside. Inside the server, a program must listen behind each door, otherwise nobody answers.

```
sudo ss -tulpn
```
`t` TCP · `u` UDP · `l` listening · `p` show the program · `n` show numbers.

My result:
- `0.0.0.0:80 ... nginx` → nginx listens on port 80 (same PIDs as in `systemctl status`).
- `0.0.0.0:22 ... sshd` → SSH listens on port 22.
- `127.0.0.53:53 systemd-resolve` → local DNS helper, localhost only.
- `:68 systemd-network` → DHCP client, gets the private IP from AWS.
- `127.0.0.1:323 chronyd` → keeps the clock correct.

How to read addresses:
- `0.0.0.0` = all addresses → reachable from the network (if the security group allows it).
- `127.x.x.x` = localhost → only inside this machine.
- `[::]` = the same for IPv6.
- TCP shows `LISTEN`; UDP shows `UNCONN` (UDP has no connections). Both are normal.

**Two things must both be true for traffic to work:** the security group allows the port, AND a program listens on it.

## 8. DNS with dig

**Idea:** DNS translates names (google.com) into IP addresses. If DNS is broken, sites fail even if the network is fine. That's why DNS is step 1 in troubleshooting.

```
dig google.com
```
My result:
- `status: NOERROR` → DNS answered correctly.
- `QUESTION: google.com IN A` → I asked for the A record (IPv4 address).
- `ANSWER: 6` → Google gave 6 IPs (many servers share the traffic).
- `205` → TTL in seconds: the answer can be cached for 205 seconds.
- `Query time: 1 msec` → very fast (cached).
- `SERVER: 127.0.0.53` → the local DNS helper (the same `systemd-resolve` from `ss`), which asks the AWS DNS.

Other status values: **NXDOMAIN** = the name doesn't exist (often a typo) · **SERVFAIL** = DNS server problem.
Useful: `dig +short google.com` (only the IPs). Record types: **A** IPv4 · **AAAA** IPv6 · **CNAME** alias · **MX** mail.

## 9. The firewall inside the server: ufw

**What is the Linux firewall?** A part of Linux itself, built into the kernel (called netfilter). Every packet that reaches lab-server passes through it.
**What is ufw?** "Uncomplicated Firewall": a simple tool to give orders to that firewall. I write `ufw allow 80/tcp`, and ufw writes the complicated rules (iptables/nftables) for me.

**Picture:** lab-server = the house · netfilter = the locks built into the doors · ufw = the simple key · AWS security group = the guard at the street gate.

**Important:** allow SSH BEFORE enabling ufw, or you lock yourself out.

```
sudo ufw allow OpenSSH      # allow port 22 first
sudo ufw allow 80/tcp       # allow the website
sudo ufw enable             # turn the firewall on (answer y)
sudo ufw status verbose     # check the rules
```
My result:
- `Status: active` → on.
- `Logging: on (low)` → blocked attempts go to `/var/log/ufw.log`.
- `Default: deny (incoming), allow (outgoing)` → block everything coming in unless allowed; the server can still reach the internet.
- `disabled (routed)` → the server is not a router.
- `22/tcp (OpenSSH) ALLOW IN` and `80/tcp ALLOW IN` (+ the same for v6).

ufw allows SSH from "Anywhere", but the security group already limits SSH to my IP. I don't limit SSH in ufw to my IP, because my home IP changes, and a wrong ufw rule would lock me out from inside.

| | Security group | ufw |
|---|---|---|
| Where | Outside the server, AWS network | Inside the server, Ubuntu |
| Managed by | AWS console / Terraform | Me, on the server |
| Works on | Only AWS | Any Linux server |

Two layers = **defence in depth**: if one is misconfigured, the other still protects. After every firewall change, test the service again (I reloaded the browser: still "Welcome to nginx!").

## 10. Troubleshooting a slow connection

SSH and CloudShell were very slow, and typing was hard.

**Is the server busy?** `top` on the server:
- `load average: 0.00` → no work waiting.
- `%Cpu ... 100.0 id` → CPU 100% idle.
- `Mem ... 578 avail` → enough free memory.
- No `apt` / `dpkg` at the top → no background updates.
- `3 users` → 3 SSH sessions open (close the extra ones with `exit`).
→ The server was fine.

**Compare two pings:**
- From my PC: `ping google.com` → 49, 56, 162, **1871 ms** → unstable (jitter).
- From the EC2: `ping google.com` → **~10 ms**, stable. (Stop it with Ctrl + C.)
→ The problem was my home network, not AWS.

Tip: with a slow connection, paste whole commands (right-click in PowerShell) instead of typing letter by letter.

## 11. Interview sentences

- "I install services with apt, check them with systemctl status, and test them with curl localhost before testing from outside."
- "nginx is a web server and reverse proxy. It listens on port 80."
- "Timed out means a firewall drops the traffic; connection refused means nothing is listening on that port."
- "I follow least privilege: SSH only from my IP, because it gives full control; HTTP open to everyone, because it only serves pages."
- "With ss -tulpn I check which services listen on which ports. 0.0.0.0 means reachable from the network; 127.0.0.1 means local only."
- "If a site doesn't open, I check DNS with dig: NOERROR plus the right A record means DNS is fine."
- "ufw is Ubuntu's simple front-end for the Linux firewall. I used default deny incoming, allowed only SSH and HTTP, together with the AWS security group, for defence in depth."
- "When SSH was slow, I pinged from my PC and from the EC2. The EC2 was stable at 10 ms, my home connection jumped to 1800 ms, so the problem was my local network."
## Day 3 – Automation
- What I did:
- What broke:
- How I fixed it:

## Day 4 – AWS & GCP
- What I did:
- What broke:
- How I fixed it:

## Day 5 – Terraform
- What I did: Installed Terraform in AWS CloudShell. Wrote versions.tf (AWS provider, eu-north-1), variables.tf, terraform.tfvars, main.tf and outputs.tf. main.tf finds the latest Ubuntu 24.04 AMI with a data source and creates a security group (SSH only from my IP, HTTP from everyone) and a t3.micro EC2. Ran init, validate, plan and apply, logged in to the new server with SSH, changed the Name tag (update in-place), then removed everything with terraform destroy.
- What I learned: I use variables and a tfvars file to avoid hardcoding. The code stays reusable, and private values stay out of Git. Terraform creates resources in dependency order (security group first, then EC2) and destroys them in reverse order.
- What broke: "No configuration files" error, a file saved in the wrong folder, and nano did not save the first time.
- How I fixed it: CloudShell sends me back to ~ after a pause, so I moved the file with mv and now always run cd $HOME/aws-cloud-ops-lab/terraform first and check the prompt. In nano I save with Ctrl+X, Y, Enter.

## Day 6 – Monitoring
- What I did:
- What broke:
- How I fixed it:

## Day 7 – Interview practice
- What I did:
- What I still need to review:
