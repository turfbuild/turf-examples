# The engine as an identity issuer, as AWS sees it: two public files that say
# who signs, and the IAM provider that trusts them. One set serves every stack
# of the engine.
#
# The files hold a public key and no secret. The engine does not serve them, so
# nothing here needs a route to the engine.

locals {
  issuer_host = "${var.issuer_bucket}.s3.${var.aws_region}.amazonaws.com"
  documents   = [".well-known/openid-configuration", ".well-known/jwks.json"]
}

resource "aws_s3_bucket" "issuer" {
  bucket = var.issuer_bucket
}

# A bucket policy may make the two files public. ACLs still may not.
resource "aws_s3_bucket_public_access_block" "issuer" {
  bucket                  = aws_s3_bucket.issuer.id
  block_public_acls       = true
  ignore_public_acls      = true
  block_public_policy     = false
  restrict_public_buckets = false
}

# Readable by anyone: these two objects and nothing else.
resource "aws_s3_bucket_policy" "issuer" {
  bucket = aws_s3_bucket.issuer.id
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = "*"
      Action    = "s3:GetObject"
      Resource  = [for d in local.documents : "${aws_s3_bucket.issuer.arn}/${d}"]
    }]
  })

  depends_on = [aws_s3_bucket_public_access_block.issuer]
}

resource "aws_s3_object" "issuer" {
  for_each = toset(local.documents)

  bucket       = aws_s3_bucket.issuer.id
  key          = each.value
  content      = file("${var.issuer_files}/${each.value}")
  content_type = "application/json"

  lifecycle {
    precondition {
      condition     = jsondecode(file("${var.issuer_files}/${local.documents[0]}")).issuer == "https://${local.issuer_host}"
      error_message = "The issuer's files name another issuer URL. Export them again with --issuer-url https://${local.issuer_host}."
    }
  }
}

resource "aws_iam_openid_connect_provider" "turf" {
  url            = "https://${local.issuer_host}"
  client_id_list = ["sts.amazonaws.com"]

  depends_on = [aws_s3_object.issuer, aws_s3_bucket_policy.issuer]
}
