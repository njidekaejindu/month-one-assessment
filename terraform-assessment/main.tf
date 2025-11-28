########################################
# Terraform & Provider Configuration
########################################

terraform {
  required_version = ">= 1.5.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
  }
}

provider "aws" {
  region = var.region
}

########################################
# Data Sources
########################################

# Get available AZs in the chosen region
data "aws_availability_zones" "available" {
  state = "available"
}

# Latest Amazon Linux 2 AMI (we will use this later for EC2 instances)
data "aws_ami" "amazon_linux_2" {
  most_recent = true

  owners = ["amazon"]

  filter {
    name   = "name"
    values = ["amzn2-ami-hvm-*-x86_64-gp2"]
  }

  filter {
    name   = "virtualization-type"
    values = ["hvm"]
  }
}

########################################
# VPC
########################################

resource "aws_vpc" "techcorp" {
  cidr_block           = var.vpc_cidr
  enable_dns_hostnames = true
  enable_dns_support   = true

  tags = {
    Name = "techcorp-vpc"
  }
}

########################################
# Subnets (Public & Private)
########################################

# Public subnets in two AZs
resource "aws_subnet" "public" {
  for_each = {
    "1" = {
      cidr     = var.public_subnet_1_cidr
      az_index = 0
    }
    "2" = {
      cidr     = var.public_subnet_2_cidr
      az_index = 1
    }
  }

  vpc_id                  = aws_vpc.techcorp.id
  cidr_block              = each.value.cidr
  availability_zone       = data.aws_availability_zones.available.names[each.value.az_index]
  map_public_ip_on_launch = true

  tags = {
    Name = "techcorp-public-subnet-${each.key}"
  }
}

# Private subnets in two AZs
resource "aws_subnet" "private" {
  for_each = {
    "1" = {
      cidr     = var.private_subnet_1_cidr
      az_index = 0
    }
    "2" = {
      cidr     = var.private_subnet_2_cidr
      az_index = 1
    }
  }

  vpc_id            = aws_vpc.techcorp.id
  cidr_block        = each.value.cidr
  availability_zone = data.aws_availability_zones.available.names[each.value.az_index]

  tags = {
    Name = "techcorp-private-subnet-${each.key}"
  }
}

########################################
# Internet Gateway & NAT Gateways
########################################

# Internet Gateway attached to the VPC
resource "aws_internet_gateway" "igw" {
  vpc_id = aws_vpc.techcorp.id

  tags = {
    Name = "techcorp-igw"
  }
}

# Elastic IPs for NAT gateways (one per public subnet)
resource "aws_eip" "nat" {
  for_each = aws_subnet.public

  domain = "vpc"

  # Make sure IGW is created first
  depends_on = [aws_internet_gateway.igw]

  tags = {
    Name = "techcorp-nat-eip-${each.key}"
  }
}

# NAT Gateways in public subnets
resource "aws_nat_gateway" "nat" {
  for_each = aws_subnet.public

  allocation_id = aws_eip.nat[each.key].id
  subnet_id     = each.value.id

  tags = {
    Name = "techcorp-nat-${each.key}"
  }
}

########################################
# Route Tables
########################################

# Public route table (internet via IGW)
resource "aws_route_table" "public" {
  vpc_id = aws_vpc.techcorp.id

  route {
    cidr_block = "0.0.0.0/0"
    gateway_id = aws_internet_gateway.igw.id
  }

  tags = {
    Name = "techcorp-public-rt"
  }
}

# Associate all public subnets with the public route table
resource "aws_route_table_association" "public_assoc" {
  for_each       = aws_subnet.public
  subnet_id      = each.value.id
  route_table_id = aws_route_table.public.id
}

# Private route tables (internet via NAT gateway in same AZ)
resource "aws_route_table" "private" {
  for_each = aws_subnet.private

  vpc_id = aws_vpc.techcorp.id

  route {
    cidr_block     = "0.0.0.0/0"
    nat_gateway_id = aws_nat_gateway.nat[each.key].id
  }

  tags = {
    Name = "techcorp-private-rt-${each.key}"
  }
}

# Associate each private subnet with its private route table
resource "aws_route_table_association" "private_assoc" {
  for_each       = aws_subnet.private
  subnet_id      = each.value.id
  route_table_id = aws_route_table.private[each.key].id
}

########################################
# Security Groups
########################################

# Bastion Security Group – SSH only from your IP
resource "aws_security_group" "bastion" {
  name        = "techcorp-bastion-sg"
  description = "Bastion host SSH access"
  vpc_id      = aws_vpc.techcorp.id

  # SSH from your IP (var.my_ip, like 41.x.x.x/32)
  ingress {
    description = "SSH from my IP"
    from_port   = 22
    to_port     = 22
    protocol    = "tcp"
    cidr_blocks = [var.my_ip]
  }

  # Allow all outbound
  egress {
    description = "All outbound"
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = {
    Name = "techcorp-bastion-sg"
  }
}

# ALB Security Group – HTTP/HTTPS from anywhere
resource "aws_security_group" "alb" {
  name        = "techcorp-alb-sg"
  description = "ALB security group"
  vpc_id      = aws_vpc.techcorp.id

  ingress {
    description = "HTTP from anywhere"
    from_port   = 80
    to_port     = 80
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  ingress {
    description = "HTTPS from anywhere"
    from_port   = 443
    to_port     = 443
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

  tags = {
    Name = "techcorp-alb-sg"
  }
}

# Web Security Group – HTTP/HTTPS from anywhere, SSH from Bastion
resource "aws_security_group" "web" {
  name        = "techcorp-web-sg"
  description = "Web server security group"
  vpc_id      = aws_vpc.techcorp.id

  # HTTP from anywhere
  ingress {
    description = "HTTP from anywhere"
    from_port   = 80
    to_port     = 80
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  # HTTPS from anywhere
  ingress {
    description = "HTTPS from anywhere"
    from_port   = 443
    to_port     = 443
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  # SSH only from Bastion SG
  ingress {
    description     = "SSH from Bastion"
    from_port       = 22
    to_port         = 22
    protocol        = "tcp"
    security_groups = [aws_security_group.bastion.id]
  }

  egress {
    description = "All outbound"
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = {
    Name = "techcorp-web-sg"
  }
}

# Database Security Group – Postgres from Web, SSH from Bastion
resource "aws_security_group" "db" {
  name        = "techcorp-db-sg"
  description = "DB security group"
  vpc_id      = aws_vpc.techcorp.id

  # Postgres (5432) from web security group
  ingress {
    description     = "Postgres from Web SG"
    from_port       = 5432
    to_port         = 5432
    protocol        = "tcp"
    security_groups = [aws_security_group.web.id]
  }

  # SSH from Bastion
  ingress {
    description     = "SSH from Bastion"
    from_port       = 22
    to_port         = 22
    protocol        = "tcp"
    security_groups = [aws_security_group.bastion.id]
  }

  egress {
    description = "All outbound"
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = {
    Name = "techcorp-db-sg"
  }
}

########################################
# EC2 Instances
########################################

# Bastion Host in public subnet 1
resource "aws_instance" "bastion" {
  ami                    = data.aws_ami.amazon_linux_2.id
  instance_type          = var.bastion_instance_type
  subnet_id              = aws_subnet.public["1"].id
  vpc_security_group_ids = [aws_security_group.bastion.id]
  key_name               = var.key_name

  # We'll attach an Elastic IP, so no auto public IP
  associate_public_ip_address = false

  tags = {
    Name = "techcorp-bastion"
  }
}

# Elastic IP for Bastion
resource "aws_eip" "bastion" {
  domain   = "vpc"
  instance = aws_instance.bastion.id

  tags = {
    Name = "techcorp-bastion-eip"
  }
}

# Web servers (one in each private subnet)
resource "aws_instance" "web" {
  for_each = aws_subnet.private

  ami                    = data.aws_ami.amazon_linux_2.id
  instance_type          = var.web_instance_type
  subnet_id              = each.value.id
  vpc_security_group_ids = [aws_security_group.web.id]
  key_name               = var.key_name

  associate_public_ip_address = false

  # Install Apache via user data script (we'll fill this script later)
  user_data = file("${path.module}/user_data/web_server_setup.sh")

  tags = {
    Name = "techcorp-web-${each.key}"
  }
}

# Database server in first private subnet
resource "aws_instance" "db" {
  ami                    = data.aws_ami.amazon_linux_2.id
  instance_type          = var.db_instance_type
  subnet_id              = aws_subnet.private["1"].id
  vpc_security_group_ids = [aws_security_group.db.id]
  key_name               = var.key_name

  associate_public_ip_address = false

  # Install Postgres via user data script (we'll fill this script later)
  user_data = file("${path.module}/user_data/db_server_setup.sh")

  tags = {
    Name = "techcorp-db"
  }
}

########################################
# Application Load Balancer
########################################

resource "aws_lb" "app" {
  name               = "techcorp-alb"
  load_balancer_type = "application"
  internal           = false

  security_groups = [aws_security_group.alb.id]
  subnets         = [for s in aws_subnet.public : s.id]

  tags = {
    Name = "techcorp-alb"
  }
}

resource "aws_lb_target_group" "web_tg" {
  name     = "techcorp-web-tg"
  port     = 80
  protocol = "HTTP"
  vpc_id   = aws_vpc.techcorp.id

  target_type = "instance"

  health_check {
    enabled             = true
    interval            = 30
    path                = "/"
    port                = "traffic-port"
    protocol            = "HTTP"
    healthy_threshold   = 3
    unhealthy_threshold = 3
    timeout             = 5
    matcher             = "200"
  }

  tags = {
    Name = "techcorp-web-tg"
  }
}

# Attach both web instances to the target group
resource "aws_lb_target_group_attachment" "web" {
  for_each = aws_instance.web

  target_group_arn = aws_lb_target_group.web_tg.arn
  target_id        = each.value.id
  port             = 80
}

resource "aws_lb_listener" "http" {
  load_balancer_arn = aws_lb.app.arn
  port              = 80
  protocol          = "HTTP"

  default_action {
    type             = "forward"
    target_group_arn = aws_lb_target_group.web_tg.arn
  }
}
