variable "resource_group_name" {
  type        = string
  description = "From 01-cluster output `resource_group_name`."
}

variable "cluster_name" {
  type        = string
  description = "From 01-cluster output `cluster_name`."
}

variable "vllm_namespace" {
  type    = string
  default = "vllm"
}

variable "vllm_image" {
  type        = string
  default     = "vllm/vllm-openai:latest"
  description = "Pin a specific tag (e.g. v0.6.x) for reproducibility before a real apply."
}

variable "vllm_model" {
  type        = string
  default     = "Qwen/Qwen2.5-7B-Instruct-AWQ"
  description = "HuggingFace model id. AWQ 4-bit fits a 16 GB T4 with KV-cache headroom."
}

variable "vllm_max_model_len" {
  type    = number
  default = 8192
}

variable "vllm_api_key" {
  type        = string
  sensitive   = true
  description = "Bearer token clients must send (Authorization: Bearer <key>)."
}
