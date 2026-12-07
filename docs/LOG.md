# Daily log

## Day 1 – Linux
- What I did: Created an AWS account (Free plan) and a zero-spend budget alert. Created an SSH key pair (lab-key). Launched an Ubuntu 24.04 t3.micro EC2 in Stockholm (eu-north-1), with a security group that allows SSH only from my IP. Connected from Windows PowerShell with ssh and practised: whoami, pwd, hostname, ls -la, df -h, du -sh, free -h, top, ps aux, systemctl status, journalctl, ip a, ss -tulpn, ping. Stopped the instance at the end of each session.
- What broke: SSH said "Identity file not accessible", then "Connection timed out".
- How I fixed it: The key was still in Downloads, so I moved it to the .ssh folder and fixed its permissions with icacls. The timeout happened because my home IP had changed, so I updated the security group SSH rule to "My IP. "The security group allows SSH only from my public IP /32. When my ISP changed my dynamic IP, SSH timed out, so I updated the inbound rule.".

## Day 2 – Networking & security
- What I did:
- What broke:
- How I fixed it:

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
