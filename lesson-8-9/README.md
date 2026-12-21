# ДЗ8–9. Jenkins, Helm, Terraform та Argo CD

[GitOps-репозиторій](https://github.com/waterdev/goit-devops-gitops)

```mermaid
flowchart LR
    Git[GitHub lesson-8-9] --> Jenkins[Jenkins Kubernetes Agent]
    Jenkins --> Kaniko[Kaniko build]
    Kaniko --> ECR[Amazon ECR]
    Jenkins --> GitOps[GitOps repo main]
    GitOps --> Argo[Argo CD automated sync]
    Argo --> EKS[Django в EKS]
    ECR --> EKS
    T[Terraform] --> EKS
    T --> Jenkins
    T --> Argo
```

## Підготовка

Потрібні AWS CLI, Terraform 1.14, Helm, kubectl і Git. AWS-профіль має належати навчальному акаунту. У прикладі використовується профіль goit-lab у eu-north-1. Для GitHub створіть fine-grained token з доступом Contents read/write лише до двох приватних навчальних репозиторіїв. Токен передається в Kubernetes Secret із локального захищеного вводу. Паролі не зберігаються у Git або Terraform state.

## 1. Інфраструктура

```powershell
cd lesson-8-9
$env:AWS_PROFILE = 'goit-lab'
$env:AWS_REGION = 'eu-north-1'
$env:TF_VAR_aws_account_id = aws sts get-caller-identity --profile goit-lab --query Account --output text
$ip = (Invoke-RestMethod 'https://checkip.amazonaws.com').Trim()
$env:TF_VAR_api_client_cidrs = ConvertTo-Json -InputObject @("$ip/32") -Compress
$bucket = Read-Host 'S3 state bucket'
$table = Read-Host 'DynamoDB lock table'
terraform init -backend-config="bucket=$bucket" -backend-config="region=$env:AWS_REGION" -backend-config="dynamodb_table=$table"
terraform plan -out=infra.tfplan
terraform apply infra.tfplan
$cluster = terraform output -raw cluster_name
$env:TF_VAR_ecr_repository = terraform output -raw ecr_repository_url
$env:TF_VAR_kubeconfig_path = Join-Path (Get-Location) 'lesson-8-9.kubeconfig'
$env:KUBECONFIG = $env:TF_VAR_kubeconfig_path
aws eks update-kubeconfig --name $cluster --region $env:AWS_REGION --kubeconfig $env:KUBECONFIG
kubectl get nodes
```

Модулі VPC, ECR, EKS використовують структуру ДЗ7. EBS CSI створює диски для Jenkins. Pod Identity надає агенту Jenkins права пушити тільки в навчальний ECR, використовуючи тимчасові AWS credentials.

## 2. Jenkins та Argo CD

```powershell
terraform -chdir=platform init -backend-config="bucket=$bucket" -backend-config="region=$env:AWS_REGION" -backend-config="dynamodb_table=$table"
terraform -chdir=platform plan -out=platform.tfplan
terraform -chdir=platform apply platform.tfplan
kubectl -n jenkins get pods,pvc
kubectl -n argocd get pods,applications
```

Додайте секрет github-access у namespace jenkins з ключем token. У argocd додайте repository Secret з лейблом argocd.argoproj.io/secret-type=repository та полями type=git, url=https://github.com/waterdev/goit-devops-gitops.git, username=waterdev, password=токен. У notes створіть Secret django-credentials із випадковими DJANGO_SECRET_KEY і POSTGRES_PASSWORD.

## 3. Перевірка Jenkins

```powershell
kubectl -n jenkins port-forward svc/jenkins 8080:8080
```

Відкрийте http://localhost:8080. Отримайте пароль локально з Kubernetes Secret jenkins, увійдіть як admin, відкрийте job django-ci й натисніть Build Now. Pipeline виконує checkout гілки lesson-8-9 у Kubernetes agent, Kaniko збирає образ, AWS CLI отримує ECR-авторизацію через Pod Identity. Тег дорівнює SHA коміту. Jenkins змінює image.repository та image.tag у values.yaml GitOps-репозиторію і пушить main. Job також запускається за розкладом. Повторний запуск пропускає вже наявний образ.

## 4. Перевірка Argo CD

```powershell
kubectl -n argocd port-forward svc/argocd-server 8443:443
```

Відкрийте https://localhost:8443, увійдіть як admin із паролем зі Secret argocd-initial-admin-secret. Application django стежить за GitOps main і автоматично виконує sync. Перевірте Sync Status та Health Status.

```powershell
kubectl -n argocd get application django
kubectl -n notes get pods,svc,hpa
kubectl -n notes port-forward svc/django-django 8000:80
```

Відкрийте http://localhost:8000 та перевірте /readyz/. У цьому ДЗ для Django достатньо ClusterIP і port-forward, тож окремий платний LoadBalancer не потрібен.

## 5. Cleanup

Спочатку видаліть CI/CD-платформу й Argo Application, потім перевірте, що Jenkins PVC та його EBS volume зняті. Лише після цього застосуйте destroy для інфраструктури. Бекенд створюється окремим bootstrap і зберігає стан наступних завдань.

```powershell
terraform -chdir=platform destroy
terraform destroy
```

Обидві конфігурації використовують окремі ключі S3. Якщо потрібно видалити сам спільний backend, спочатку перенесіть усі потрібні state-файли й окремо видаліть bootstrap.
## 6. Результат інтеграційного тесту

Перевірено в реальному AWS EKS у eu-north-1. Terraform створив 38 ресурсів інфраструктури та 8 ресурсів CI/CD-платформи.

| Перевірка | Результат |
| --- | --- |
| Jenkins, job django-ci, build №1 | SUCCESS |
| Kaniko → Amazon ECR | Образ опубліковано |
| Jenkins → GitOps main | values.yaml оновлено комітом 18f279a |
| Argo CD | Synced, Healthy, автоматично |
| Django | 2/2 репліки Ready |
| Service, /readyz/ | HTTP 200, ok |

- [Коміт застосунку](https://github.com/waterdev/goit-devops-homework/commit/88781ac7533d62104320b11807ad8f71429e9fd5)
- [Коміт Jenkins у GitOps-репозиторії](https://github.com/waterdev/goit-devops-gitops/commit/18f279a9e40fac3ee006cb4c944b5e527c6880fd)
- ECR image tag: `88781ac7533d62104320b11807ad8f71429e9fd5`
- ECR image digest: `sha256:a5efd6d2c930439767d5796465ea1d274962e6d3173bb9da433789c23dab00e5`

Усі етапи pipeline виконані Jenkins, Argo CD знайшов новий коміт main та самостійно розгорнув застосунок. HTTP-запит виконано через Kubernetes Service після завершення rollout.
Після тесту Terraform видалив усі 8 ресурсів платформи та 38 ресурсів інфраструктури. Через AWS CLI перевірено відсутність EKS, ECR, VPC, NAT Gateway, Elastic IP, EC2 та EBS цього завдання. Спільний S3 backend ДЗ5 має увімкнене версіонування, таблиця DynamoDB активна.
