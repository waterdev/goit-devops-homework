resource "kubernetes_namespace" "jenkins" {
  metadata { name = "jenkins" }
}
resource "kubernetes_service_account" "agent" {
  metadata {
    name      = "jenkins-agent"
    namespace = kubernetes_namespace.jenkins.metadata[0].name
  }
}
resource "kubernetes_storage_class" "gp3" {
  metadata { name = "lesson-9-gp3" }
  storage_provisioner = "ebs.csi.aws.com"
  reclaim_policy      = "Delete"
  volume_binding_mode = "WaitForFirstConsumer"
  parameters          = { type = "gp3", encrypted = "true" }
}
locals {
  pipeline   = replace(replace(file("${path.module}/../../Jenkinsfile"), "__ECR_REPOSITORY__", var.ecr_repository), "__AWS_REGION__", var.aws_region)
  job_script = <<-GROOVY
    pipelineJob('django-ci') {
      definition {
        cps {
          script(new String('${base64encode(local.pipeline)}'.decodeBase64(), 'UTF-8'))
          sandbox(true)
        }
      }
      triggers { cron('H/10 * * * *') }
    }
  GROOVY
}
resource "helm_release" "jenkins" {
  name       = "jenkins"
  repository = "https://charts.jenkins.io"
  chart      = "jenkins"
  version    = "5.15.20"
  namespace  = kubernetes_namespace.jenkins.metadata[0].name
  values = [
    file("${path.module}/values.yaml"),
    yamlencode({ controller = { JCasC = { configScripts = {
      jobs = yamlencode({ jobs = [{ script = local.job_script }] })
    } } } })
  ]
  wait       = true
  timeout    = 900
  depends_on = [kubernetes_storage_class.gp3, kubernetes_service_account.agent]
}
