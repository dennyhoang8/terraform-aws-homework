#!/bin/bash
set -euo pipefail

dnf install -y httpd

printf '<!doctype html><html lang="en"><meta charset="utf-8"><title>Terraform AWS Homework</title><h1>Terraform AWS Homework</h1><p>Backend: %s</p></html>\n' \
  "$(hostname -s)" > /var/www/html/index.html

systemctl enable --now httpd
