provider "aws" {
  region = var.aws_region
}

resource "aws_vpc" "peertube_vpc" {
  cidr_block           = "10.0.0.0/16"
  enable_dns_support   = true
  enable_dns_hostnames = true

  tags = {
    Name = "peertube-vpc"
  }
}

resource "aws_subnet" "peertube_subnet" {
  vpc_id                  = aws_vpc.peertube_vpc.id
  cidr_block              = "10.0.1.0/24"
  map_public_ip_on_launch = true
  availability_zone       = "${var.aws_region}a"

  tags = {
    Name = "peertube-subnet"
  }
}

resource "aws_internet_gateway" "peertube_igw" {
  vpc_id = aws_vpc.peertube_vpc.id

  tags = {
    Name = "peertube-igw"
  }
}

resource "aws_route_table" "peertube_rt" {
  vpc_id = aws_vpc.peertube_vpc.id

  route {
    cidr_block = "0.0.0.0/0"
    gateway_id = aws_internet_gateway.peertube_igw.id
  }

  tags = {
    Name = "peertube-rt"
  }
}

resource "aws_route_table_association" "peertube_rta" {
  subnet_id      = aws_subnet.peertube_subnet.id
  route_table_id = aws_route_table.peertube_rt.id
}

resource "aws_security_group" "peertube_sg" {
  name        = "peertube-sg"
  description = "Allow traffic for PeerTube"
  vpc_id      = aws_vpc.peertube_vpc.id

  # SSH access
  ingress {
    from_port   = 22
    to_port     = 22
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  # HTTP access
  ingress {
    from_port   = 80
    to_port     = 80
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  # HTTPS access (commented out as we're not using it initially)
  # ingress {
  #   from_port   = 443
  #   to_port     = 443
  #   protocol    = "tcp"
  #   cidr_blocks = ["0.0.0.0/0"]
  # }

  # Live streaming port
  ingress {
    from_port   = 1935
    to_port     = 1935
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  # Allow all outbound traffic
  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = {
    Name = "peertube-sg"
  }
}

# an EC2 instance for PeerTube
resource "aws_instance" "peertube_instance" {
  ami                    = var.ami_id
  instance_type          = var.instance_type
  subnet_id              = aws_subnet.peertube_subnet.id
  vpc_security_group_ids = [aws_security_group.peertube_sg.id]
  key_name               = var.key_name

  root_block_device {
    volume_size = 30
    volume_type = "gp2"
  }

  tags = {
    Name = "peertube-server"
  }

  # deployment script
  provisioner "file" {
    source      = "${path.module}/deploy_peertube.sh"
    destination = "/home/ubuntu/deploy_peertube.sh"

    connection {
      type        = "ssh"
      user        = "ubuntu"
      private_key = file(var.private_key_path)
      host        = self.public_ip
    }
  }

  # Make the script executable and run it
  provisioner "remote-exec" {
    inline = [
      "chmod +x /home/ubuntu/deploy_peertube.sh",
      "sudo /home/ubuntu/deploy_peertube.sh ${self.public_ip} ${var.admin_email}"
    ]

    connection {
      type        = "ssh"
      user        = "ubuntu"
      private_key = file(var.private_key_path)
      host        = self.public_ip
    }
  }
}

# Output the instance's public IP
output "peertube_public_ip" {
  value = aws_instance.peertube_instance.public_ip
}

output "peertube_url" {
  value = "http://${aws_instance.peertube_instance.public_ip}"
}