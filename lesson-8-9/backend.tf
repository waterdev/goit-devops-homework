terraform {
  backend "s3" {
    key     = "lesson-8-9/terraform.tfstate"
    encrypt = true
  }
}
