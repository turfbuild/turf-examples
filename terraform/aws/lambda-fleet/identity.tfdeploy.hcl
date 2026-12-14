# The token Turf's engine mints for the AWS provider, one for each plan and one
# for each apply. The audience is the one AWS STS expects. It is used only when
# the workspace is opened with it (README, "Sign in with an identity token");
# tofu and terraform do not read this file.
identity_token "aws" {
  audience = ["sts.amazonaws.com"]
}
