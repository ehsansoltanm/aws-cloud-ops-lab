output "public_ip" {
  value = aws_instance.server.public_ip
}

output "website_url" {
  value = "http://${aws_instance.server.public_ip}"
}

output "bucket_name" {
  value = aws_s3_bucket.backups.bucket
}
