# TechCorp AWS Terraform Assessment

This project contains Terraform code to deploy a highly-available web application infrastructure on AWS for **TechCorp**.

## 1. Architecture Overview

The Terraform configuration provisions:

- **VPC**
  - CIDR: `10.0.0.0/16`
  - DNS hostnames and DNS support enabled
  - Name tag: `techcorp-vpc`

- **Subnets** across 2 Availability Zones:
  - Public Subnets:
    - `techcorp-public-subnet-1` – `10.0.1.0/24`
    - `techcorp-public-subnet-2` – `10.0.2.0/24`
  - Private Subnets:
    - `techcorp-private-subnet-1` – `10.0.3.0/24`
    - `techcorp-private-subnet-2` – `10.0.4.0/24`

- **Internet & NAT Gateways**
  - 1 Internet Gateway attached to the VPC
  - 2 NAT Gateways (one in each public subnet) to give private subnets outbound internet
  - Public route table → Internet Gateway
  - Private route tables → NAT Gateways

- **Security Groups**
  - **Bastion SG**
    - SSH (22) allowed only from `var.my_ip`
  - **ALB SG**
    - HTTP (80) and HTTPS (443) from anywhere
  - **Web SG**
    - HTTP (80) and HTTPS (443) from anywhere
    - SSH (22) allowed only from Bastion SG
  - **DB SG**
    - PostgreSQL (5432) allowed only from Web SG
    - SSH (22) allowed only from Bastion SG

- **EC2 Instances**
  - **Bastion Host**
    - 1x `t3.micro` in a public subnet
    - Amazon Linux 2
    - Associated Elastic IP
  - **Web Servers**
    - 2x `t3.micro` in private subnets (one in each)
    - Amazon Linux 2
    - Apache installed via user data (`user_data/web_server_setup.sh`)
  - **Database Server**
    - 1x `t3.small` in a private subnet
    - Amazon Linux 2
    - PostgreSQL installed via user data (`user_data/db_server_setup.sh`)

- **Application Load Balancer (ALB)**
  - Internet-facing Application Load Balancer in both public subnets
  - Target group with both web servers (instance targets on port 80)
  - HTTP (80) listener
  - Health checks on `/` (HTTP 200 expected)

- **Outputs**
  - VPC ID
  - Load Balancer DNS name
  - Bastion public IP

---

## 2. Folder Structure

```text
terraform-assessment/
├── main.tf
├── variables.tf
├── outputs.tf
├── terraform.tfvars.example
├── user_data/
│   ├── web_server_setup.sh
│   └── db_server_setup.sh
└── README.md
