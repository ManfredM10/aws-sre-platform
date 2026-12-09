terraform {
  required_version = ">= 1.10"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.0"
    }
  }

  # Misma caja fuerte que los Labs 1 y 2, otra "carpeta"
  backend "s3" {
    bucket       = "tfstate-224796772664-use2"
    key          = "aws-sre-platform/lab3-splunk-uf/terraform.tfstate"
    region       = "us-east-2"
    encrypt      = true
    use_lockfile = true
  }
}

provider "aws" {
  region = "us-east-2"

  default_tags {
    tags = {
      Project   = "aws-sre-platform"
      Lab       = "lab3-splunk-uf"
      ManagedBy = "terraform"
    }
  }
}
