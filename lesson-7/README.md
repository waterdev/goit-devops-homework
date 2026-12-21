# ДЗ7. Django в Amazon EKS із Helm

У цьому проєкті Terraform створює AWS-інфраструктуру, Docker пакує застосунок Notes із теми 4, а Helm розгортає його в Kubernetes. Helm підставляє параметри з `values.yaml` у шаблони. Kubernetes запускає поди та стежить, щоб Deployment і Service працювали.

```mermaid
flowchart LR
    T[Terraform] --> V[VPC з топологією ДЗ5]
    T --> E[EKS і Metrics Server]
    T --> R[ECR]
    D[Docker build і push] --> R
    R --> P[Django-поди]
    H[Helm chart і values] --> P
    B[Публічний AWS LoadBalancer] --> P
    P --> S[PostgreSQL]
    M[Metrics Server] --> A[HPA 2–6 подів]
    A --> P
```

| Файл або каталог | Що робить |
| --- | --- |
| `main.tf`, `variables.tf`, `outputs.tf` | Підключають модулі, приймають параметри акаунта та повертають дані для AWS CLI, Docker і Helm. |
| `backend.tf`, `bootstrap/` | Зберігають стан ДЗ7 в окремому ключі S3. Bootstrap потрібен лише для нового бекенду. |
| `modules/vpc/` | Відтворює CIDR, публічні й приватні підмережі, маршрути та NAT Gateway з ДЗ5. |
| `modules/ecr/` | Створює приватний реєстр із незмінними тегами образів. |
| `modules/eks/` | Створює EKS, керовану групу з одним вузлом c7i-flex.large у приватних підмережах та Metrics Server. |
| `app/` | Містить Django Notes із теми 4 і Dockerfile. |
| `charts/django-app/` | Містить Chart.yaml, values.yaml та шаблони Deployment, Service, ConfigMap, HPA і навчальної PostgreSQL. |

## 1. Підготувати AWS і запустити Terraform

Потрібні Terraform 1.14.x, AWS CLI v2 (версія 2.32.0 або новіша для входу через aws login), Docker, Helm і kubectl сумісної з кластером версії. Команди нижче для PowerShell 7. Запускайте їх з кореня репозиторію. EKS, EC2, NAT Gateway, ECR та балансувальник можуть створювати витрати.

Якщо VPC з ДЗ5 іще існує, передайте її `vpc_id`, `public_subnet_ids` і `private_subnet_ids` через `existing_network` у локальному файлі `*.auto.tfvars`. Підмережі для EKS мають бути щонайменше у двох різних зонах доступності. Якщо VPC видалили після ДЗ5, залиште значення за замовчуванням. Terraform відтворить її топологію в стані ДЗ7.

```powershell
Set-Location lesson-7
$env:AWS_PROFILE = 'goit-lab'
$env:AWS_REGION = 'eu-north-1'
$env:TF_VAR_aws_account_id = aws sts get-caller-identity --query Account --output text
$clientIp = (Invoke-RestMethod 'https://checkip.amazonaws.com').Trim()
$env:TF_VAR_api_client_cidrs = ConvertTo-Json -InputObject @("$clientIp/32") -Compress

$bucket = Read-Host 'Назва S3-бакета зі станом'
$table = Read-Host 'Назва DynamoDB-таблиці для блокування'
terraform init -backend-config="bucket=$bucket" -backend-config="region=$env:AWS_REGION" -backend-config="dynamodb_table=$table"
terraform fmt -check -recursive
terraform validate
terraform plan -out=lesson-7.tfplan
terraform apply lesson-7.tfplan
```

Перед застосуванням перегляньте план і звірте акаунт. Якщо у вашому акаунті ще немає бекенду, спочатку створіть його з `bootstrap/` в окремій конфігурації з локальним станом. Використані в цьому ДЗ ресурси бекенду вже існували з теми 5. DynamoDB використовується для сумісності з ними. Для нового бекенду HashiCorp також підтримує S3-блокування через `use_lockfile`.

## 2. Завантажити образ Django в ECR

```powershell
$repository = terraform output -raw ecr_repository_url
$registry = ($repository -split '/')[0]
$tag = "lesson-7-$(git rev-parse --short HEAD)-amd64"
$image = "${repository}:$tag"
aws ecr get-login-password --region $env:AWS_REGION | docker login --username AWS --password-stdin $registry
docker build --platform linux/amd64 --provenance=false --sbom=false -t $image ./app
docker push $image
aws ecr describe-images --repository-name lesson-7-django --image-ids "imageTag=$tag"
```

Для нового образу використовуйте новий тег. Теги в ECR незмінні. Команда збирає окремий linux/amd64-образ без додаткових OCI-атестатів для сумісного push із Docker Desktop до цього ECR. Після завантаження можна завершити локальну сесію реєстру командою `docker logout $registry`.

## 3. Розгорнути Helm-чарт

Працюйте з окремим kubeconfig. У цьому прикладі ім’я namespace і Helm-релізу — `notes`. ConfigMap містить `POSTGRES_HOST`, `POSTGRES_PORT`, `POSTGRES_DB`, `POSTGRES_USER` та дозволені хости Django. `DJANGO_SECRET_KEY` і `POSTGRES_PASSWORD` передаються з Kubernetes Secret через `envFrom`. Значення нижче генеруються в пам’яті та подаються на вхід kubectl.

```powershell
$cluster = terraform output -raw cluster_name
$publicSubnets = (terraform output -json public_subnet_ids | ConvertFrom-Json) -join ','
$env:KUBECONFIG = Join-Path (Get-Location) 'lesson-7.kubeconfig'
aws eks update-kubeconfig --name $cluster --region $env:AWS_REGION --kubeconfig $env:KUBECONFIG
kubectl get nodes
kubectl create namespace notes

$credentials = @{
  apiVersion = 'v1'
  kind = 'Secret'
  metadata = @{ name = 'django-credentials'; namespace = 'notes' }
  type = 'Opaque'
  stringData = @{
    DJANGO_SECRET_KEY = [Convert]::ToHexString([Security.Cryptography.RandomNumberGenerator]::GetBytes(32))
    POSTGRES_PASSWORD = [Convert]::ToHexString([Security.Cryptography.RandomNumberGenerator]::GetBytes(24))
  }
}
$credentials | ConvertTo-Json -Depth 5 -Compress | kubectl create -f -
Remove-Variable credentials

$helmValues = @{
  image = @{ repository = $repository; tag = $tag }
  service = @{ annotations = @{
    'service.beta.kubernetes.io/aws-load-balancer-type' = 'nlb'
    'service.beta.kubernetes.io/aws-load-balancer-subnets' = $publicSubnets
  } }
}
$helmValues | ConvertTo-Json -Depth 6 | Set-Content lab.values.json
helm lint ./charts/django-app
helm upgrade --install notes ./charts/django-app -n notes -f lab.values.json --wait --timeout 10m
```

Збережіть Secret при повторному запуску того самого релізу. Після появи публічного DNS дозволяємо його в Django. Оновлення ConfigMap змінює контрольну суму в шаблоні пода, тож Deployment підхоплює нові змінні.

```powershell
$endpoint = kubectl get service notes-django -n notes -o jsonpath='{.status.loadBalancer.ingress[0].hostname}'
$helmValues.config = @{ DJANGO_ALLOWED_HOSTS = "localhost,127.0.0.1,$endpoint" }
$helmValues | ConvertTo-Json -Depth 6 | Set-Content lab.values.json
helm upgrade notes ./charts/django-app -n notes -f lab.values.json --wait --timeout 8m
curl.exe -fsS "http://$endpoint/"
curl.exe -fsS "http://$endpoint/readyz/"
```

AWS повертає публічне DNS-ім’я балансувальника. Воно резолвиться в IP. PostgreSQL доступна лише всередині кластера. У навчальній конфігурації дані лежать в `emptyDir` і видаляються разом із подом PostgreSQL. Для зовнішньої БД задайте `postgres.enabled=false` і `config.POSTGRES_HOST`. Django запускає міграції в init-контейнерах, а PostgreSQL-блокування виконує їх послідовно.

## 4. Перевірити HPA

```powershell
kubectl -n notes get deployment,service,configmap,hpa
kubectl -n notes top pods
kubectl -n notes describe hpa notes-django
kubectl -n notes run load --image=busybox:1.37 --restart=Never --command -- sh -c 'for i in 1 2 3 4 5 6 7 8; do (while true; do wget -q -O /dev/null --header="Host: localhost" http://notes-django/; done) & done; wait'
kubectl -n notes get hpa,pods --watch
```

В іншому терміналі з тим самим kubeconfig зупиніть тест командою `kubectl -n notes delete pod load`. Значення 70% обчислюється від `resources.requests.cpu`. За запиту 100m це ціль близько 70m на под. Metrics Server передає використання CPU до HPA. HPA керує кількістю подів у межах 2–6.

## 5. Прибрати ресурси після перевірки

```powershell
helm uninstall notes -n notes --wait --timeout 10m
kubectl get service notes-django -n notes
terraform plan -destroy -out=lesson-7-destroy.tfplan
terraform apply lesson-7-destroy.tfplan
```

Дочекайтеся видалення балансувальника перед знищенням VPC. ECR ДЗ7 видаляється разом з образами. Бекенд ДЗ5 та його стан залишаються для наступних завдань.

## Результати локальної перевірки

- Terraform пройшов `validate`. Два плани з моками підтвердили відтворення мережі з ДЗ5 і підключення вже існуючої VPC.
- Чарт пройшов `helm lint` і розгорнувся в Kubernetes 1.34.3 через kind на Docker Desktop. Для локальної перевірки Service мав тип `ClusterIP`.
- Шляхи `/`, `/healthz/` і `/readyz/` повернули HTTP 200. Запис, створений одним Django-подом, прочитав другий через спільну PostgreSQL.
- При цілі 70% CPU HPA збільшив число подів з 2 до 6. Пік під навантаженням становив 255% від запиту CPU. Після завершення тесту залишилося 2 поди.

## Результати перевірки в AWS

21 грудня 2026 року проєкт також перевірено на реальному EKS у регіоні eu-north-1:

- EKS 1.35: один керований вузол c7i-flex.large (2 vCPU, 4 GiB RAM), статус Ready. Цей тип підтримується у Free Tier акаунті та пропонується у трьох зонах доступності Stockholm.
- ECR: приватний репозиторій lesson-7-django, тег lesson-7-c17b406-amd64, digest sha256:3378186068e4562f2b3878fe038a6cf0bd4731c7755b08f6fb3286e425423759.
- Helm: реліз notes у стані deployed, Deployment 2/2, Service типу LoadBalancer, ConfigMap з п’ятьма налаштуваннями.
- Публічний AWS Network Load Balancer мав схему internet-facing та DNS, який резолвився в публічну IPv4-адресу. Запити до / та /readyz/ повернули HTTP 200.
- PostgreSQL прийняла запис із першого Django-пода, а другий под прочитав цю саму нотатку. Міграцію notes 0001_initial застосовано.
- Metrics Server надавав CPU-метрики. HPA з ціллю 70% збільшив кількість Django-подів з 2 до 6 при піковому значенні 249%, після завершення навантаження знову залишилося 2 поди.

Після перевірки Helm-реліз і балансувальник видалено. Terraform завершив видалення 30 ресурсів. Через AWS API підтверджено відсутність EKS, EC2, ECR, VPC, активного NAT Gateway, виділеної публічної IP-адреси й балансувальника. S3-бакет стану з версіонуванням і DynamoDB-таблиця блокувань залишаються для наступних ДЗ.

## Джерела

- [Helm. Оновлення та встановлення релізу](https://helm.sh/docs/helm/helm_upgrade/)
- [Kubernetes. Horizontal Pod Autoscaling](https://kubernetes.io/docs/tasks/run-application/horizontal-pod-autoscale/)
- [Amazon EKS. Metrics Server](https://docs.aws.amazon.com/eks/latest/userguide/community-addons.html)
- [HashiCorp. S3 backend](https://developer.hashicorp.com/terraform/language/backend/s3)
