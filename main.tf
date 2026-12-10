provider "aws" {
  region = var.region
}

# ==============================================================================
# 1. SECURITY GROUPS Y REGLAS (igual que Taller 17)
# ==============================================================================
resource "aws_security_group" "sg_ec2" {
  name        = "mi-sg-prueba-ec2-kp"
  description = "Security group para instancias EC2 del taller de prueba"
  vpc_id      = var.vpc_id

  tags = {
    Name = "mi-sg-prueba-ec2-kp"
  }
}

resource "aws_security_group" "sg_alb" {
  name        = "mi-sg-prueba-alb-kp"
  description = "Security group para el Application Load Balancer"
  vpc_id      = var.vpc_id

  tags = {
    Name = "mi-sg-prueba-alb-kp"
  }
}

# --- Reglas de ENTRADA - SG ELB ---
resource "aws_vpc_security_group_ingress_rule" "alb_entrada_http" {
  security_group_id = aws_security_group.sg_alb.id
  ip_protocol       = "tcp"
  from_port         = 80
  to_port           = 80
  cidr_ipv4         = "0.0.0.0/0"
}

# --- Reglas de SALIDA - SG ELB ---
resource "aws_vpc_security_group_egress_rule" "alb_salida_ec2" {
  security_group_id            = aws_security_group.sg_alb.id
  ip_protocol                  = "tcp"
  from_port                    = 80
  to_port                      = 80
  referenced_security_group_id = aws_security_group.sg_ec2.id
}

# --- Reglas de ENTRADA - SG EC2 ---
resource "aws_vpc_security_group_ingress_rule" "ec2_entrada_http_desde_alb" {
  security_group_id            = aws_security_group.sg_ec2.id
  ip_protocol                  = "tcp"
  from_port                    = 80
  to_port                      = 80
  referenced_security_group_id = aws_security_group.sg_alb.id
}

resource "aws_vpc_security_group_ingress_rule" "ec2_entrada_ssh" {
  security_group_id = aws_security_group.sg_ec2.id
  ip_protocol       = "tcp"
  from_port         = 22
  to_port           = 22
  cidr_ipv4         = "0.0.0.0/0"
}

# --- Reglas de SALIDA - SG EC2 ---
resource "aws_vpc_security_group_egress_rule" "ec2_salida_internet" {
  security_group_id = aws_security_group.sg_ec2.id
  ip_protocol       = "-1"
  cidr_ipv4         = "0.0.0.0/0"
}

# ==============================================================================
# 2. APPLICATION LOAD BALANCER (igual que Taller 17)
# ==============================================================================
resource "aws_lb" "alb" {
  name               = "alb-prueba-kp"
  internal           = false
  load_balancer_type = "application"
  ip_address_type    = "ipv4"
  security_groups    = [aws_security_group.sg_alb.id]
  subnets            = ["subnet-067cc818a55b87b47", "subnet-087f486189810f184", "subnet-08923e9f24d3f6747", "subnet-0d4b459e1b32d4111", "subnet-04d08b3be3a849c04", "subnet-0d6e03ef15c41f8aa"]

  tags = {
    Name = "alb-prueba-kp"
  }
}

# ==============================================================================
# 3. TARGET GROUP Y ASOCIACION DE INSTANCIAS (igual que Taller 17)
# ==============================================================================
resource "aws_lb_target_group" "tg_general" {
  name                          = "tg-prueba-general-kp"
  port                          = 80
  protocol                      = "HTTP"
  protocol_version              = "HTTP1"
  target_type                   = "instance"
  vpc_id                        = var.vpc_id
  load_balancing_algorithm_type = "round_robin"

  health_check {
    enabled             = true
    protocol            = "HTTP"
    port                = "80"
    path                = "/"
    healthy_threshold   = 2
    unhealthy_threshold = 2
    timeout             = 5
    interval            = 30
    matcher             = "200"
  }

  tags = {
    Name = "tg-prueba-general-kp"
  }
}

resource "aws_lb_target_group_attachment" "attach_general" {
  count            = var.cantidad_instancias
  target_group_arn = aws_lb_target_group.tg_general.arn
  target_id        = aws_instance.web[count.index].id
  port             = 80
}

# ==============================================================================
# 4. LISTENER DEL ALB (igual que Taller 17)
# ==============================================================================
resource "aws_lb_listener" "http" {
  load_balancer_arn = aws_lb.alb.arn
  port              = 80
  protocol          = "HTTP"

  default_action {
    type             = "forward"
    target_group_arn = aws_lb_target_group.tg_general.arn
  }
}

# ==============================================================================
# 5. INSTANCIAS EC2 CON USER DATA (GitHub + reemplazo dinamico)
# ==============================================================================
resource "aws_instance" "web" {
  count                  = var.cantidad_instancias
  ami                    = var.ami_id
  instance_type          = var.tipo_instancia
  key_name               = var.nombre_llave
  vpc_security_group_ids = [aws_security_group.sg_ec2.id]

  user_data = <<-EOT
    #!/bin/bash
    dnf update -y
    dnf install -y httpd git
    systemctl enable --now httpd

    # Declarar las variables (igual que Taller 17)
    IP=$(hostname -I)
    USUARIO=$(whoami)
    HOSTNAME=$(hostname)
    FECHA=$(date)

    # Clonar el repositorio de GitHub y publicar en /var/www/html/
    git clone https://github.com/KevinPozo/aws-academy-we.git /tmp/web
    cp -r /tmp/web/* /var/www/html/

    # Reemplazar los marcadores del index.html por los valores reales de la instancia
    sed -i "s/\$(hostname)/$HOSTNAME/g" /var/www/html/index.html
    sed -i "s/\$(ip)/$IP/g" /var/www/html/index.html
    sed -i "s/\$(whoami)/$USUARIO/g" /var/www/html/index.html
    sed -i "s/\$(date)/$FECHA/g" /var/www/html/index.html
  EOT
  tags = {
    Name = "instancia-prueba-${count.index + 1}"
  }
}
