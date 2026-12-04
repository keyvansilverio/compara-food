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

variable "availability_domain_index" {
  description = "Índice do Availability Domain na região (0, 1 ou 2)"
  type        = number
  default     = 0
}

variable "instance_ocpus" {
  description = "Quantidade de OCPUs Ampere A1 (Always Free: 2 a 4 OCPUs dependendo da cota da conta)"
  type        = number
  default     = 2
}

variable "instance_memory_in_gbs" {
  description = "Memória RAM em GB para Ampere A1 (Always Free: 12 a 24 GB dependendo da cota da conta)"
  type        = number
  default     = 12
}

variable "boot_volume_size_in_gbs" {
  description = "Tamanho do Boot Volume em GB (mínimo 50 GB; somado ao bloco de dados <= 200 GB Always Free)"
  type        = number
  default     = 50
}

variable "data_volume_size_in_gbs" {
  description = "Tamanho do Block Volume /data/postgres em GB (50 + 100 = 150 GB <= 200 GB Always Free)"
  type        = number
  default     = 100
}

variable "ssh_public_key_path" {
  description = "Caminho da chave pública SSH autorizada na VM"
  type        = string
  default     = "~/.ssh/id_ed25519.pub"
}

variable "ssh_allowed_cidr" {
  description = "Bloco CIDR permitido para acesso SSH (recomenda-se restringir ao seu IP público /32)"
  type        = string
  default     = "0.0.0.0/0"
}
