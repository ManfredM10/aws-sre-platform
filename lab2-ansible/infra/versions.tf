terraform {
  required_version = ">= 1.10"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.0"
    }
  }

  # Misma caja fuerte que el Lab 1, otra "carpeta": inventarios separados
  backend "s3" {
    bucket       = "tfstate-224796772664-use2"
    key          = "aws-sre-platform/lab2-ansible/terraform.tfstate"
    region       = "us-east-2"
    encrypt      = true
    use_lockfile = true
  }
}

provider "aws" {
  region = "us-east-2"

  # Etiquetas que se ponen solas en todo lo que este lab cree
  default_tags {
    tags = {
      Project   = "aws-sre-platform"
      Lab       = "lab2-ansible"
      ManagedBy = "terraform"
    }
  }
}
