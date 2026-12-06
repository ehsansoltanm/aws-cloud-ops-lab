output "public_ip" {
  description = "Public IP of the Terraform server"
  value       = aws_instance.lab_tf.public_ip
}

output "ssh_command" {
  description = "Command to log in with SSH"
  value       = "ssh -i lab-key.pem ubuntu@${aws_instance.lab_tf.public_ip}"
}
