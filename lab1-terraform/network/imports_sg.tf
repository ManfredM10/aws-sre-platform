# Adoptar los guardias y sus reglas (no crea nada nuevo)
import {
  to = aws_security_group.alb
  id = "sg-05973b432cf319144"
}
import {
  to = aws_security_group.app
  id = "sg-00eea3b2553a94f44"
}
import {
  to = aws_security_group.db
  id = "sg-0f9d889a5221ccb6b"
}
import {
  to = aws_vpc_security_group_ingress_rule.alb_http_from_internet
  id = "sgr-00df11a6349bf49a7"
}
import {
  to = aws_vpc_security_group_ingress_rule.app_5000_from_alb
  id = "sgr-047ff0b6f18ced5a6"
}
import {
  to = aws_vpc_security_group_ingress_rule.db_5432_from_app
  id = "sgr-0876ff4467e300e5e"
}
import {
  to = aws_vpc_security_group_egress_rule.alb_all_out
  id = "sgr-0e26a30a583fe038f"
}
import {
  to = aws_vpc_security_group_egress_rule.app_all_out
  id = "sgr-043da223a0220442a"
}
import {
  to = aws_vpc_security_group_egress_rule.db_all_out
  id = "sgr-04d8323e85ab5818f"
}
