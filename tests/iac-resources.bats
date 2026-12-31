#!/usr/bin/env bats
# skills/iac-scan/tools/resources.py: the inventory of declared resources that
# /iac-scan reviews one by one.

setup() {
  REPO_ROOT="$(cd "$BATS_TEST_DIRNAME/.." && pwd)"
  TOOL="$REPO_ROOT/skills/iac-scan/tools/resources.py"
  cd "$BATS_TEST_TMPDIR" || return 1
}

inv() { python3 "$TOOL" "$@"; }
has() { printf '%s\n' "$output" | grep -qF -- "$(printf "$1")" || { echo "missing: $1"; echo "$output"; return 1; }; }
lacks() { ! printf '%s\n' "$output" | grep -qF -- "$1" || { echo "unexpected: $1"; echo "$output"; return 1; }; }

@test "Terraform resources, data sources and modules, skipping comments" {
  cat > main.tf <<'T'
# resource "aws_s3_bucket" "commented" {}
/* resource "aws_s3_bucket" "blocked" {} */
resource "aws_security_group" "web" {
  description = "see https://example.com/*"
}
data "aws_ami" "base" {}
module "net" { source = "./net" }
T
  run inv main.tf
  [ "$status" -eq 0 ] || false
  has 'main.tf:3\tterraform\taws_security_group\tweb'
  has 'main.tf:6\tterraform-data\taws_ami\tbase'
  has 'main.tf:7\tterraform-module\t./net\tnet'
  lacks commented; lacks blocked
}

@test "Bicep resources, existing references, loops, conditions and modules" {
  cat > main.bicep <<'B'
// resource nope 'Microsoft.Storage/storageAccounts@2023-01-01' = {}
resource store 'Microsoft.Storage/storageAccounts@2023-01-01' = {
  name: 'x'
}
resource kv 'Microsoft.KeyVault/vaults@2023-07-01' existing = { name: 'kv' }
resource sites 'Microsoft.Web/sites@2023-01-01' = [for n in names: { name: n }]
resource fw 'Microsoft.Sql/servers/firewallRules@2023-01-01' = if (open) { name: 'f' }
module app './app.bicep' = { name: 'app' }
B
  run inv main.bicep
  has 'main.bicep:2\tbicep\tMicrosoft.Storage/storageAccounts\tstore'
  has 'main.bicep:5\tbicep-existing\tMicrosoft.KeyVault/vaults\tkv'
  has 'main.bicep:6\tbicep\tMicrosoft.Web/sites\tsites'
  has 'main.bicep:7\tbicep\tMicrosoft.Sql/servers/firewallRules\tfw'
  has 'main.bicep:8\tbicep-module\t./app.bicep\tapp'
  lacks nope
}

@test "Pulumi TypeScript: namespace, named and aliased imports, multiline calls" {
  cat > index.ts <<'P'
import * as pulumi from "@pulumi/pulumi";
import * as aws from "@pulumi/aws";
import { storage as st, web } from "@pulumi/azure-native";
const config = new pulumi.Config();
// new aws.s3.Bucket("commented", {});
const sg = new aws.ec2.SecurityGroup(
  "web-sg",
  { ingress: [] });
const sa = new st.StorageAccount(`sa-${pulumi.getStack()}`, {});
const app = new web.WebApp(appName, {});
const u = new URL("https://example.com");
P
  run inv index.ts
  has 'index.ts:6\tpulumi\taws.ec2.SecurityGroup\tweb-sg'
  has 'index.ts:9\tpulumi\tst.StorageAccount\tsa-${pulumi.getStack()}'
  has 'index.ts:10\tpulumi\tweb.WebApp\t(appName)'
  lacks Config; lacks URL; lacks commented
}

@test "a TypeScript file with no Pulumi import declares nothing" {
  printf 'const m = new Map();\n' > a.ts
  run inv a.ts
  [ "$status" -eq 0 ] || false
  lacks pulumi
}

@test "Kubernetes documents and compose services" {
  cat > deploy.yaml <<'K'
apiVersion: apps/v1
kind: Deployment
metadata:
  labels:
    name: not-this
  name: api
---
apiVersion: v1
kind: Service
metadata: {name: api-svc}
K
  cat > docker-compose.yml <<'C'
services:
  web:
    image: nginx:1.27
    environment:
      A: b
  db:
    image: postgres:16
volumes:
  data: {}
C
  run inv deploy.yaml docker-compose.yml
  has 'deploy.yaml:2\tkubernetes\tDeployment\tapi'
  has 'deploy.yaml:9\tkubernetes\tService\tapi-svc'
  has 'docker-compose.yml:2\tcompose\tservice\tweb'
  has 'docker-compose.yml:6\tcompose\tservice\tdb'
  lacks not-this; lacks data
}

@test "a missing file is an error, not an empty inventory" {
  run inv nope.tf
  [ "$status" -eq 2 ] || false
}

@test "the skill covers Pulumi and Bicep and reviews declared resources" {
  f="$REPO_ROOT/skills/iac-scan/SKILL.md"
  grep -q 'Pulumi' "$f"; grep -q 'Bicep' "$f"; grep -q '\*\.bicep' "$f"
  grep -q 'tools/resources.py' "$f"
}

@test "a single-line Terraform module does not swallow the next one" {
  cat > m.tf <<'T'
module "a" { source = "./a" }
module "b" {
  tags = {
    x = 1
  }
  source = "./b"
}
T
  run inv m.tf
  has 'm.tf:1\tterraform-module\t./a\ta'
  has 'm.tf:2\tterraform-module\t./b\tb'
}

@test "Terraform: comment marks inside a heredoc do not swallow what follows" {
  cat > main.tf <<'T'
resource "aws_instance" "a" {
  user_data = <<-SH
    rm -rf /var/lib/apt/lists/*
    resource "not" "real" {}
  SH
}
resource "aws_security_group" "open" {}
resource "aws_cloudwatch_event_rule" "r" {
  schedule_expression = <<EOT
*/5
EOT
}
T
  run inv main.tf
  has 'main.tf:7\tterraform\taws_security_group\topen'
  has 'main.tf:8\tterraform\taws_cloudwatch_event_rule\tr'
  lacks 'not'
}

@test "credentials in a module source URL are not printed" {
  printf 'module "m" { source = "git::https://oauth2:tok3nvalue@example.com/x.git" }\n' > m.tf
  run inv m.tf
  lacks tok3nvalue
  has 'example.com/x.git\tm'
}
