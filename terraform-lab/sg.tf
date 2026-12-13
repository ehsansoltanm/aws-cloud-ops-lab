data "aws_vpc" "default" {
  default = true
}

resource "aws_security_group" "server" {
  name        = "tf-lab-server-sg"
  description = "tf-lab: HTTP in, all out. No SSH, use Session Manager"
  vpc_id      = data.aws_vpc.default.id

  ingress {
    description = "HTTP from anywhere"
    from_port   = 80
    to_port     = 80
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  egress {
    description = "All outbound"
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }
}
