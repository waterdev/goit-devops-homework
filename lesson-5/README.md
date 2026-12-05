# ДЗ 5. Terraform state в AWS S3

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
terraform plan -out=bootstrap.tfplan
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

## 4. Перевірити результат

```powershell
aws s3api head-object --bucket $bucket --key lesson-5/terraform.tfstate --region $region --query '{Size:ContentLength,Version:VersionId,Encryption:ServerSideEncryption}'
aws dynamodb describe-table --table-name $table --region $region --query 'Table.{Status:TableStatus,Key:KeySchema}'
terraform state list
terraform plan -detailed-exitcode -lock-timeout=30s
```

Очікуй об’єкт стейту в S3, активну таблицю з ключем `LockID` і код завершення `0` від `plan`, якщо конфігурація й AWS збігаються. Код `2` означає наявність змін, код `1` — помилку.

Локальна перевірка без AWS запускається командами `terraform init -backend=false`, `terraform validate` і `terraform test`. Тести перевіряють план із підставним провайдером AWS. У репозиторій входить `.terraform.lock.hcl` з версією провайдера. Локальна конфігурація, плани, стейт і кеш виключені через `.gitignore`.
