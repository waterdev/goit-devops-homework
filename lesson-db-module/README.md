# ДЗ — універсальний Terraform-модуль RDS / Aurora

Модуль `modules/rds` створює стандартний Amazon RDS instance або кластер Amazon Aurora. Один прапорець `use_aurora` визначає, які ресурси Terraform включає до плану. Залежності визначаються зверненнями до відповідних ресурсів.

```mermaid
flowchart TD
    TF[Terraform root] --> VPC[VPC і підмережі в 3 AZ]
    TF --> RDS[modules/rds]
    VPC --> Subnet[DB Subnet Group]
    RDS --> Subnet
    RDS --> SG[Security Group]
    RDS --> PG[Instance Parameter Group]
    RDS --> Mode{use_aurora}
    Mode -->|false| Standard[RDS instance]
    Mode -->|true| Cluster[Aurora cluster]
    Cluster --> Writer[Writer]
    Cluster --> Reader[0–15 reader instances]
    Cluster --> CPG[Cluster Parameter Group]
    Standard --> Secret[Secrets Manager]
    Cluster --> Secret
```

## Структура

- `main.tf` — налаштовує AWS provider, підключає VPC та модуль RDS.
- `backend.tf` — окремий ключ state у спільному S3 backend.
- `variables.tf` та `outputs.tf` — вхідні параметри й вихідні дані модуля.
- `modules/rds/shared.tf` — вибір версії engine, Subnet Group, Security Group, інстансний Parameter Group.
- `modules/rds/rds.tf` — стандартний RDS instance.
- `modules/rds/aurora.tf` — кластер Aurora, writer, необов'язкові readers і кластерний Parameter Group.
- `modules/rds/variables.tf`, `outputs.tf` — контракт багаторазового модуля.

Модулі S3, VPC, ECR, EKS, Jenkins, Argo CD та Django з попередньої теми залишено для подальшої інтеграції. Коренева конфігурація цього ДЗ запускає лише мережу й базу. Для окремого лабораторного запуску вимкнено NAT Gateway: керованій базі він не потрібен. Якщо вже є VPC, передай її ID та subnet IDs через `existing_network`.

## Як запустити

Потрібні Terraform 1.14.x, AWS CLI, доступ до навчального AWS акаунта та спільний S3 backend із DynamoDB з попереднього ДЗ.

```powershell
cd lesson-db-module
$env:AWS_PROFILE = 'goit-lab'
$env:AWS_REGION = 'eu-north-1'
$env:TF_VAR_aws_account_id = aws sts get-caller-identity --profile goit-lab --query Account --output text
$bucket = Read-Host 'S3 state bucket'
$table = Read-Host 'DynamoDB lock table'
terraform init -backend-config="bucket=$bucket" -backend-config="region=$env:AWS_REGION" -backend-config="dynamodb_table=$table"
terraform fmt -check -recursive
terraform validate
```

Для першого тимчасового лабораторного запуску встанови `lab_cleanup = true`. Це дозволяє видалити тестову БД і не створювати фінальний snapshot.

```powershell
$env:TF_VAR_lab_cleanup = 'true'
terraform plan -out=rds.tfplan
terraform apply rds.tfplan
terraform output
terraform destroy
```

Aurora тестується окремо на порожньому state після завершення RDS або з іншим ключем S3.

```powershell
terraform plan -var="use_aurora=true" -var="aurora_replica_count=1" -out=aurora.tfplan
terraform apply aurora.tfplan
terraform output
terraform destroy -var="use_aurora=true" -var="aurora_replica_count=1"
```

За замовчуванням `lab_cleanup=false`: БД захищена від видалення і зберігає фінальний snapshot. Для постійного середовища знімай цей захист лише після перевірки бекапів і погодження видалення.

## Приклад підключення модуля

```hcl
module "rds" {
  source = "./modules/rds"

  name               = "myapp-db"
  use_aurora         = false
  engine             = "postgres"
  engine_version     = "18.3"
  instance_class     = "db.t4g.micro"
  allocated_storage  = 20
  db_name            = "myapp"
  username           = "dbadmin"
  vpc_id             = module.vpc.vpc_id
  subnet_private_ids = module.vpc.private_subnet_ids
  allowed_security_group_ids = [aws_security_group.app.id]

  publicly_accessible     = false
  multi_az                = false
  backup_retention_period = 7
  parameters = {
    max_connections = "100"
    log_statement   = "none"
    work_mem        = "4096"
  }
}
```

`aws_security_group.app` — Security Group клієнта (EKS/ECS або EC2), який уже визначено в проєкті. Якщо її ще немає, заповни `allowed_cidrs` приватним CIDR потрібних клієнтів. За замовчуванням доступ до порту БД закритий.

## Варіанти запуску

| Сценарій | Зміни змінних root |
| --- | --- |
| PostgreSQL RDS | `use_aurora=false, engine="postgres"` |
| MySQL RDS | `use_aurora=false, engine="mysql"` |
| Aurora PostgreSQL | `use_aurora=true, engine_cluster="aurora-postgresql"` |
| Aurora MySQL | `use_aurora=true, engine_cluster="aurora-mysql"` |
| Aurora із читачем | `use_aurora=true, aurora_replica_count=1` |
| RDS Multi-AZ | `use_aurora=false, multi_az=true` |

Версія за замовчуванням визначається через AWS API для обраного engine. Потрібну версію можна зафіксувати явно. Наприклад, у eu-north-1 перевірені версії PostgreSQL 18.3 і Aurora PostgreSQL 17.9; серед MySQL доступні 8.4.13 і Aurora MySQL 8.0.mysql_aurora.3.10.3. Parameter Group family підбирається за версією автоматично; якщо вказати її вручну, модуль перевірить відповідність. Порт також визначається автоматично: PostgreSQL — 5432, MySQL — 3306.

Зміна `use_aurora` в існуючому state планує заміну типу ресурсів і не переносить дані автоматично. Для переходу з робочої БД створюють новий кластер, мігрують дані (наприклад, AWS DMS), перевіряють їх та перемикають застосунок на новий endpoint.

## Змінні модуля

| Змінна | Тип | Значення за замовчуванням | Опис |
| --- | --- | --- | --- |
| `name` | `string` | обов’язкова | Унікальний префікс ідентифікаторів БД і мережевих ресурсів. |
| `use_aurora` | `bool` | `false` | true створює кластер Aurora, false — окремий RDS instance. |
| `engine` | `string` | `"postgres"` | Двигун RDS: postgres або mysql. |
| `engine_cluster` | `string` | `"aurora-postgresql"` | Двигун Aurora: aurora-postgresql або aurora-mysql. |
| `engine_version` | `string` | `null` | Версія RDS; null вибирає версію за замовчуванням регіону. |
| `engine_version_cluster` | `string` | `null` | Версія Aurora; null вибирає версію за замовчуванням регіону. |
| `instance_class` | `string` | `null` | Клас інстансу; null вибирає db.t4g.micro для RDS або db.t4g.medium для Aurora. |
| `allocated_storage` | `number` | `20` | Сховище RDS у GiB; Aurora масштабує сховище автоматично. |
| `db_name` | `string` | `"myapp"` | Назва початкової бази даних. |
| `username` | `string` | `"dbadmin"` | Ім’я адміністратора; пароль створює AWS Secrets Manager. |
| `vpc_id` | `string` | обов’язкова | VPC для Security Group. |
| `subnet_private_ids` | `list(string)` | обов’язкова | Приватні підмережі у щонайменше двох AZ. |
| `subnet_public_ids` | `list(string)` | `[]` | Публічні підмережі лише для явно дозволеного публічного режиму. |
| `publicly_accessible` | `bool` | `false` | Дозволяє RDS/Aurora мати публічну адресу. |
| `allowed_cidrs` | `set(string)` | `[]` | IPv4 CIDR клієнтів БД; відкриття 0.0.0.0/0 заборонено. |
| `allowed_security_group_ids` | `list(string)` | `[]` | Security Group дозволених застосунків. |
| `multi_az` | `bool` | `false` | Для RDS створює standby в іншій AZ; Aurora використовує свої репліки. |
| `aurora_replica_count` | `number` | `0` | Кількість reader-інстансів Aurora понад writer, від 0 до 15. |
| `backup_retention_period` | `number` | `7` | Період зберігання автоматичних резервних копій (1–35 днів). |
| `parameters` | `map(string)` | `null` | Параметри інстансу; null використовує engine-specific defaults. |
| `cluster_parameters` | `map(string)` | `{}` | Додаткові параметри на рівні Aurora cluster. |
| `parameter_group_family_rds` | `string` | `null` | Родина RDS parameter group; null визначається за версією. |
| `parameter_group_family_aurora` | `string` | `null` | Родина Aurora parameter group; null визначається за версією. |
| `deletion_protection` | `bool` | `true` | Захист БД від випадкового видалення. |
| `skip_final_snapshot` | `bool` | `false` | Пропустити фінальний snapshot при видаленні; лише для тимчасового тесту. |
| `final_snapshot_identifier` | `string` | `null` | Унікальне ім’я фінального snapshot; за замовчуванням name-final. |
| `tags` | `map(string)` | `{}` | Теги всіх ресурсів модуля. |

Коренева конфігурація додає `aws_account_id` (string, обов'язкова), `aws_region` (string, eu-north-1), `existing_network` (object, null) і `lab_cleanup` (bool, false). `name` у root має типовий префікс goit-lesson-db-module. `subnet_private_ids`, `subnet_public_ids` і `vpc_id` передаються з VPC автоматично; `deletion_protection` та `skip_final_snapshot` визначає `lab_cleanup`. Теги root задає в module block.

## Безпека, доступ і параметри

- RDS та Aurora шифрують сховище; пароль адміністратора створює та зберігає AWS Secrets Manager. У Terraform outputs зберігається лише ARN секрету.
- Підмережі покривають щонайменше дві AZ. Публічні адреси вимкнено. Security Group дозволяє TCP тільки на порт відповідного engine і тільки з переданих джерел. Застосунки підключаються з приватної мережі.
- Для PostgreSQL за замовчуванням `max_connections=100`, `log_statement=none` та `work_mem=4096` (KiB). MySQL отримує свої параметри. В Aurora параметри інстансів і кластера конфігуруються окремо; статичні зміни набирають чинності після перезапуску.
- Writer endpoint використовується для запису, reader endpoint Aurora — для читання. За відсутності reader реплік read endpoint підключається до writer.
- `multi_az` у звичайному RDS забезпечує standby для failover. Для Aurora окрема reader-репліка дає обчислювальний резерв у кластері; сама Aurora розподіляє дані між AZ.

Для перевірки в AWS використовуй RDS Console → Databases, а також `terraform output`. Для SQL-підключення потрібен клієнт усередині VPC з дозволеною Security Group, TLS і обліковими даними з Secrets Manager.

## Cleanup

Виконуй destroy з тими самими змінними, що й apply. Для лабораторії `lab_cleanup=true` усуває фінальні snapshot; збережені автоматичні резервні копії видаляються разом із тестовими БД. Для реального середовища фінальні snapshot та автоматичні бекапи плануються окремо. Спільний S3/DynamoDB backend з минулих ДЗ не входить у state цього модуля.

## Джерела

- [Terraform AWS RDS instance](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/db_instance)
- [Terraform AWS Aurora cluster](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/rds_cluster)
- [AWS Aurora PostgreSQL parameters](https://docs.aws.amazon.com/AmazonRDS/latest/AuroraUserGuide/AuroraPostgreSQL.Reference.ParameterGroups.html)

## Автоматичні тести модуля

У каталозі modules/rds/tests є чотири Terraform plan-тести з mock AWS provider. Вони перевіряють умовне створення RDS/Aurora, кількість writer/readers, порт і параметри engine та захищені типові налаштування. Тести не створюють AWS ресурсів.

```powershell
terraform -chdir=modules/rds init -backend=false
terraform -chdir=modules/rds test
```

Результат: 4 passed, 0 failed. Окремо в AWS eu-north-1 виконано справжні плани для MySQL 8.4.13 (family mysql8.4) та Aurora MySQL 8.0.mysql_aurora.3.10.3 (family aurora-mysql8.0). Обидва плани обрали порт 3306.

## Результат реальної перевірки

Для PostgreSQL RDS план створив 22 ресурси, для Aurora PostgreSQL (writer + reader) — 25. Реальна перевірка Aurora дійшла до CreateDBCluster після створення VPC, DB Subnet Group, Security Group і двох parameter groups. AWS повернув FreeTierRestrictionError: у Free Plan доступна лише Aurora PostgreSQL Express, а встановлений AWS provider 6.75.0 не має параметра WithExpressConfiguration. Усі 22 створені допоміжні ресурси невдалого Aurora-запуску видалено, обидві версії Aurora пройшли Terraform plan і mock-тести. Для повного запуску цього модуля Aurora потрібен AWS-акаунт із доступом до full configuration. Тариф навчального акаунта не змінювався.

[AWS: Aurora on the Free Tier](https://docs.aws.amazon.com/AmazonRDS/latest/AuroraUserGuide/aurora-free-tier.html)

Стандартний RDS PostgreSQL 18.3 (db.t4g.micro) успішно створений: Terraform Apply complete — 22 ресурси. AWS підтвердив приватну адресу, увімкнене шифрування, Parameter Group in-sync, активний керований секрет і завершений перший backup. Під час першої перевірки API після apply сплив термін тимчасового токена, тож конфігурацію повторно перевірено свіжими credentials під час cleanup. SQL-запити з клієнта всередині VPC окремо не виконувалися.

Terraform destroy завершився успішно для обох тестових state. Фінальна перевірка AWS CLI повернула 0 RDS instances, 0 Aurora clusters, 0 snapshots та automated backups, 0 VPC, 0 Security Groups, 0 Subnet Groups, 0 instance/cluster Parameter Groups і відсутність керованого секрету RDS. Спільні S3 bucket (versioning Enabled) і DynamoDB (ACTIVE) збережено.
