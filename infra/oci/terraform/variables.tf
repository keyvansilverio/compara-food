variable "compartment_ocid" {
  description = "OCID do compartment (ou tenancy OCID raiz) onde os recursos Always Free serão criados"
  type        = string
}

variable "region" {
  description = "Região OCI Home Region (ex: us-ashburn-1, sa-saopaulo-1)"
  type        = string
  default     = "us-ashburn-1"
}

variable "config_file_profile" {
  description = "Nome do profile em ~/.oci/config criado via oci session authenticate ou oci setup config"
  type        = string
  default     = "compara-food"
}

variable "auth_type" {
  description = "Modo de autenticação do provider OCI: SecurityToken (oci session authenticate) ou ApiKey"
  type        = string
  default     = "SecurityToken"
}

variable "project_name" {
  description = "Prefixo identificador dos recursos do Compara Food"
  type        = string
  default     = "compara-food"
}

variable "deployment_mode" {
  description = "Topologia Always Free: micro_dual (2x VM.Standard.E2.1.Micro) ou ampere_single (1x VM.Standard.A1.Flex)"
  type        = string
  default     = "micro_dual"

  validation {
    condition     = contains(["micro_dual", "ampere_single"], var.deployment_mode)
    error_message = "deployment_mode deve ser 'micro_dual' ou 'ampere_single'."
  }
}

variable "availability_domain_index" {
  description = "Índice do Availability Domain na região (0, 1 ou 2)"
  type        = number
  default     = 1
}

variable "instance_ocpus" {
  description = "Quantidade de OCPUs Ampere A1 quando deployment_mode = ampere_single"
  type        = number
  default     = 2
}

variable "instance_memory_in_gbs" {
  description = "Memória RAM em GB para Ampere A1 quando deployment_mode = ampere_single"
  type        = number
  default     = 12
}

variable "boot_volume_size_in_gbs" {
  description = "Tamanho do Boot Volume da app-vm (ou VM única) em GB (mínimo 50 GB)"
  type        = number
  default     = 50
}

variable "data_boot_volume_size_in_gbs" {
  description = "Tamanho do Boot Volume da data-vm em GB no modo micro_dual (100 + 50 = 150 GB <= 200 GB Always Free)"
  type        = number
  default     = 100
}

variable "data_volume_size_in_gbs" {
  description = "Tamanho do Block Volume dedicado /data/postgres em GB quando deployment_mode = ampere_single"
  type        = number
  default     = 100
}

variable "ssh_public_key_path" {
  description = "Caminho da chave pública SSH autorizada nas VMs"
  type        = string
  default     = "~/.ssh/id_ed25519.pub"
}

variable "ssh_allowed_cidr" {
  description = "Bloco CIDR permitido para acesso SSH (substitua pelo seu IP público /32 no terraform.tfvars)"
  type        = string
  default     = "203.0.113.0/32"
}
