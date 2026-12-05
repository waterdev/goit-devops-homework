# ДЗ 5. Terraform в AWS

У `lesson-5` три модулі. `s3-backend` зберігає стейт із блокуванням, `vpc` описує мережу в трьох зонах доступності, а `ecr` створює приватний реєстр Docker-образів.

```text
lesson-5/
├── main.tf                       # Провайдер та підключення трьох модулів
├── variables.tf                  # AWS-акаунт, регіон, назви ресурсів бекенду
├── backend.tf                    # Віддалений стейт у S3 і блокування через DynamoDB
├── outputs.tf                    # S3 URI, DynamoDB, VPC, підмережі, NAT і ECR URL
├── modules/
│   ├── s3-backend/               # s3.tf, dynamodb.tf, variables.tf, outputs.tf
│   ├── vpc/                      # vpc.tf, routes.tf, variables.tf, outputs.tf
│   └── ecr/                      # ecr.tf, variables.tf, outputs.tf
├── tests/                        # Плани з підставним AWS-провайдером
└── README.md
```

## Модулі

| Модуль | Ресурси й призначення |
|---|---|
| `s3-backend` | Приватний бакет із версіонуванням, шифруванням AES256 та блокуванням публічного доступу. DynamoDB із рядковим ключем `LockID` координує одночасні операції. |
| `vpc` | VPC `10.0.0.0/16`. По одній публічній та приватній підмережі в кожній із трьох зон. Публічні CIDR — `10.0.1.0/24`–`10.0.3.0/24`, приватні — `10.0.4.0/24`–`10.0.6.0/24`. |
| `ecr` | Приватний репозиторій `lesson-5-ecr` зі скануванням під час push. Політика репозиторію делегує конкретні push/pull дії навчальному AWS-акаунту. Для Docker-автентифікації IAM-ідентичності також потрібен `ecr:GetAuthorizationToken`. |

```mermaid
flowchart LR
    A["3 публічні підмережі"] --> IGW["Internet Gateway"]
    B["3 приватні підмережі"] --> NAT["NAT Gateway у публічній підмережі"]
    NAT --> IGW
    IGW --> WAN["Інтернет"]
```

У двох таблицях маршрутів `0.0.0.0/0` веде до Internet Gateway для публічних підмереж і до NAT Gateway для приватних. Приватні підмережі не призначають публічні IP автоматично. Один NAT Gateway зменшує кількість оплачуваних шлюзів для вправи. Приватні підмережі в інших зонах залежать від зони цього шлюзу, а трафік між зонами може тарифікуватися окремо. [NAT Gateway](https://docs.aws.amazon.com/vpc/latest/userguide/vpc-nat-gateway.html), [Ціни VPC](https://aws.amazon.com/vpc/pricing/), [Політики ECR](https://docs.aws.amazon.com/AmazonECR/latest/userguide/repository-policy-examples.html)

## Як працює віддалений стейт

Terraform зберігає у стейті зв’язок між ресурсом у коді й об’єктом в AWS. Наприклад, після першого `apply` він запам’ятовує, який бакет відповідає імені `module.s3_backend.aws_s3_bucket.terraform_state`. Наступний `plan` використовує цей зв’язок і поточні дані AWS, щоб визначити потрібні зміни.

```mermaid
flowchart LR
    A["Terraform з локальним бекендом"] -->|"apply створює"| B["S3-бакет і таблиця DynamoDB"]
    A --> C["Локальний terraform.tfstate"]
    C -->|"init -migrate-state"| D["S3 · lesson-5/terraform.tfstate"]
    E["Наступний plan або apply"] -->|"Читає або записує стан"| D
    E -->|"Бере й відпускає блокування"| F["DynamoDB · LockID"]
```

**S3 зберігає файл.** Версіонування дозволяє відновити попередню версію стейту, шифрування діє на об’єкти в бакеті, а налаштування публічного доступу захищає бакет від публікації.

**DynamoDB координує доступ.** Якщо дві операції одночасно претендують на блокування, лише одна його отримає. Після завершення Terraform видаляє запис блокування. У таблиці може залишатися службовий запис із контрольною сумою стейту. HashiCorp позначає блокування через DynamoDB застарілим. Тут воно потрібне для вправи. Сучасна опція S3 — `use_lockfile`. [Документація бекенду S3](https://developer.hashicorp.com/terraform/language/backend/s3)

## 1. Вибрати AWS-сеанс

Потрібні Terraform 1.14.x, AWS CLI та профіль навчального акаунта з доступом до S3 і DynamoDB. Команди нижче запускаються в PowerShell із директорії `lesson-5`. Підстав назву свого профілю й перевір, що AWS CLI бачить потрібний акаунт.

```powershell
$env:AWS_PROFILE = 'goit-lab'
aws sts get-caller-identity --no-cli-pager
```

Якщо профіль працює через IAM Identity Center і сеанс закінчився, виконай `aws sso login --profile goit-lab` зі своєю назвою профілю. [Налаштування входу через IAM Identity Center](https://docs.aws.amazon.com/cli/latest/userguide/cli-configure-sso.html)

Профіль `goit-lab` у цьому проєкті отримує тимчасовий сеанс через `aws login --profile goit-lab`. Для бекенду S3 у Terraform 1.14 передай ці облікові дані лише в процесі PowerShell. Використовуй окреме вікно для ДЗ, щоб змінні цього сеансу не впливали на робочі команди.

```powershell
$session = aws configure export-credentials --profile goit-lab --format process | ConvertFrom-Json
$env:AWS_ACCESS_KEY_ID = $session.AccessKeyId
$env:AWS_SECRET_ACCESS_KEY = $session.SecretAccessKey
$env:AWS_SESSION_TOKEN = $session.SessionToken
Remove-Variable session
```

Закрий це вікно після завершення роботи. [Вхід через AWS CLI](https://docs.aws.amazon.com/cli/latest/userguide/cli-configure-sign-in.html)

## 2. Створити бекенд із локальним стейтом

Підстав ID навчального акаунта зі STS. Створи `terraform.tfvars` один раз і використовуй ті самі імена для наступних запусків. Назва бакета має бути глобально унікальною. Якщо в акаунті й регіоні вже є `terraform-locks`, задай іншу назву таблиці.

```hcl
aws_account_id = "123456789012"
bucket_name    = "goit-terraform-state-123456789012-7be19a20"
table_name     = "terraform-locks"
aws_region     = "us-west-2"
```

Terraform ініціалізує бекенд до створення ресурсів. Тимчасовий `bootstrap_override.tf` дозволяє спочатку створити сам бакет і таблицю та записати результат локально. [Правила файлів override](https://developer.hashicorp.com/terraform/language/files/override)

```powershell
@'
terraform {
  backend "local" {}
}
'@ | Set-Content -LiteralPath bootstrap_override.tf -Encoding ascii
terraform init
terraform plan '-target=module.s3_backend' -out=bootstrap.tfplan
```

План показує, які ресурси Terraform збирається створити: бакет, його налаштування й таблицю. Після перегляду виконай `terraform apply bootstrap.tfplan`. Збережений план виконується без повторного запиту підтвердження. Бакет і таблиця мають `prevent_destroy`, оскільки від них залежить доступ до стейту.

## 3. Перенести стейт у S3

Після першого ввімкнення версіонування AWS рекомендує зачекати 15 хвилин перед записом об’єктів у бакет. [Рекомендація AWS](https://docs.aws.amazon.com/AmazonS3/latest/API/API_PutBucketVersioning.html)

Поки локальний бекенд активний, зчитай імена створених ресурсів і регіон. Для `$accountId` використай підтверджений ID із першого кроку. Провайдер і бекенд перевірятимуть, що підключаються до цього акаунта.

```powershell
$bucket = terraform output -raw s3_bucket_name
$table = terraform output -raw dynamodb_table_name
$region = terraform output -raw aws_region
$accountId = '123456789012'

@"
bucket              = "$bucket"
dynamodb_table      = "$table"
region              = "$region"
allowed_account_ids = ["$accountId"]
"@ | Set-Content -LiteralPath backend.hcl -Encoding ascii

Remove-Item -LiteralPath bootstrap_override.tf
terraform init -migrate-state -backend-config=backend.hcl
```

Підтвердь копіювання стейту, коли Terraform запитає. Для ініціалізації того самого бекенду в новому клоні потрібні `terraform.tfvars`, `backend.hcl` і команда `terraform init -backend-config=backend.hcl`.

## 4. Розгорнути VPC та ECR

Якщо бекенд уже існує, виконай `terraform init -backend-config=backend.hcl` і переходь до плану. У нашому проєкті провайдер використовує `eu-north-1`, а код вибирає перші три стандартні доступні зони регіону. Перед `apply` перевір у плані акаунт, регіон і кількість змін. NAT Gateway та його публічна IPv4-адреса можуть тарифікуватися, поки існують.

```powershell
terraform plan -out=deployment.tfplan
terraform apply deployment.tfplan
terraform output
terraform plan -detailed-exitcode -lock-timeout=30s
```

Для нового запуску очікуються 22 додавання після підготовки бекенду. Фінальний `plan` повертає код `0`, якщо конфігурація й AWS збігаються, `2` за наявності змін і `1` у разі помилки.

Перевір у консолі AWS або через CLI, що NAT має стан `available`, кожна з підмереж має асоціацію зі своєю таблицею маршрутів, а ECR репозиторій повертає URL і `scanOnPush=true`. Метадані стейту можна перевірити так:

```powershell
aws s3api head-object --bucket $bucket --key lesson-5/terraform.tfstate --region $region --query '{Size:ContentLength,Version:VersionId,Encryption:ServerSideEncryption}'
aws dynamodb describe-table --table-name $table --region $region --query 'Table.{Status:TableStatus,Key:KeySchema}'
terraform state list
```

## 5. Прибрати навчальні VPC та ECR

Спочатку переглянь план знищення. До нього мають увійти тільки ресурси `module.vpc` і `module.ecr`. Порожній ECR видаляється разом із політикою. Якщо завантажував образи, перевір і прибери потрібні теги перед видаленням репозиторію.

```powershell
terraform plan -destroy '-target=module.vpc' '-target=module.ecr' -out=cleanup.tfplan
terraform apply cleanup.tfplan
```

Команда `terraform destroy '-target=module.vpc' '-target=module.ecr'` виконує цільове очищення з інтерактивним підтвердженням. Збережений план дає можливість окремо перевірити перелік видалень. Бакет і таблиця блокування залишаються доступними для наступного запуску.

Після цільового видалення `terraform plan -refresh-only` показує, які вихідні значення стейту треба оновити. За потреби застосуй переглянутий план у режимі refresh-only. Звичайний `terraform plan` після очищення запропонує знову створити VPC і ECR.
Для повного `terraform destroy` спочатку збережи резервну копію й перенеси стейт назад до локального бекенду. Бакет і таблиця захищені `prevent_destroy`, а версії об’єктів у S3 треба перевірити перед їхнім окремим видаленням. Після видалення самого бекенду новий запуск починається із кроку 2.

## Локальна перевірка

У чистій копії каталогу виконай `terraform init -backend=false`, `terraform validate` і `terraform test`. Тести перевіряють плани з підставним AWS-провайдером. У Git входить `.terraform.lock.hcl` із зафіксованим провайдером. Локальна конфігурація, плани, стейт і кеш виключені через `.gitignore`.
