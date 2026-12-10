variable "instance_type" {
  description = "EC2 size (free tier)"
  type        = string
  default     = "t3.micro"
}

variable "key_name" {
  description = "Name of the EC2 key pair for SSH"
  type        = string
  default     = "lab-key"
}

variable "my_ip" {
  description = "My home IP with /32 - only this IP can use SSH"
  type        = string
}
