output "availability_domain" {
  description = "Availability Domain selecionado para as instâncias e volume"
  value       = local.ad_name
}

output "deployment_mode" {
  description = "Modo de deploy ativo (micro_dual ou ampere_single)"
  value       = var.deployment_mode
}

output "app_public_ip" {
  description = "IP público da VM de aplicação (Caddy + API + Worker)"
  value       = var.deployment_mode == "micro_dual" ? oci_core_instance.app_micro[0].public_ip : oci_core_instance.app[0].public_ip
}

output "app_private_ip" {
  description = "IP privado na VCN da VM de aplicação"
  value       = var.deployment_mode == "micro_dual" ? oci_core_instance.app_micro[0].private_ip : oci_core_instance.app[0].private_ip
}

output "data_public_ip" {
  description = "IP público da VM de dados (SSH / manutenção)"
  value       = var.deployment_mode == "micro_dual" ? oci_core_instance.data_micro[0].public_ip : oci_core_instance.app[0].public_ip
}

output "data_private_ip" {
  description = "IP privado na VCN da VM de dados (PostGIS + Redis)"
  value       = var.deployment_mode == "micro_dual" ? oci_core_instance.data_micro[0].private_ip : oci_core_instance.app[0].private_ip
}

output "ssh_app_command" {
  description = "Comando SSH para conectar na VM de aplicação"
  value       = "ssh -i ~/.ssh/id_ed25519 ubuntu@${var.deployment_mode == "micro_dual" ? oci_core_instance.app_micro[0].public_ip : oci_core_instance.app[0].public_ip}"
}

output "ssh_data_command" {
  description = "Comando SSH para conectar na VM de dados"
  value       = "ssh -i ~/.ssh/id_ed25519 ubuntu@${var.deployment_mode == "micro_dual" ? oci_core_instance.data_micro[0].public_ip : oci_core_instance.app[0].public_ip}"
}

output "backup_bucket_name" {
  description = "Bucket Object Storage para backups do PostgreSQL"
  value       = oci_objectstorage_bucket.backups.name
}

output "object_storage_namespace" {
  description = "Namespace Object Storage da tenancy OCI"
  value       = data.oci_objectstorage_namespace.ns.namespace
}
