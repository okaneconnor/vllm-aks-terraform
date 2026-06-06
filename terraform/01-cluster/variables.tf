variable "name_prefix" {
  type        = string
  default     = "vllm"
  description = "Prefix for resource names."
}

variable "location" {
  type        = string
  default     = "uksouth"
  description = "Azure region. T4 (NCASv3) quota + capacity must exist here."
}

variable "kubernetes_version" {
  type        = string
  default     = null
  description = "AKS version. null uses the current AKS default for the region."
}

variable "system_node_vm_size" {
  type        = string
  default     = "Standard_D2s_v5"
  description = "Always-on system pool: ingress, KEDA, metrics. Kept small."
}

variable "gpu_vm_size" {
  type        = string
  default     = "Standard_NC4as_T4_v3"
  description = "1x Tesla T4 (16 GB). Cheapest inference-capable GPU on Azure."
}

variable "gpu_min_count" {
  type        = number
  default     = 1
  description = "GPU pool min nodes. 1 for Phase 1 bring-up; set 0 for Phase 2 (scale-to-zero)."
}

variable "gpu_max_count" {
  type    = number
  default = 1
}

variable "tags" {
  type    = map(string)
  default = { project = "vllm-aks-terraform", env = "poc" }
}
