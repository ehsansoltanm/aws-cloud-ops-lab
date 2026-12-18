# Daily log

| Day | Topic | Status | Notes |
|---|---|---|---|
| 1 | Linux | ✅ | below |
| 2 | Networking & security | ✅ | [day2-networking-notes.md](day2-networking-notes.md) |
| 3 | Automation: Bash, Python, cron, IAM, S3 | ✅ | [day3-automation-notes.md](day3-automation-notes.md) |
| 4 | AWS & GCP | ⏳ | |
| 5 | Terraform | ✅ | below + [`terraform/`](../terraform/) |
| 6 | Monitoring: Docker, Prometheus, Grafana | ✅ | [day6-monitoring-notes.md](day6-monitoring-notes.md) |
| 7 | Interview practice | ⏳ | |


## Day 1 – Linux

**What I did:** Created an AWS account (Free plan) and a zero-spend budget alert. Created an SSH key pair (`lab-key`). Launched an Ubuntu 24.04 t3.micro EC2 in Stockholm (eu-north-1), with a security group that allows SSH only from my IP. Connected from Windows PowerShell with ssh and practised: `whoami`, `pwd`, `hostname`, `ls -la`, `df -h`, `du -sh`, `free -h`, `top`, `ps aux`, `systemctl status`, `journalctl`, `ip a`, `ss -tulpn`, `ping`. Stopped the instance at the end of each session.

**What broke:** SSH said "Identity file not accessible", then "Connection timed out".

**How I fixed it:** The key was still in Downloads, so I moved it to the `.ssh` folder and fixed its permissions with `icacls`. The security group allows SSH only from my public IP (`/32`). When my ISP changed my dynamic IP, SSH timed out, so I updated the inbound SSH rule to "My IP".

## Day 2 – Networking & security

**What I did:** Installed nginx and checked it with `systemctl status` and `curl -I http://localhost`. Opened HTTP (port 80) in the security group and saw "Welcome to nginx!" in my browser. Checked listening ports with `ss -tulpn` and DNS with `dig`. Enabled ufw (OpenSSH + 80/tcp) for defence in depth.

**What broke:** The browser timed out on the public IP. SSH and CloudShell were very slow.

**How I fixed it:** Added an HTTP rule (`0.0.0.0/0`) to the security group. For the slow connection I checked `top` on the server (idle), compared pings (EC2 stable ~10 ms, my PC up to 1800 ms) and speed tests (first laptop 100 Kbps, second computer ~9 Mbps), so I moved to the second computer.

## Day 3 – Automation

**What I did:** Wrote Bash scripts (`hello.sh`, `health_check.sh` with exit codes, `backup.sh`: tar → S3) and a Python script (`site_check.py`: status code, response time, logging, try/except). Scheduled them with cron (every 15 min, every 5 min, every night at 02:00 UTC). Created a least-privilege IAM policy for one S3 bucket (no delete) and an IAM role + instance profile, once with the AWS CLI and once in the console, so the server uploads backups without stored keys. Tested the failure case by stopping nginx.

**What broke:** The IAM console showed "Oops, something went wrong". nano left a `.save` file when SSH dropped. `echo $?` showed 0 because I checked `chmod`, not the script. Python `NameError` from a typo. SSH "Connection reset" after a long pause.

**How I fixed it:** Created the role with the CLI in CloudShell (the next day the console worked too). Deleted the `.save` file and saved again. Run `echo $?` right after the command I want to check. Read the last line of a Python error first. Reconnect with `ssh -o ServerAliveInterval=60`.

## Day 4 – AWS & GCP

**What I did:**

**What broke:**

**How I fixed it:**

## Day 5 – Terraform

**What I did:** Installed Terraform in AWS CloudShell. Wrote `versions.tf` (AWS provider, eu-north-1), `variables.tf`, `terraform.tfvars`, `main.tf` and `outputs.tf`. `main.tf` finds the latest Ubuntu 24.04 AMI with a data source and creates a security group (SSH only from my IP, HTTP from everyone) and a t3.micro EC2. Ran `init`, `validate`, `plan` and `apply`, logged in to the new server with SSH, changed the Name tag (update in-place), then removed everything with `terraform destroy`.

**What I learned:** I use variables and a tfvars file to avoid hardcoding. The code stays reusable, and private values stay out of Git. Terraform creates resources in dependency order (security group first, then EC2) and destroys them in reverse order.

**What broke:** "No configuration files" error, a file saved in the wrong folder, and nano did not save the first time.

**How I fixed it:** CloudShell sends me back to `~` after a pause, so I moved the file with `mv` and now always run `cd $HOME/aws-cloud-ops-lab/terraform` first and check the prompt. In nano I save with Ctrl+X, Y, Enter.

## Day 6 – Monitoring

**What I did:** Added a 1 GB swap file (the server has ~1 GB RAM). Installed Docker and ran node-exporter, Prometheus and Grafana with Docker Compose, with the ports bound to localhost only. Opened Grafana through an SSH tunnel, added Prometheus as a data source, imported dashboard 1860 (Node Exporter Full) and tested it with a CPU stress test (CPU busy 52%). The dashboard showed the root disk at 75%, so I resized the EBS volume from 8 to 16 GB and grew the partition (`growpart`) and the filesystem (`resize2fs`) online → 35%.

**What broke:** `fallocate` without a size. `permission denied ... docker.sock`. `curl` printed nothing. The dashboard import page had no data source field.

**How I fixed it:** Added the size (`-l 1G`). Added my user to the docker group and logged in again. The empty `curl` output came from typos, and `-s` hides errors → `echo $?` showed 7 (could not connect) → now I use `curl -sS`. The new dashboard version chooses the data source inside the dashboard.

## Day 7 – Interview practice

**What I did:**

**What I still need to review:**



---

## Part B – Operations and security (12 Dec 2026)

Full notes: [partB-operations-notes.md](partB-operations-notes.md)

### What I did
- Tested a real restore: downloaded the nightly backup from S3, extracted it to a
  separate folder and compared it with `diff -r` (all SAME).
- Simulated an outage (removed `index.html` → 403). `site_check.py` logged 3 ERROR
  lines, then I restored the file from the backup → 200 OK.
- Created an S3 lifecycle rule `delete-old-backups` (prefix `backups/`, expire after 7 days).
- Secured the account: root with MFA, new IAM user `ehsan-admin` with its own MFA
  for daily work.
- Grafana alert "Disk usage high" (> 80 %) sends to Telegram. Tested Firing and Resolved.
- Planned reboot for pending updates (`libc6`, `dbus`). All services came back by themselves.
- Session Manager: logged in with port 22 closed, then restored the SSH rule for my IP.

### What broke
- Typo `/var/ww/html`.
- Server got `AccessDenied` reading the lifecycle rules.
- SSH timed out after my hotspot IP changed.
- `ssh` could not find the key (ran it inside the server / from the wrong folder).
- Telegram `getUpdates` returned 404, then an empty result.

### How I fixed it
- Corrected the path to `/var/www/html`.
- AccessDenied was expected (least privilege): read the rules from CloudShell instead.
- Updated the security group SSH rule to **My IP**.
- Ran `ssh` on Windows with the path `.ssh\lab-key.pem`.
- Fixed the URL (`bot<TOKEN>` joined), sent a message to the bot and refreshed.


Part B – The whole lab in Terraform (13 Dec 2026)

Full notes: ../terraform-lab/README.md

What I did
Installed Terraform 1.17.3 in AWS CloudShell (in ~/bin, which survives sessions).
Wrote the whole lab as code: S3 bucket (public access blocked, 7-day lifecycle rule), IAM role with least privilege + Session Manager policy + instance profile, security group with only port 80 (no SSH), and an EC2 server that installs nginx by itself with user data.
Built it piece by piece with terraform plan and terraform apply.
Tested: website opened, Session Manager login worked (ssm-user), terraform plan showed "No changes" after apply.
Full rebuild test: terraform destroy (9 destroyed), then one terraform apply rebuilt all 9 resources in about a minute.
Uploaded the code (without state files) and ran terraform destroy at the end.
What broke
Terraform was not installed in the CloudShell of my IAM user.
After terraform init my CloudShell home was 901 MB of about 1 GB (AWS provider is large).
A paste joined with old text on the prompt (du -sh ~rm -rf ...).
I pasted only the first line of a cat > file <<'EOF' command, so the shell waited with >.
CloudShell sessions timed out after idle time.
git clone of my repo asked for a username: signed out, my GitHub profile and repos return 404.
How I fixed it
Downloaded the Terraform binary and unzipped it into ~/bin.
Deleted .terraform/ and set TF_DATA_DIR=/tmp/tf-data in ~/.bashrc: home went down to 124 MB.
Press Ctrl + C to get a clean line before every paste.
Ctrl + C to cancel, then paste the whole block until the EOF line.
New session routine: cd ~/tf-lab and terraform init.
Sent a reinstatement request to GitHub Support; uploaded the code with the web UI meanwhile.
