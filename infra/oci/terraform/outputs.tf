output "availability_domain" {
  description = "Availability Domain selecionado para a instância e volume"
  value       = local.ad_name
}

output "instance_ocid" {
  description = "OCID da VM Ampere A1"
  value       = oci_core_instance.app.id
}

output "instance_public_ip" {
  description = "IP público da VM para DNS e acesso SSH/HTTPS"
  value       = oci_core_instance.app.public_ip
}

output "ssh_command" {
  description = "Comando SSH para conectar na VM"
  value       = "ssh -i ~/.ssh/id_ed25519 ubuntu@${oci_core_instance.app.public_ip}"
}

output "backup_bucket_name" {
  description = "Bucket Object Storage para backups do PostgreSQL"
  value       = oci_objectstorage_bucket.backups.name
}

output "object_storage_namespace" {
  description = "Namespace Object Storage da tenancy OCI"
  value       = data.oci_objectstorage_namespace.ns.namespace
}
