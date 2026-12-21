resource "kubernetes_namespace" "argo" {
  metadata { name = "argocd" }
}
resource "kubernetes_namespace" "notes" {
  metadata { name = "notes" }
}
resource "helm_release" "argo" {
  name       = "argocd"
  repository = "https://argoproj.github.io/argo-helm"
  chart      = "argo-cd"
  version    = "10.20.12"
  namespace  = kubernetes_namespace.argo.metadata[0].name
  values     = [file("${path.module}/values.yaml")]
  timeout    = 900
  wait       = true
}
resource "helm_release" "applications" {
  name       = "lesson-9-apps"
  chart      = "${path.module}/charts"
  namespace  = kubernetes_namespace.argo.metadata[0].name
  depends_on = [helm_release.argo, kubernetes_namespace.notes]
}
