terraform {
  backend "s3" {
    key     = "lesson-7/terraform.tfstate"
    encrypt = true
  }
}
