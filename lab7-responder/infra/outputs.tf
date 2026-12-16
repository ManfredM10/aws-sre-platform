output "instance_id" {
  value = aws_instance.responder.id
}

output "bucket_name" {
  value = aws_s3_bucket.ansible.bucket
}

output "responder_public_ip" {
  description = "The only IP GCP lets reach Splunk REST (8089)"
  value       = aws_eip.responder.public_ip
}

output "nacl_id" {
  description = "NACL where the responder writes DENY rules"
  value       = local.nacl_id
}
