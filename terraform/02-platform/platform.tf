resource "helm_release" "ingress_nginx" {
  name             = "ingress-nginx"
  repository       = "https://kubernetes.github.io/ingress-nginx"
  chart            = "ingress-nginx"
  version          = "4.11.3"
  namespace        = "ingress-nginx"
  create_namespace = true
}

resource "helm_release" "nvidia_device_plugin" {
  name       = "nvidia-device-plugin"
  repository = "https://nvidia.github.io/k8s-device-plugin"
  chart      = "nvidia-device-plugin"
  version    = "0.19.2"
  namespace  = "kube-system"

  values = [
    yamlencode({
      nodeSelector = { workload = "gpu" }
      affinity = {
        nodeAffinity = {
          requiredDuringSchedulingIgnoredDuringExecution = {
            nodeSelectorTerms = [
              {
                matchExpressions = [
                  {
                    key      = "kubernetes.azure.com/accelerator"
                    operator = "In"
                    values   = ["nvidia"]
                  }
                ]
              }
            ]
          }
        }
      }
      tolerations = [
        {
          key      = "nvidia.com/gpu"
          operator = "Exists"
          effect   = "NoSchedule"
        }
      ]
    })
  ]
}

resource "helm_release" "keda" {
  name             = "keda"
  repository       = "https://kedacore.github.io/charts"
  chart            = "keda"
  version          = "2.15.1"
  namespace        = "keda"
  create_namespace = true
}

resource "helm_release" "keda_http_addon" {
  name       = "keda-http-add-on"
  repository = "https://kedacore.github.io/charts"
  chart      = "keda-add-ons-http"
  version    = "0.14.1"
  namespace  = "keda"

  values = [
    yamlencode({
      interceptor = {
        replicas = {
          min = 1
          max = 1
        }
      }
      scaler = {
        replicas = 1
      }
    })
  ]

  depends_on = [helm_release.keda]
}
