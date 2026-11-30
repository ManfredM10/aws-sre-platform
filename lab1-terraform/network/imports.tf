# Adoptar la red creada a mano en la Semana 1 (no crea nada nuevo)
import {
  to = aws_vpc.lab
  id = "vpc-0a232d594eec69535"
}
import {
  to = aws_subnet.this["pub-a"]
  id = "subnet-0ee3f2a4cebdf592f"
}
import {
  to = aws_subnet.this["pub-b"]
  id = "subnet-0debeffc950432537"
}
import {
  to = aws_subnet.this["priv-a"]
  id = "subnet-0013153cb764e498a"
}
import {
  to = aws_subnet.this["priv-b"]
  id = "subnet-071a9fd684c3367f5"
}
import {
  to = aws_internet_gateway.lab
  id = "igw-031d1e85ecdb8b036"
}
import {
  to = aws_route_table.public
  id = "rtb-03fe8dd2ee4aa0d68"
}
import {
  to = aws_route_table_association.public["pub-a"]
  id = "subnet-0ee3f2a4cebdf592f/rtb-03fe8dd2ee4aa0d68"
}
import {
  to = aws_route_table_association.public["pub-b"]
  id = "subnet-0debeffc950432537/rtb-03fe8dd2ee4aa0d68"
}
