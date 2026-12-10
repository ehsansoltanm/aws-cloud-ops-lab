# Day 6 — Monitoring with Prometheus + Grafana (Docker Compose)

**Goal:** see the server's health as live graphs (CPU, memory, disk, network)
instead of reading log files — and notice problems *before* they break something.

**Server:** `lab-server` — EC2 t3.micro (2 vCPU, ~1 GB RAM), Ubuntu 24.04, eu-north-1

![Grafana dashboard](day6-grafana-dashboard.png)

## Architecture

```
lab-server (Ubuntu)
└── Docker
    ├── node-exporter   measures host metrics        (port 9100, Docker network only)
    ├── prometheus      collects + stores every 15 s (port 9090, localhost only)
    └── grafana         draws dashboards             (port 3000, localhost only)

my laptop ──SSH tunnel──▶ localhost:3000 on the server ──▶ Grafana
```

Data flow: `node-exporter → prometheus → grafana → my browser`

| Tool | Analogy | Job |
|---|---|---|
| node_exporter | thermometer | Exposes host metrics as a page of numbers |
| Prometheus | nurse writing the temperature every 15 s | Pulls (scrapes) and stores metrics over time |
| Grafana | chart on the wall | Queries Prometheus and draws graphs |
| Docker | shipping containers | Runs each tool isolated, with everything it needs |

Prometheus uses a **pull model**: it goes to the targets and scrapes them; targets don't push.

Files: [`monitoring/docker-compose.yml`](../monitoring/docker-compose.yml),
[`monitoring/prometheus.yml`](../monitoring/prometheus.yml)

---

## 1. Check resources first

```
free -h
```

| Column | Meaning |
|---|---|
| `total` | All RAM (909 Mi — the kernel keeps part of the 1 GiB) |
| `used` | Used by programs |
| `free` | Completely empty |
| `buff/cache` | Borrowed by Linux for speed, given back when needed |
| `available` | **The real number**: how much a new program can get |

Low `free` is not a problem — Linux uses idle RAM as cache. Look at `available`.

Result: ~570 MiB available, **no swap**. Three containers + Docker need ~400 MiB → tight.

## 2. Add a swap file (1 GB)

If RAM runs out, the **OOM killer** kills a process (maybe Prometheus, maybe SSH).
**Swap** = part of the disk used as emergency memory. Slower than RAM, but slow is better than killed.

```
sudo fallocate -l 1G /swapfile        # reserve a 1 GB file (-l = length)
sudo chmod 600 /swapfile              # only root can read/write (memory may contain secrets)
sudo mkswap /swapfile                 # format the file as swap
sudo swapon /swapfile                 # turn it on (until next reboot)
echo '/swapfile none swap sw 0 0' | sudo tee -a /etc/fstab   # turn it on at every boot
free -h                               # Swap: 1.0Gi
```

- `/etc/fstab` = list of disks/spaces Linux mounts at boot. Sensitive file: **append only** (`tee -a`).
- `sudo tee -a` instead of `>>`: the redirection would run as my normal user and fail.
- After the next boot `free -h` still showed `Swap: 1.0Gi` → fstab works.

| | RAM | Disk |
|---|---|---|
| Speed | very fast | thousands of times slower |
| After power off | erased | kept |
| In AWS comes from | instance type | EBS volume |

## 3. Install Docker

```
sudo apt update                                     # refresh the package list (installs nothing)
sudo apt install -y docker.io docker-compose-v2     # -y = answer yes automatically
docker --version
docker compose version
```

Docker has two parts that talk through `/var/run/docker.sock`:

| Part | Job |
|---|---|
| Client (`docker` command) | What I type |
| Server / daemon (`dockerd`) | Does the real work, always running |
| `containerd`, `runc` | The engines that actually create and run containers |

First try → `permission denied ... docker.sock`: only root and the **docker group** may use the socket.

```
sudo usermod -aG docker ubuntu    # -a = append (keep other groups!), -G = groups
exit                              # group membership applies at the next login
groups                            # ... sudo ... docker
docker version                    # now shows Client and Server
```

Without `-a` the user would be removed from all other groups (including `sudo`).
**Security:** membership in the docker group is almost equal to root access.

## 4. First container: image vs container

```
docker run hello-world     # pull image → create container → run → exit
docker images              # images on the server
docker ps -a               # all containers, also stopped (-a = all) → Exited (0)
docker rm <name>           # remove the container
docker rmi hello-world     # remove the image (i = image)
```

- **Image** = recipe (template). **Container** = the cake made from it (running instance).
- Images come from **Docker Hub**; they are made of **layers** that are shared between images.
- `hello-world:latest` → after `:` is the **tag**. In real work, **pin a version**
  (`prom/prometheus:v3.5.0`), because `latest` can change tomorrow.
- Remove the container first, then the image: Docker refuses to delete an image that a container uses.

## 5. Prometheus config — prometheus.yml

- `scrape_interval: 15s` — collect every 15 seconds
- job `prometheus` → `localhost:9090` — Prometheus monitors itself
  (inside a container, `localhost` = that container)
- job `node` → `node-exporter:9100` — the **container name**.
  Docker Compose creates an internal network where containers find each other **by name** (built-in DNS).

YAML: indentation with **spaces only**, `key: value`, `-` = list item.

## 6. docker-compose.yml

| Line | Meaning |
|---|---|
| `image:` | Image + exact version |
| `container_name:` | Name used on the Docker network |
| `restart: unless-stopped` | Start again after a crash or reboot, unless I stopped it by hand |
| `pid: host` | node-exporter sees the host's processes |
| `/:/host:ro,rslave` | Host disk mounted **read-only** inside the container |
| `--path.rootfs=/host` | Tells node-exporter where the host filesystem is |
| `./prometheus.yml:/etc/prometheus/prometheus.yml:ro` | My config file, read-only, where Prometheus expects it |
| `prometheus-data:/prometheus` | Named **volume**: data survives if the container is removed |
| `127.0.0.1:9090:9090` | Publish the port **only on localhost** |

Ports: `host_ip:host_port:container_port` — the building's door connected to the apartment's door.

**Security:** Docker publishes ports with its own iptables rules and **bypasses ufw**.
Without `127.0.0.1`, Grafana could be open to the internet. node-exporter publishes no port at all.
The security group does not allow 3000/9090/9100 either → defence in depth.

| Port | Program | Reachable from |
|---|---|---|
| 22 | SSH | internet, only my IP |
| 80 | nginx | everyone |
| 9090 | Prometheus | inside the server only |
| 3000 | Grafana | inside the server only |
| 9100 | node-exporter | Docker network only |

## 7. Start and check

```
cd ~/monitoring
docker compose config --quiet    # validate the file (no output = OK)
docker compose up -d             # create network, volumes, containers; -d = detached (background)
docker ps                        # 3 containers "Up"
free -h                          # available ~460 MiB, swap already used 128 MiB
```

`docker compose down` = stop and remove containers and network (volumes stay).

Health checks from inside the server — test **inside first, then outside**:

```
curl -s localhost:9090/-/healthy                                           # Prometheus Server is Healthy.
curl -s localhost:9090/api/v1/targets | grep -o '"health":"[a-z]*"'        # "health":"up" x2
curl -s localhost:3000/api/health                                          # "database": "ok"
```

| Part | Meaning |
|---|---|
| `curl` | Client URL — send a web request from the command line |
| `-s` | silent — hide progress **and errors** |
| `localhost:9090` | this machine, Prometheus port |
| `/api/v1/targets` | API for programs (JSON), version 1, list of scrape targets |
| `grep -o` | print **only** the matching part |
| `[a-z]*` | any lowercase letters, any number of times |

Lesson: a typo (`localhost:300`) gave **empty output** because `-s` hides errors.
`echo $?` → `7` = curl could not connect. Use `curl -sS` (silent, but **S**how errors).

## 8. Open Grafana through an SSH tunnel

```
ssh -o ServerAliveInterval=60 -i lab-key.pem -L 3000:localhost:3000 ubuntu@<SERVER_IP>
```

| Part | Meaning |
|---|---|
| `-o ServerAliveInterval=60` | option: send a keep-alive every 60 s |
| `-i lab-key.pem` | identity file (key) |
| `-L 3000:localhost:3000` | **L**ocal forwarding: my laptop's port 3000 → server's localhost:3000 |

Browser on my laptop: `http://localhost:3000` → login `admin/admin` → set a new password (never in git).
The tunnel lives as long as the SSH window is open. No new port is opened, everything is encrypted.

`localhost` means different things depending on **who asks**:

| Who asks | `localhost` means |
|---|---|
| Browser on my laptop | my laptop (the tunnel carries it to the server) |
| Shell on the server | the server |
| Grafana container | the Grafana container itself |

## 9. Data source + dashboard

- Connections → Data sources → Add new data source → Prometheus
- URL: `http://prometheus:9090` — container name on the Docker network
  (not `localhost`: inside the Grafana container that would be Grafana itself)
- Save & test → `Successfully queried the Prometheus API.`
- Dashboards → New → Import → **1860** (Node Exporter Full) → Load → Import
- The new version of 1860 does not ask for a data source on import; it has a `Datasource` dropdown inside the dashboard.
- Time range `Last 15 minutes`, refresh `10s`.

## 10. Stress test

```
yes > /dev/null &    # busy program in the background (& = background) → [1] 3661
jobs                 # [1]+ Running
kill %1              # stop job number 1 (% = job number, not process ID)
jobs                 # Terminated
```

![CPU stress test](day6-cpu-stress-test.png)

- **CPU Busy** went from ~1% to **52%** — one of two cores fully used.
- `Busy System` (kernel) ~20% + `Busy User` ~30%: `yes` constantly asks the kernel to **write**,
  so the kernel works too. The colours show *what kind* of work the CPU does.
- t3 instances are **burstable** and spend **CPU credits** under load — keep stress tests short.

**Known limitation:** the network panel shows the container's own `eth0`, not the host's network card,
because node-exporter is on the Docker network. CPU, memory and disk come from the kernel and are correct.
To see host network traffic, run node-exporter with `network_mode: host`.

## 11. The dashboard found a real problem: disk at 75%

Root disk went from 35% to 75% (swap 1 GB + Docker + images; the Grafana image is big).

**Disk vs partition vs filesystem:**

| Layer | What it is | Knows about | Unit | Tool |
|---|---|---|---|---|
| Disk (EBS volume) | A long row of numbered sectors | Only sector numbers | sector, 512 B | AWS console |
| Partition | A range of sectors (start → end), stored in the partition table (GPT) | Start and end | sector | `growpart` |
| Filesystem (ext4) | Structure inside the partition: names, which blocks belong to which file, free-block map, owner, permissions | Files and folders | block, 4 KB | `resize2fs` |

Steps (online, **no downtime**):

```
lsblk                              # nvme0n1 8G, nvme0n1p1 7G /
df -h /                            # 6.8G, 5.0G used, 75%
# AWS: EC2 → Instances → lab-server → Storage → volume → Actions → Modify volume → 16 GiB
lsblk                              # disk 16G, partition still 7G
sudo growpart /dev/nvme0n1 1       # disk + SPACE + partition number
lsblk                              # partition 15G
sudo resize2fs /dev/nvme0n1p1      # the partition itself (p1) → "on-line resizing required"
df -h /                            # 15G, 9.5G available, 35%
```

- `growpart` only changed the **end** of partition 1 in the partition table:
  `14677983 × 512 B ≈ 7 GiB → 31455199 × 512 B ≈ 15 GiB`
- `resize2fs`: `3931899 × 4 KiB blocks ≈ 15 GiB`
- `nvme0n1p1` = NVMe controller 0, namespace (disk) 1, partition 1
- Why 9.5G and not 10G free: ext4 reserves 5% for root, plus filesystem metadata.
- EBS volumes can only **grow**, never shrink, and can be modified again only after **6 hours**.
- In a company: take an **EBS snapshot** before changing a disk.

## 12. Problems I hit and how I fixed them

| Problem | Cause | Fix |
|---|---|---|
| `fallocate: no filename specified` | Forgot the size after `-l`; it took the file name as the size | `sudo fallocate -l 1G /swapfile` |
| `permission denied ... docker.sock` | User not in the docker group | `sudo usermod -aG docker ubuntu` + log in again |
| `curl` printed nothing | Typos (`300`, `heaith`) + `-s` hides errors | `echo $?` → 7; use `curl -sS` |
| Import page had no data source field | New dashboard version selects it inside the dashboard | Import, then check the `Datasource` dropdown |
| Stress test still running | Forgot to stop it | `jobs` → `kill %1` |
| Disk at 75% | Swap + Docker images | Resized EBS 8 → 16 GB online |

## 13. Command cheat sheet

| Command | What it does |
|---|---|
| `free -h` | Memory and swap (`-h` = human-readable) |
| `lsblk` | Disks and partitions as a tree (list block devices) |
| `df -h /` | Filesystem size and usage of root |
| `sudo apt update` / `sudo apt install -y <pkg>` | Refresh package list / install |
| `groups` | My groups |
| `docker run <image>` | Create and start a container |
| `docker ps` / `docker ps -a` | Running / all containers |
| `docker images` | Images on the server |
| `docker rm <name>` / `docker rmi <image>` | Remove container / image |
| `docker compose config --quiet` | Validate the compose file |
| `docker compose up -d` / `down` | Start in background / stop and remove |
| `docker logs <name>` | Logs of a container |
| `curl -sS <url>` | Web request, silent but show errors |
| `ssh -L 3000:localhost:3000 ...` | SSH tunnel to a localhost-only port |
| `yes > /dev/null &` / `jobs` / `kill %1` | Background job / list / stop |
| `sudo growpart /dev/nvme0n1 1` | Grow partition 1 |
| `sudo resize2fs /dev/nvme0n1p1` | Grow the ext4 filesystem |

## 14. Interview answers I can now give

- **How did you set up monitoring?** Docker Compose with node_exporter, Prometheus (scrape every 15 s) and Grafana with the Node Exporter Full dashboard. Ports bound to localhost; Grafana through an SSH tunnel.
- **Pull or push?** Prometheus pulls (scrapes) metrics from targets.
- **Image vs container?** An image is a read-only template; a container is a running instance of it.
- **Why volumes?** Containers are disposable; volumes keep data when a container is removed or upgraded.
- **Why bind ports to 127.0.0.1?** Docker bypasses ufw; binding to localhost keeps dashboards off the internet.
- **How do containers talk to each other?** By container name on the Docker Compose network.
- **free vs available memory?** Linux uses idle RAM as cache; `available` is what really matters.
- **Why add swap on a small server?** To avoid the OOM killer; slower, but nothing gets killed.
- **How do you grow a disk on EC2?** Modify the EBS volume, then `growpart` and `resize2fs` — online, no downtime.
- **How do you know a dashboard works?** Put load on purpose (stress test) and watch the graph react.
