output "instancias_ids" {
  value = aws_instance.web[*].id
}

output "instancias_public_ip" {
  value = aws_instance.web[*].public_ip
}
