# Two roles for one stack, told apart by the last part of the token's subject.
# The plan role only reads, so a plan cannot change the account. The apply role
# writes, and only an approved apply is minted a token it accepts. For another
# stack, copy this file and change what the two policies allow.

data "aws_caller_identity" "current" {}

locals {
  account_id = data.aws_caller_identity.current.account_id
  subject    = "project:${var.project}:stack:${var.stack}:deployment:${var.workspace}:operation"

  functions = "arn:aws:lambda:${var.aws_region}:${local.account_id}:function:${var.name_prefix}-*"
  # The fleet's execution role, and not the two roles below: an apply must not
  # be able to rewrite its own trust policy.
  execution_roles = "arn:aws:iam::${local.account_id}:role/${var.name_prefix}-exec-*"

  read = [
    {
      Sid      = "ReadFleet"
      Effect   = "Allow"
      Action   = ["lambda:Get*", "lambda:List*"]
      Resource = local.functions
    },
    {
      Sid      = "ReadExecutionRole"
      Effect   = "Allow"
      Action   = ["iam:Get*", "iam:List*"]
      Resource = local.execution_roles
    },
  ]

  write = [
    {
      Sid    = "WriteFleet"
      Effect = "Allow"
      Action = [
        "lambda:CreateFunction",
        "lambda:DeleteFunction",
        "lambda:UpdateFunctionCode",
        "lambda:UpdateFunctionConfiguration",
        "lambda:AddPermission",
        "lambda:RemovePermission",
        "lambda:CreateFunctionUrlConfig",
        "lambda:UpdateFunctionUrlConfig",
        "lambda:DeleteFunctionUrlConfig",
        "lambda:TagResource",
        "lambda:UntagResource",
      ]
      Resource = local.functions
    },
    {
      Sid    = "WriteExecutionRole"
      Effect = "Allow"
      Action = [
        "iam:CreateRole",
        "iam:DeleteRole",
        "iam:UpdateRole",
        "iam:UpdateAssumeRolePolicy",
        "iam:TagRole",
        "iam:UntagRole",
      ]
      Resource = local.execution_roles
    },
    # An execution role can carry one managed policy, and can be handed to
    # Lambda and to nothing else.
    {
      Sid      = "ExecutionRolePolicy"
      Effect   = "Allow"
      Action   = ["iam:AttachRolePolicy", "iam:DetachRolePolicy"]
      Resource = local.execution_roles
      Condition = {
        ArnEquals = {
          "iam:PolicyARN" = "arn:aws:iam::aws:policy/service-role/AWSLambdaBasicExecutionRole"
        }
      }
    },
    {
      Sid      = "PassExecutionRole"
      Effect   = "Allow"
      Action   = "iam:PassRole"
      Resource = local.execution_roles
      Condition = {
        StringEquals = { "iam:PassedToService" = "lambda.amazonaws.com" }
      }
    },
  ]
}

# Match the whole subject, not a pattern: it is all that tells this stack from
# the engine's others. AWS ignores the token's custom claims (turf_project and
# the like), so the project, the stack and the workspace are checked here.
data "aws_iam_policy_document" "trust" {
  for_each = toset(["plan", "apply"])

  statement {
    actions = ["sts:AssumeRoleWithWebIdentity"]

    principals {
      type        = "Federated"
      identifiers = [aws_iam_openid_connect_provider.turf.arn]
    }

    condition {
      test     = "StringEquals"
      variable = "${local.issuer_host}:aud"
      values   = ["sts.amazonaws.com"]
    }

    condition {
      test     = "StringEquals"
      variable = "${local.issuer_host}:sub"
      values   = ["${local.subject}:${each.value}"]
    }
  }
}

resource "aws_iam_role" "plan" {
  name               = "${var.name_prefix}-plan"
  assume_role_policy = data.aws_iam_policy_document.trust["plan"].json
}

resource "aws_iam_role_policy" "plan" {
  name   = "read"
  role   = aws_iam_role.plan.id
  policy = jsonencode({ Version = "2012-10-17", Statement = local.read })
}

# The apply role reads too: the provider reads back what it creates.
resource "aws_iam_role" "apply" {
  name               = "${var.name_prefix}-apply"
  assume_role_policy = data.aws_iam_policy_document.trust["apply"].json
}

resource "aws_iam_role_policy" "apply" {
  name   = "read-write"
  role   = aws_iam_role.apply.id
  policy = jsonencode({ Version = "2012-10-17", Statement = concat(local.read, local.write) })
}
