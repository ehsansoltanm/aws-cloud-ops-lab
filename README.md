I built a hands-on AWS + Linux lab to practise real system administration, step by step.

What I did:
• Launched and secured an Ubuntu server on AWS EC2 (security group, ufw firewall, SSH only from my IP)
• Automated health checks and backups with Bash and Python, scheduled with cron
• Gave the server access to S3 with an IAM role, with no access keys stored on the server
• Built the same infrastructure as code with Terraform (plan, apply, destroy)
• Set up monitoring with Docker Compose: Prometheus, node_exporter and Grafana
• The dashboard showed the disk at 75%, so I resized the EBS volume online (growpart + resize2fs)

Everything is documented, including the commands, the mistakes and how I fixed them:
https://github.com/ehsansoltanm/aws-cloud-ops-lab

Next: more AWS and GCP practice.

#Linux #AWS #Terraform #Docker #Prometheus #Grafana #SysAdmin
