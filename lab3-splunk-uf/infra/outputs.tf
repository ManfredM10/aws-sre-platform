output "instance_id" {
  description = "ID del sensor (Ansible entra por SSM con este ID)"
  value       = aws_instance.sensor.id
}

output "bucket_name" {
  description = "Buzón de Ansible para SSM"
  value       = aws_s3_bucket.ansible.bucket
}

output "sensor_public_ip" {
  description = "Elastic IP fija: es la única que GCP dejará entrar al 9997"
  value       = aws_eip.sensor.public_ip
}
