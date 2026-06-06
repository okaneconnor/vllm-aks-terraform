resource "helm_release" "vllm" {
  name             = "vllm"
  chart            = "${path.module}/../../charts/vllm"
  namespace        = var.vllm_namespace
  create_namespace = true
  timeout          = 1200

  set_sensitive {
    name  = "apiKey"
    value = var.vllm_api_key
  }
  set {
    name  = "image"
    value = var.vllm_image
  }
  set {
    name  = "model"
    value = var.vllm_model
  }
  set {
    name  = "maxModelLen"
    value = var.vllm_max_model_len
  }

  depends_on = [
    helm_release.nvidia_device_plugin,
    helm_release.ingress_nginx,
  ]
}
