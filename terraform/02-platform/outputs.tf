output "ingress_ip_command" {
  value       = "kubectl get ingress -n ${var.vllm_namespace} vllm -o jsonpath='{.status.loadBalancer.ingress[0].ip}'"
  description = "Run once ingress-nginx has been assigned an external IP."
}

output "smoke_test" {
  value       = "curl http://<INGRESS_IP>/v1/chat/completions -H 'Authorization: Bearer <API_KEY>' -H 'Content-Type: application/json' -d '{\"model\":\"${var.vllm_model}\",\"messages\":[{\"role\":\"user\",\"content\":\"hello\"}]}'"
  description = "Smoke test against the OpenAI-compatible endpoint."
}
