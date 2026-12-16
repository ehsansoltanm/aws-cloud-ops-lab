# Lab: "Permission denied" and nginx 403 Forbidden

Date: 2026-12-16 · Environment: AWS CloudShell (Amazon Linux 2023), user `cloudshell-user`

## Part A: "Permission denied" in Linux

| Step | Command | Result |
|---|---|---|
| Create a file | `echo "hello" > notes.txt` | file created |
| Check permissions | `ls -l notes.txt` | `-rw-r--r--` = 644 |
| Remove all permissions | `chmod 000 notes.txt` | `----------` |
| Read it | `cat notes.txt` | `Permission denied` (owner has no `r`) |
| Fix | `chmod 644 notes.txt` | `cat` prints `hello` |
| Create a script | `echo 'date' > hi.sh` | 644, no `x` |
| Run it | `./hi.sh` | `Permission denied` (no `x`) |
| Fix | `chmod 755 hi.sh` | script prints the date |

Permission numbers: `r` = 4, `w` = 2, `x` = 1 (same order as the letters).
Common values: 644 for files, 755 for scripts and directories, 600 for private keys.

Related error: `command not found` means the program name is wrong or not installed
(e.g. typing `chmode` instead of `chmod`). It is not a permission problem.

## Part B: nginx returns 403 Forbidden

| Step | Command | Result |
|---|---|---|
| Install nginx | `sudo dnf install -y nginx` | installed nginx 1.30.8 |
| Start it (no systemd in CloudShell) | `sudo nginx` | running |
| Test | `curl -I http://localhost` | `200 OK` |
| Break the page | `sudo chmod 600 /usr/share/nginx/html/index.html` | only root can read |
| Test | `curl -I http://localhost` | `403 Forbidden` |
| Find the cause | `sudo tail -n 3 /var/log/nginx/error.log` | `open() ... failed (13: Permission denied)` |
| Fix | `sudo chmod 644 /usr/share/nginx/html/index.html` | |
| Test | `curl -I http://localhost` | `200 OK` |
| Stop | `sudo nginx -s stop` | stopped |

Why 403: the nginx master process runs as root, but the worker processes that read
files run as the user `nginx`. The file is owned by root, so `nginx` falls into
"others". With 600, others have no `r`, so nginx can't open the file.

403 vs 404: 403 = the file exists but access is not allowed. 404 = the file was not found.

## Interview answer

> If a website returns 403, I check the nginx error log first.
> If it says "Permission denied", I run `ls -l` on the file.
> nginx workers run as the user `nginx`, so they need `r` on the file
> and `x` on every directory in the path. I set files to 644 and
> directories to 755, then test again with curl. I never use 777.
