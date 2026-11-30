# ─────────────── Los tres guardias (sin reglas adentro: cada regla es su propia pieza) ───────────────
resource "aws_security_group" "alb" {
  name        = "sre-alb"
  description = "recepcionista: web desde internet"
  vpc_id      = aws_vpc.lab.id
}

resource "aws_security_group" "app" {
  name        = "sre-app"
  description = "comedor: 5000 solo desde el recepcionista"
  vpc_id      = aws_vpc.lab.id
}

resource "aws_security_group" "db" {
  name        = "sre-db"
  description = "bodega: 5432 solo desde el comedor"
  vpc_id      = aws_vpc.lab.id
}

# ─────────────── Reglas de ENTRADA: la cadena de confianza internet → alb → app → db ───────────────
resource "aws_vpc_security_group_ingress_rule" "alb_http_from_internet" {
  security_group_id = aws_security_group.alb.id
  ip_protocol       = "tcp"
  from_port         = 80
  to_port           = 80
  cidr_ipv4         = "0.0.0.0/0" # cualquiera de internet
}

resource "aws_vpc_security_group_ingress_rule" "app_5000_from_alb" {
  security_group_id            = aws_security_group.app.id
  ip_protocol                  = "tcp"
  from_port                    = 5000
  to_port                      = 5000
  referenced_security_group_id = aws_security_group.alb.id # solo quien venga del recepcionista
}

resource "aws_vpc_security_group_ingress_rule" "db_5432_from_app" {
  security_group_id            = aws_security_group.db.id
  ip_protocol                  = "tcp"
  from_port                    = 5432
  to_port                      = 5432
  referenced_security_group_id = aws_security_group.app.id # solo quien venga del comedor
}

# ─────────────── Reglas de SALIDA: la que AWS pone sola, ahora escrita explícitamente ───────────────
resource "aws_vpc_security_group_egress_rule" "alb_all_out" {
  security_group_id = aws_security_group.alb.id
  ip_protocol       = "-1" # todos los protocolos y puertos
  cidr_ipv4         = "0.0.0.0/0"
}

resource "aws_vpc_security_group_egress_rule" "app_all_out" {
  security_group_id = aws_security_group.app.id
  ip_protocol       = "-1"
  cidr_ipv4         = "0.0.0.0/0"
}

resource "aws_vpc_security_group_egress_rule" "db_all_out" {
  security_group_id = aws_security_group.db.id
  ip_protocol       = "-1"
  cidr_ipv4         = "0.0.0.0/0"
}
