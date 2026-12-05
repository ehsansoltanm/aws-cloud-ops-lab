AWS CLOUD OPS LAB – PART 2 (DAY 3, DAY 4, DAY 5)

DAY 3 – AUTOMATION
scripts/backup.sh must use:
tar -czf backup.tar.gz /etc/nginx /var/www/html → packs and compresses folders into one file
aws s3 cp backup.tar.gz s3://<bucket>/ → uploads the file to S3
echo "$(date) message" >> ~/logs/backup.log → writes a log line with date and time
for try in 1 2 3; do ... done → tries the upload up to 3 times
exit 0 / exit 1 → tells cron "success" or "failure"

scripts/health_check.sh must use:
df --output=pcent / → % of the disk used
free -m → memory in MB
systemctl is-active nginx → says if nginx is running
curl -s -o /dev/null -w '%{http_code}' http://localhost → prints only the HTTP code (200 = OK)

crontab -e
→ opens your cron schedule
0 2 * * * /home/ubuntu/aws-cloud-ops-lab/scripts/backup.sh >> /home/ubuntu/logs/backup.log 2>&1
→ runs the backup every day at 2 AM and adds output + errors to the log
Save the same line in cron/crontab.example
→ so the schedule is also in GitHub

python/fetch_data.py must use:
requests.get(url, timeout=15) → calls the API and gives up after 15 seconds
response.raise_for_status() → turns 4xx/5xx answers into an error
logging → writes messages with date and level (INFO, ERROR)
sys.exit(1) → failure exit code

S3 → Create bucket
→ storage for your backups
IAM → Roles → EC2 role with S3 write access to that bucket only
→ lets the server use S3 without any access keys (least privilege)
EC2 → Actions → Security → Modify IAM role
→ attaches the role to your server
echo $?
→ shows the exit code of the last command (0 = OK)
Commit: "Day 3: backup, health check, cron, Python fetch"

DAY 4 – AWS & GCP
VPC → Subnets / Route tables (console)
→ shows how your server's network is built
CloudWatch → Alarms → CPU > 80%
→ warns you when the server is too busy
docs/aws-vs-gcp.md
→ table: EC2 = Compute Engine, S3 = Cloud Storage, security group = firewall rules ...
IAM → Users → create a user for your laptop → Access keys
→ keys so your laptop can talk to AWS (needed today and for Terraform)
aws configure
→ saves those keys on your laptop (never in the repo)
python/ec2_report.py:
boto3.client("ec2") → connects Python to the EC2 service
describe_instances() → returns all servers with their state and IP
Commit: "Day 4: AWS notes and boto3 report"

DAY 5 – TERRAFORM
terraform/versions.tf → which provider (AWS) and version to use
terraform/variables.tf → inputs: region, your IP, key name
terraform/main.tf → what to build: Ubuntu image, security group, EC2
terraform/outputs.tf → what to print at the end: the public IP
terraform init → downloads the AWS provider plugin
terraform plan → shows what will be created or changed
terraform apply → builds it in AWS (type yes)
change the EC2 tag, then terraform apply → updates only that change
terraform destroy → deletes everything Terraform created
git status → shows which files will be uploaded: check there is NO .tfstate and NO .tfvars
Commit: "Day 5: EC2 and security group with Terraform"
