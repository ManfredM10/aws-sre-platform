output "vpc_id" {
  description = "ID del muro"
  value       = aws_vpc.lab.id
}

output "subnet_ids" {
  description = "ID de cada calle"
  value       = { for name, s in aws_subnet.this : name => s.id }
}

output "public_route_table_id" {
  description = "ID del letrero público"
  value       = aws_route_table.public.id
}
