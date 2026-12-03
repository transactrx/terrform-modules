# cloudfront-access-logs

## Usage

```hcl
module "cloudfront-access-logs" {
  source = "git::git@github.com:transactrx/terrform-modules.git//modules/account-modules/cloudfront-access-logs"

  # ... see inputs below
}
```

<!-- BEGIN_TF_DOCS -->
## Requirements

No requirements.

## Providers

| Name | Version |
|------|---------|
| <a name="provider_aws"></a> [aws](#provider\_aws) | n/a |

## Modules

No modules.

## Resources

| Name | Type |
|------|------|
| [aws_cloudwatch_log_delivery.this](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/cloudwatch_log_delivery) | resource |
| [aws_cloudwatch_log_delivery_destination.this](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/cloudwatch_log_delivery_destination) | resource |
| [aws_cloudwatch_log_delivery_source.this](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/cloudwatch_log_delivery_source) | resource |

## Inputs

| Name | Description | Type | Default | Required |
|------|-------------|------|---------|:--------:|
| <a name="input_bucket_arn"></a> [bucket\_arn](#input\_bucket\_arn) | S3 bucket ARN, e.g. the cloudfront-access-logs-bucket module's arn output. | `string` | n/a | yes |
| <a name="input_distribution_arn"></a> [distribution\_arn](#input\_distribution\_arn) | n/a | `string` | n/a | yes |
| <a name="input_distribution_id"></a> [distribution\_id](#input\_distribution\_id) | n/a | `string` | n/a | yes |
| <a name="input_record_fields"></a> [record\_fields](#input\_record\_fields) | n/a | `list(string)` | <pre>[<br/>  "timestamp(ms)",<br/>  "DistributionId",<br/>  "x-edge-location",<br/>  "c-ip",<br/>  "c-country",<br/>  "asn",<br/>  "x-forwarded-for",<br/>  "cs-method",<br/>  "cs(Host)",<br/>  "x-host-header",<br/>  "cs-uri-stem",<br/>  "cs-protocol",<br/>  "cs-protocol-version",<br/>  "ssl-protocol",<br/>  "ssl-cipher",<br/>  "cs(User-Agent)",<br/>  "cs-bytes",<br/>  "sc-status",<br/>  "sc-bytes",<br/>  "sc-content-type",<br/>  "sc-content-len",<br/>  "time-taken",<br/>  "time-to-first-byte",<br/>  "origin-fbl",<br/>  "origin-lbl",<br/>  "x-edge-result-type",<br/>  "x-edge-response-result-type",<br/>  "x-edge-detailed-result-type",<br/>  "sr-reason",<br/>  "x-edge-request-id",<br/>  "connection-id"<br/>]</pre> | no |

## Outputs

No outputs.
<!-- END_TF_DOCS -->
