output "instance_id" {
  description = "ID de la casa (Ansible la busca por este ID, no por IP)"
  value       = aws_instance.node.id
}

output "bucket_name" {
  description = "Buzón para el transporte de archivos de Ansible por SSM"
  value       = aws_s3_bucket.ansible.bucket
}

output "ami_id" {
  description = "Imagen de Ubuntu usada"
  value       = aws_instance.node.ami
}
